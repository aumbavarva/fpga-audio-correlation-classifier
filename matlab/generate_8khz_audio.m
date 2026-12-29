%% ============================================================
% 8 kHz FOUR-CHANNEL AUDIO & TEMPLATE GENERATOR (FAST UART TEST)
%
% Purpose:
%   Generates the exact same 4 sounds (horn, chirp, siren, buzzer)
%   at Fs = 8 kHz (160 kbps raw audio -> requires 460,800 or 921,600 baud).
%   Saves all outputs into the existing FINAL_FPGA_RESULTS_4kHz folder
%   with "_8kHz" suffixes so 4 kHz files remain untouched.
% ============================================================

clear;
clc;
close all;

%% 1. CONFIGURATION

CLASSES    = {'horn','chirp','siren','buzzer'};
DURATIONS  = [2, 3, 4, 5];     % Variable lengths (s) for async streaming test

L          = 256;              % 32 ms window at 8 kHz
PREFIX     = 256;              % Leading zero-flush samples for FPGA BRAM
FS         = 8000;             % 8 kHz sample rate (2x faster than baseline)
SHIFT      = 22;
MAX_SCORE  = 32767;
PLAY_AUDIO = false;            % Set true to play 8 kHz clips

% Save directly into the same folder as your 4 kHz results
OUTPUT_DIR = 'FINAL_FPGA_RESULTS_4kHz';
if ~exist(OUTPUT_DIR,'dir')
    mkdir(OUTPUT_DIR);
end

%% 2. GENERATE & SAVE 8 kHz VARIABLE-LENGTH REF / TEST AUDIO

REF  = cell(1,4);
TEST = cell(1,4);

fprintf('\n========== 8 kHz AUDIO GENERATION ==========\n');

for c = 1:4
    dur  = DURATIONS(c);
    N    = dur * FS;
    t_ev = (0:FS-1)' / FS;     % 1-second active event at 8 kHz

    switch c
        case 1 % Industrial Horn (320 Hz + 640 Hz)
            ev = 0.70*sin(2*pi*320*t_ev) + 0.30*sin(2*pi*640*t_ev);
        case 2 % Upward Sonar/Radar Chirp (400 -> 1600 Hz)
            ev = chirp(t_ev, 400, 1.0, 1600);
        case 3 % Downward Warning Siren (1400 -> 400 Hz)
            ev = chirp(t_ev, 1400, 1.0, 400);
        case 4 % Multi-Harmonic Buzzer (480 + 960 + 1440 Hz)
            ev = 0.50*sin(2*pi*480*t_ev) + 0.35*sin(2*pi*960*t_ev) + 0.15*sin(2*pi*1440*t_ev);
    end

    % Remove DC & RMS-normalize active event
    ev = ev - mean(ev);
    ev = ev / (rms(ev) + 1e-12) * 0.25;

    % Embed active event asynchronously inside variable-length clip
    sig_ref = zeros(N, 1);
    start_i = round((dur - 1) * 0.45 * FS) + 1;
    sig_ref(start_i : start_i + FS - 1) = ev;

    % Add light background noise (-25 dB) to TEST clip
    rng(200 + c);
    sig_test = sig_ref + 0.015 * randn(N, 1);

    sig_ref  = max(min(sig_ref,  0.9999), -1.0);
    sig_test = max(min(sig_test, 0.9999), -1.0);

    ref_q15  = int16(round(sig_ref  * 32767));
    test_q15 = int16(round(sig_test * 32767));

    % Save .bin (with 256-sample zero prefix) & playable .wav
    write_audio_bin(fullfile(OUTPUT_DIR, [CLASSES{c} '_REF_8kHz.bin']),  [zeros(PREFIX,1,'int16'); ref_q15]);
    write_audio_bin(fullfile(OUTPUT_DIR, [CLASSES{c} '_TEST_8kHz.bin']), [zeros(PREFIX,1,'int16'); test_q15]);
    audiowrite(fullfile(OUTPUT_DIR, sprintf('%s_%ds_8kHz.wav', CLASSES{c}, dur)), sig_test, FS);

    REF{c}  = ref_q15;
    TEST{c} = test_q15;

    fprintf('%-10s Duration: %ds | Samples: %d | Event Start: %.2fs\n', ...
        CLASSES{c}, dur, N, (start_i-1)/FS);

    if PLAY_AUDIO
        soundsc(sig_test, FS);
        pause(dur + 0.3);
    end
end

%% 3. EXTRACT EQUAL-ENERGY L2 TEMPLATES & EXPORT 8 kHz .mem FILES

TEMPLATES = cell(1,4);
TARGET_L2 = 0.25 * sqrt(L) * 32767;

