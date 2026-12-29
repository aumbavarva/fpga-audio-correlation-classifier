%% ============================================================
% FINAL FPGA FOUR-CHANNEL AUDIO CORRELATION & THRESHOLD ANALYSIS
%
% Categories (Orthogonal Acoustic Alert & Telemetry Signals):
%   1. horn  (320 Hz + 640 Hz Industrial Horn)      - 2 s clip
%   2. chirp (400 -> 1600 Hz Sonar/Radar Chirp)     - 3 s clip
%   3. dtmf  (770 Hz + 1336 Hz DTMF Key '5')        - 4 s clip
%   4. alarm (1650 Hz Modulated Hazard Alarm)       - 5 s clip
%
% Fixed-point (Bit-Exact with Verilog correlator_single.v):
%   Input       : Signed INT16 (Q1.15)
%   Template    : Signed INT16 (Q1.15, Equal L2 Energy)
%   Accumulator : 48-bit signed
%   SHIFT       : 22
%   Output      : Saturated 16-bit unsigned score (0..32767)
% ============================================================

clear;
clc;
close all;

%% 1. CONFIGURATION

CLASSES = {'horn','chirp','siren','buzzer'};
DURATIONS  = [2, 3, 4, 5];     % Variable lengths (s) to prove async streaming

L          = 256;
PREFIX     = 256;              % Leading zero-flush samples for FPGA BRAM
FS         = 4000;             % Change to 8000 for high-baudrate UART test
SHIFT      = 22;
MAX_SCORE  = 32767;
PLAY_AUDIO = false;            % Set true to hear all 4 sounds

OUTPUT_DIR = sprintf('FINAL_FPGA_RESULTS_%dkHz', FS/1000);
if ~exist(OUTPUT_DIR,'dir')
    mkdir(OUTPUT_DIR);
end

%% 2. GENERATE & SAVE VARIABLE-LENGTH REF / TEST AUDIO (.bin & .wav)

REF  = cell(1,4);
TEST = cell(1,4);

fprintf('\n========== AUDIO GENERATION (%d Hz) ==========\n', FS);

for c = 1:4
    dur = DURATIONS(c);
    N   = dur * FS;
    t_ev = (0:FS-1)' / FS;     % 1-second active acoustic event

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
    sig_ref  = zeros(N, 1);
    start_i  = round((dur - 1) * 0.45 * FS) + 1;
    sig_ref(start_i : start_i + FS - 1) = ev;

    % Add realistic light background noise (-25 dB) to TEST clip
    rng(100 + c);
    sig_test = sig_ref + 0.015 * randn(N, 1);

    sig_ref  = max(min(sig_ref,  0.9999), -1.0);
    sig_test = max(min(sig_test, 0.9999), -1.0);

    ref_q15  = int16(round(sig_ref  * 32767));
    test_q15 = int16(round(sig_test * 32767));

    % Save .bin (with 256-sample zero prefix) & playable .wav
    write_audio_bin(fullfile(OUTPUT_DIR, [CLASSES{c} '_REF.bin']),  [zeros(PREFIX,1,'int16'); ref_q15]);
    write_audio_bin(fullfile(OUTPUT_DIR, [CLASSES{c} '_TEST.bin']), [zeros(PREFIX,1,'int16'); test_q15]);
    audiowrite(fullfile(OUTPUT_DIR, sprintf('%s_%ds.wav', CLASSES{c}, dur)), sig_test, FS);

    REF{c}  = ref_q15;
    TEST{c} = test_q15;

    fprintf('%-10s Duration: %ds | Samples: %d | Event Start: %.2fs\n', ...
        CLASSES{c}, dur, N, (start_i-1)/FS);

    if PLAY_AUDIO
        soundsc(sig_test, FS);
        pause(dur + 0.3);
    end
end

%% 3. EXTRACT EQUAL-ENERGY L2 TEMPLATES & EXPORT VIVADO .mem FILES

