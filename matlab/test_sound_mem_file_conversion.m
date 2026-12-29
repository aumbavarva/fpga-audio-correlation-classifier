%% 1. Load Audio (Built-in for instant testing, or swap with audioread)
s_target = load('chirp.mat');   % Target sound (Class 1)
s_other  = load('gong.mat');    % Different sound (Negative test)

x_target = s_target.y(:);
x_other  = s_other.y(:);
Fs       = s_target.Fs;         % 8192 Hz

% --- To use ESC-50 .wav files instead, uncomment below: ---
% [x_target, Fs] = audioread('dog_bark.wav');
% [x_other,  ~]  = audioread('cat_meow.wav');
% x_target = resample(x_target(:,1), 8000, Fs);
% x_other  = resample(x_other(:,1),  8000, Fs);

%% 2. Choose a 256-Sample Reference Frame & Quantize to 16-bit Signed (Q1.15)
L = 256;                        % Template length (fits easily in 1 BRAM)
start_idx = 1000;               % Pick an active region of the sound

template_f = x_target(start_idx : start_idx + L - 1);
template_f = template_f - mean(template_f);            % Remove DC offset
template_f = template_f / max(abs(template_f));        % Normalize peak to [-1, 1]

% Quantize to 16-bit signed integer (int16: -32768 to 32767)
template_q15 = int16(round(template_f * 32767));

%% 3. Export Vivado BRAM .coe File (Hexadecimal, 16-bit Signed)
fid = fopen('template_chirp.coe', 'w');
fprintf(fid, 'memory_initialization_radix=16;\n');
fprintf(fid, 'memory_initialization_vector=\n');
for i = 1:L
    % Cast signed int16 to uint16 to print exact 2's complement 4-digit hex
    hex_val = dec2hex(typecast(template_q15(i), 'uint16'), 4);
    if i < L
        fprintf(fid, '%s,\n', hex_val);
    else
        fprintf(fid, '%s;\n', hex_val);
    end
end
fclose(fid);
fprintf('Saved Vivado BRAM file: template_chirp.coe (%d samples)\n', L);

%% 4. Prepare 16-bit Signed Test Inputs (Same Sound + Noise vs. Other Sound)
% Test 1: Same sound with added noise (simulating real/noisy input)
test_match_f = x_target(500:2500) + 0.15 * randn(2001, 1);
test_match_f = test_match_f / max(abs(test_match_f));
test_match_q15 = int16(round(test_match_f * 32767));

% Test 2: Different sound
test_other_f = x_other(500:2500);
test_other_f = test_other_f / max(abs(test_other_f));
test_other_q15 = int16(round(test_other_f * 32767));

%% 5. Bit-Accurate Fixed-Point Sliding Cross-Correlation (Matches FPGA MAC)
% Use int64 accumulator to mirror a 48-bit DSP48 accumulator without overflow
corr_match = zeros(length(test_match_q15) - L + 1, 1, 'int64');
corr_other = zeros(length(test_other_q15) - L + 1, 1, 'int64');

h = int64(template_q15);
for n = 1:length(corr_match)
    win_m = int64(test_match_q15(n : n + L - 1));
    win_o = int64(test_other_q15(n : n + L - 1));
    corr_match(n) = sum(win_m .* h);
    corr_other(n) = sum(win_o .* h);
end

%% 6. Compute Scores & Suggested Threshold
peak_match = max(abs(corr_match));
peak_other = max(abs(corr_other));
threshold  = (peak_match + peak_other) / 2;   % Midpoint threshold

fprintf('Peak Score (Target + Noise): %d\n', peak_match);
fprintf('Peak Score (Other Sound):    %d\n', peak_other);
fprintf('Suggested FPGA Threshold:    %d\n', round(threshold));

%% 7. Plot Real-Time Detection View
figure;
subplot(2,1,1);
plot(abs(corr_match), 'b', 'LineWidth', 1.2); hold on;
yline(threshold, 'r--', 'Threshold', 'LineWidth', 1.5);
title('Fixed-Point Correlator Output: Target Sound (+ Noise)');
ylabel('|MAC Score|'); grid on;

subplot(2,1,2);
plot(abs(corr_other), 'k', 'LineWidth', 1.2); hold on;
yline(threshold, 'r--', 'Threshold', 'LineWidth', 1.5);
title('Fixed-Point Correlator Output: Non-Target Sound');
xlabel('Sample Index (n)'); ylabel('|MAC Score|'); grid on;