fprintf('\n========== 8 kHz TEMPLATE GENERATION ==========\n');

for c = 1:4
    x = double(REF{c});
    [~, idx] = max(movsum(x.^2, L, 'Endpoints', 'discard'));
    h = x(idx : idx + L - 1);

    h = h - mean(h);
    h = h / (norm(h) + 1e-12) * TARGET_L2;
    h = max(min(h, 32767), -32768);

    TEMPLATES{c} = int16(round(h));

    hex_data = typecast(TEMPLATES{c}(:), 'uint16');
    filename = fullfile(OUTPUT_DIR, sprintf('template_%d_%s_8kHz.mem', c-1, CLASSES{c}));
    fid = fopen(filename, 'w');
    for k = 1:L
        fprintf(fid, '%04X\n', hex_data(k));
    end
    fclose(fid);

    fprintf('%-10s Start: %5d | L2 Norm: %.1f | Saved: %s\n', ...
        CLASSES{c}, idx, norm(double(TEMPLATES{c})), filename);
end

%% 4. FOUR-CHANNEL SLIDING CORRELATION & THRESHOLD VERIFICATION

SCORE_MATRIX = zeros(4,4);

for input_class = 1:4
    x = double(TEST{input_class});
    for template_class = 1:4
        h = double(TEMPLATES{template_class});
        correlation = conv(x, flipud(h), 'valid');
        scaled      = min(floor(abs(correlation) / (2^SHIFT)), MAX_SCORE);
        SCORE_MATRIX(input_class, template_class) = max(scaled);
    end
end

fprintf('\n========== 8 kHz THRESHOLD & SEPARATION MARGIN ==========\n');

THRESHOLDS = zeros(1,4);
RESULTS    = cell(4,7);

for c = 1:4
    target_peak   = SCORE_MATRIX(c, c);
    max_xcorr     = max(SCORE_MATRIX(setdiff(1:4, c), c));
    opt_thresh    = round((target_peak + max_xcorr) / 2);
    THRESHOLDS(c) = opt_thresh;

    sep_ratio  = target_peak / max(max_xcorr, 1);
    margin_pct = 100 * (target_peak - max_xcorr) / max(target_peak, 1);
    status     = 'FAIL';
    if (target_peak > opt_thresh) && (max_xcorr < opt_thresh)
        status = 'PASS (0 FP)';
    end

    RESULTS(c,:) = {CLASSES{c}, target_peak, max_xcorr, opt_thresh, sep_ratio, margin_pct, status};
    fprintf('Template %-6s | Target=%5d | Max_XCorr=%5d | THRESHOLD=%5d | Ratio=%.2fx | Margin=%.1f%% | %s\n', ...
        CLASSES{c}, target_peak, max_xcorr, opt_thresh, sep_ratio, margin_pct, status);
end

RESULT_TABLE = cell2table(RESULTS, 'VariableNames', ...
    {'Template','Target_Peak','Max_CrossCorr','Opt_Threshold','Sep_Ratio','Margin_Pct','Status'});
writetable(RESULT_TABLE, fullfile(OUTPUT_DIR, 'threshold_verification_8kHz.csv'));

%% 5. SAVE 8 kHz SCORE MATRIX PLOT

figure('Name','8 kHz Correlation Score Matrix','Color','w');
imagesc(SCORE_MATRIX);
colormap('parula'); colorbar;
xticks(1:4); yticks(1:4);
xticklabels(CLASSES); yticklabels(CLASSES);
xlabel('Correlation Templates (8 kHz)');
ylabel('Input Recordings (8 kHz)');
title('4-Channel Sliding Cross-Correlation (8 kHz, L=256)');

for r = 1:4
    for c = 1:4
        text(c, r, num2str(SCORE_MATRIX(r,c)), ...
            'HorizontalAlignment','center', 'FontWeight','bold', 'Color','white', 'FontSize',11);
    end
end
saveas(gcf, fullfile(OUTPUT_DIR, 'final_score_matrix_8kHz.png'));

fprintf('\n========== READY-TO-PASTE 8 kHz VERILOG THRESHOLDS ==========\n');
for c = 1:4
    fprintf('localparam signed [15:0] THRESH_%d_8K = 16''sd%d; // %s\n', ...
        c-1, THRESHOLDS(c), CLASSES{c});
end
fprintf('All 8 kHz files saved alongside 4 kHz files in: %s\n', OUTPUT_DIR);

%% LOCAL HELPER
function write_audio_bin(filename, data_int16)
    fid = fopen(filename, 'w', 'ieee-le');
    if fid < 0, error('Cannot write file: %s', filename); end
    fwrite(fid, data_int16, 'int16');
    fclose(fid);
end