TEMPLATES = cell(1,4);
TARGET_L2 = 0.25 * sqrt(L) * 32767;   % Identical L2 energy across all 4 templates

fprintf('\n========== TEMPLATE GENERATION ==========\n');

for c = 1:4
    x = double(REF{c});

    % Automatically lock onto highest-energy 256-sample window
    [~, idx] = max(movsum(x.^2, L, 'Endpoints', 'discard'));
    h = x(idx : idx + L - 1);

    % Remove DC & normalize to STRICT EQUAL L2 ENERGY
    h = h - mean(h);
    h = h / (norm(h) + 1e-12) * TARGET_L2;
    h = max(min(h, 32767), -32768);

    TEMPLATES{c} = int16(round(h));

    % Export Vivado .mem file
    hex_data = typecast(TEMPLATES{c}(:), 'uint16');
    filename = fullfile(OUTPUT_DIR, sprintf('template_%d_%s.mem', c-1, CLASSES{c}));
    fid = fopen(filename, 'w');
    for k = 1:L
        fprintf(fid, '%04X\n', hex_data(k));
    end
    fclose(fid);

    fprintf('%-10s Start: %5d | L2 Norm: %.1f | Saved: %s\n', ...
        CLASSES{c}, idx, norm(double(TEMPLATES{c})), filename);
end

%% 4. FOUR-CHANNEL SLIDING CORRELATION (AUTO & CROSS-CORRELATION)

SCORE_MATRIX       = zeros(4,4);
PEAK_POSITION      = zeros(4,4);
CORRELATION_TRACES = cell(4,4);

fprintf('\n========== SLIDING CORRELATION ==========\n');

for input_class = 1:4
    x = double(TEST{input_class});
    fprintf('\nInput: %s (%ds)\n', CLASSES{input_class}, DURATIONS(input_class));

    for template_class = 1:4
        h = double(TEMPLATES{template_class});

        % Bit-exact FPGA sliding dot product
        correlation = conv(x, flipud(h), 'valid');
        scaled      = floor(abs(correlation) / (2^SHIFT));
        scaled      = min(scaled, MAX_SCORE);

        [peak_score, peak_index] = max(scaled);

        SCORE_MATRIX(input_class, template_class)       = peak_score;
        PEAK_POSITION(input_class, template_class)      = peak_index;
        CORRELATION_TRACES{input_class, template_class} = scaled;

        fprintf('  vs %-8s -> Peak: %5d | Sample: %5d (%.2fs)\n', ...
            CLASSES{template_class}, peak_score, peak_index, (peak_index-1)/FS);
    end
end

%% 5. THRESHOLD & SEPARATION MARGIN VERIFICATION

fprintf('\n========== THRESHOLD & SEPARATION MARGIN ==========\n');

THRESHOLDS = zeros(1,4);
RESULTS    = cell(4,7);

for c = 1:4
    % Column c = Template c's response to all 4 inputs
    target_peak   = SCORE_MATRIX(c, c);
    other_indices = setdiff(1:4, c);
    max_xcorr     = max(SCORE_MATRIX(other_indices, c));

    % Midpoint threshold maximizes noise margin on both sides
    opt_thresh = round((target_peak + max_xcorr) / 2);
    THRESHOLDS(c) = opt_thresh;

    sep_ratio  = target_peak / max(max_xcorr, 1);
    margin_pct = 100 * (target_peak - max_xcorr) / max(target_peak, 1);

    % Verify zero false positives & 100% true detection
    tp_ok = (target_peak > opt_thresh);
    fp_ok = (max_xcorr   < opt_thresh);
    if tp_ok && fp_ok
        status = 'PASS (0 FP)';
    else
        status = 'FAIL';
    end

    RESULTS(c,:) = {CLASSES{c}, target_peak, max_xcorr, opt_thresh, sep_ratio, margin_pct, status};

    fprintf('Template %-6s | Target=%5d | Max_XCorr=%5d | THRESHOLD=%5d | Ratio=%.2fx | Margin=%.1f%% | %s\n', ...
        CLASSES{c}, target_peak, max_xcorr, opt_thresh, sep_ratio, margin_pct, status);
