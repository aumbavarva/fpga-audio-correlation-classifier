clc; clear; close all;

%% ========================================================================
% 1. LOAD & RESAMPLE AUDIO TO 4 kHz (Matches 115200 baud UART capacity)
% =========================================================================
Fs_target = 4000;

% --- Option A: Built-in MATLAB audio (Instant test) ---
s1 = load('chirp.mat');   % Target sound
s2 = load('gong.mat');    % Non-target sound
x_target = resample(s1.y(:), Fs_target, s1.Fs);
x_other  = resample(s2.y(:), Fs_target, s2.Fs);

% --- Option B: ESC-50 .wav files (Uncomment to use) ---
% [y1, fs1] = audioread('dog.wav',   [1, 16000*5]);
% [y2, fs2] = audioread('siren.wav', [1, 16000*5]);
% x_target  = resample(y1(:,1), Fs_target, fs1);
% x_other   = resample(y2(:,1), Fs_target, fs2);

%% ========================================================================
% 2. AUTO-PICK HIGHEST-ENERGY 256-SAMPLE TEMPLATE & QUANTIZE (int16)
% =========================================================================
L = 256;
% Find the 256-sample window with the highest signal energy
win_energy = movsum(x_target.^2, [0 L-1]);
[~, tmpl_start] = max(win_energy(1 : end-L));

h_float = x_target(tmpl_start : tmpl_start + L - 1);
h_float = h_float - mean(h_float);
h_float = h_float / max(abs(h_float));         % Peak normalize to [-1, 1]
h_q15   = int16(round(h_float * 32767));

fid = fopen('template_0.mem', 'w');
for i = 1:L
    fprintf(fid, '%04X\n', typecast(h_q15(i), 'uint16'));
end
fclose(fid);
fprintf('Auto-selected template at index %d -> saved template_0.mem\n', tmpl_start);

%% ========================================================================
% 3. BUILD RMS-MATCHED TEST STREAM (Equal loudness for fair comparison)
% =========================================================================
pad_silence = zeros(400, 1);

% Grab a 1000-sample window around the chosen template
seg_start  = max(1, tmpl_start - 300);
seg_target = x_target(seg_start : min(end, seg_start + 1000));
seg_other  = x_other(300 : 1300);

% Match RMS loudness of both clips (simulates AGC / pre-normalized ESP32 clips)
seg_target = seg_target / rms(seg_target);
seg_other  = seg_other  / rms(seg_other);

stream_f = [pad_silence; seg_target; pad_silence; seg_other];
stream_f = stream_f + 0.15 * randn(size(stream_f));   % Add realistic noise
stream_f = stream_f / max(abs(stream_f));             % Fit in [-1, 1]
stream_q15 = int16(round(stream_f * 32767));

expected_peak_idx = length(pad_silence) + (tmpl_start - seg_start) + L;
%% ========================================================================
% 4. BIT-EXACT FIXED-POINT SLIDING CROSS-CORRELATION (Matches FPGA MAC)
% =========================================================================
N = length(stream_q15);
SHIFT = 22;               % Right-shift 48-bit MAC to fit 16-bit signed output

corr_acc48 = zeros(N, 1, 'int64');   % Exact 48-bit FPGA accumulator
corr_out16 = zeros(N, 1, 'int16');   % Scaled 16-bit score (for UART TX)

h_64 = int64(h_q15);
buf  = zeros(L, 1, 'int64');         % Circular/shift buffer initialized to 0

for n = 1:N
    % Shift in new 16-bit sample (oldest at buf(1), newest at buf(L))
    buf = [buf(2:end); int64(stream_q15(n))];
    
    % Exact integer dot product (matches Verilog acc <= acc + x * h)
    acc = sum(buf .* h_64);
    corr_acc48(n) = acc;

    scaled = bitshift(int64(acc), -SHIFT);
    % Arithmetic right-shift by 22 bits & saturate to int16
   
    corr_out16(n) = int16(max(-32768, min(32767, scaled)));
end

%% ========================================================================
% 5. THRESHOLD CALCULATION & VERIFICATION
% =========================================================================
target_region = abs(corr_out16(1 : 1800));
other_region  = abs(corr_out16(1801 : end));

[peak_target, peak_idx] = max(target_region);
peak_other = max(other_region);
threshold  = round((double(peak_target) + double(peak_other)) / 2);

fprintf('\n--- FIXED-POINT VERIFICATION RESULTS ---\n');
fprintf('Expected Peak Index : %d\n', expected_peak_idx);
fprintf('Detected Peak Index : %d\n', peak_idx);
fprintf('Target Peak (16-bit): %d\n', peak_target);
fprintf('Other Peak  (16-bit): %d\n', peak_other);
fprintf('Suggested Threshold : %d\n', threshold);

% Save golden reference for Vivado testbench comparison later
writematrix(stream_q15, 'test_input_q15.txt');
writematrix(corr_out16, 'golden_corr_out16.txt');

%% ========================================================================
% 6. PLOT RESULTS
% =========================================================================
figure('Name', 'Step 1: Single-Template Sliding Correlation', 'Color', 'w');

subplot(3,1,1);
plot(h_q15, 'b', 'LineWidth', 1.2);
title('1. Reference Template Stored in BRAM (256 samples, 16-bit signed)');
ylabel('int16'); grid on; xlim([1 L]);

subplot(3,1,2);
plot(stream_q15, 'k');
title('2. Incoming 16-bit Audio Stream (Target + Noise, then Non-Target)');
ylabel('int16'); grid on; xlim([1 N]);

subplot(3,1,3);
plot(abs(corr_out16), 'b', 'LineWidth', 1.2); hold on;
yline(threshold, 'r--', sprintf('Threshold = %d', threshold), 'LineWidth', 1.5);
xline(peak_idx, 'g--', sprintf('Detected @ n=%d', peak_idx), 'LineWidth', 1.2);
title('3. Scaled 16-bit Sliding Correlation |Score| (Matches FPGA Output)');
xlabel('Sample Index (n)'); ylabel('|Score| (int16)'); grid on; xlim([1 N]);