end

RESULT_TABLE = cell2table(RESULTS, 'VariableNames', ...
    {'Template','Target_Peak','Max_CrossCorr','Opt_Threshold','Sep_Ratio','Margin_Pct','Status'});
writetable(RESULT_TABLE, fullfile(OUTPUT_DIR, 'threshold_verification.csv'));

score_table = array2table(SCORE_MATRIX, 'VariableNames', CLASSES, 'RowNames', CLASSES);
writetable(score_table, fullfile(OUTPUT_DIR, 'final_score_matrix.csv'), 'WriteRowNames', true);

%% 6. SCORE MATRIX VISUALIZATION

figure('Name','Final Correlation Score Matrix','Color','w');
imagesc(SCORE_MATRIX);
colormap('parula'); colorbar;
xticks(1:4); yticks(1:4);
xticklabels(CLASSES); yticklabels(CLASSES);
xlabel('Correlation Templates');
ylabel('Input Recordings');
title(sprintf('4-Channel Sliding Cross-Correlation (%d kHz, L=%d)', FS/1000, L));

for r = 1:4
    for c = 1:4
        text(c, r, num2str(SCORE_MATRIX(r,c)), ...
            'HorizontalAlignment','center', 'FontWeight','bold', 'Color','white', 'FontSize',11);
    end
end
saveas(gcf, fullfile(OUTPUT_DIR, 'final_score_matrix.png'));

%% 7. CORRELATION RESPONSE PLOTS WITH THRESHOLD LINE

colors = lines(4);

for r = 1:4
    figure('Name', [CLASSES{r} ' Correlation'], 'Color', 'w');
    hold on;

    for c = 1:4
        trace = CORRELATION_TRACES{r,c};
        time  = (0:length(trace)-1) / FS;
        if c == r
            plot(time, trace, 'Color', colors(c,:), 'LineWidth', 1.8, ...
                'DisplayName', [CLASSES{c} ' (Target)']);
        else
            plot(time, trace, 'Color', colors(c,:), 'LineWidth', 1.0, ...
                'DisplayName', [CLASSES{c} ' (Cross-Corr)']);
        end
    end

    % Plot verified Threshold line for this channel
    yline(THRESHOLDS(r), '--r', sprintf('Threshold = %d', THRESHOLDS(r)), ...
        'LineWidth', 1.5, 'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');

    xlabel('Time (seconds)');
    ylabel('Fixed-Point Correlation Score');
    title(sprintf('Input: %s (%ds) — Auto vs. Cross-Correlation (Sep: %.2fx)', ...
        CLASSES{r}, DURATIONS(r), RESULTS{r,5}));
    legend('Location', 'best');
    grid on;

    saveas(gcf, fullfile(OUTPUT_DIR, [CLASSES{r} '_final_correlation.png']));
end

%% 8. VERILOG PARAMETER SUMMARY

fprintf('\n========== READY-TO-PASTE VERILOG THRESHOLDS ==========\n');
for c = 1:4
    fprintf('localparam signed [15:0] THRESH_%d = 16''sd%d; // %s\n', ...
        c-1, THRESHOLDS(c), CLASSES{c});
end
fprintf('All plots, CSVs, .wav, .bin, and .mem files saved in: %s\n', OUTPUT_DIR);

%% LOCAL HELPER FUNCTION

function write_audio_bin(filename, data_int16)
    fid = fopen(filename, 'w', 'ieee-le');
    if fid < 0
        error('Cannot write file: %s', filename);
    end
    fwrite(fid, data_int16, 'int16');
    fclose(fid);
end