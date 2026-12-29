%% Compare L=64 vs L=256 Separation Ratio (Chirp vs Gong) & Export gong_256.mem
clear; clc; close all;

% 1. Load built-in chirp & gong, resample to 4 kHz, RMS-normalize to Q1.15
s1 = load('chirp'); x_chirp = resample(s1.y, 4000, s1.Fs);
s2 = load('gong');  x_gong  = resample(s2.y, 4000, s2.Fs);

norm_q15 = @(x) int16(round(max(min((x - mean(x)) / (rms(x)+1e-12) * 0.25, 0.9999), -1.0) * 32767));
c_q15 = norm_q15(x_chirp);
g_q15 = norm_q15(x_gong);

% 2. Extract highest-energy 256-sample windows (and export gong_256.mem for Vivado)
[~, ic] = max(movsum(double(c_q15).^2, 256, 'Endpoints', 'discard'));
[~, ig] = max(movsum(double(g_q15).^2, 256, 'Endpoints', 'discard'));
tmpl_256 = double(c_q15(ic : ic+255));
gong_256 = g_q15(ig : ig+255);

fid = fopen('gong_256.mem', 'w');
fprintf(fid, '%04X\n', typecast(gong_256, 'uint16'));
fclose(fid);

% 3. Run sliding correlation for L=64 (SHIFT=20) and L=256 (SHIFT=22)
tmpl_64 = tmpl_256(1:64);

corr_c256 = abs(conv(double(c_q15), flipud(tmpl_256), 'valid')) / 2^22;
corr_g256 = abs(conv(double(g_q15), flipud(tmpl_256), 'valid')) / 2^22;

corr_c64  = abs(conv(double(c_q15), flipud(tmpl_64),  'valid')) / 2^20;
corr_g64  = abs(conv(double(g_q15), flipud(tmpl_64),  'valid')) / 2^20;

fprintf('L =  64 | Chirp Peak = %6.1f | Gong Peak = %6.1f | Separation = %.2fx\n', ...
    max(corr_c64),  max(corr_g64),  max(corr_c64)/max(corr_g64));
fprintf('L = 256 | Chirp Peak = %6.1f | Gong Peak = %6.1f | Separation = %.2fx\n', ...
    max(corr_c256), max(corr_g256), max(corr_c256)/max(corr_g256));

% 4. Normalized Comparison Plot (shows margin directly)
figure('Color', 'w');
subplot(2,1,1);
plot(corr_c64 / max(corr_c64), 'b'); hold on;
plot(corr_g64 / max(corr_c64), 'r'); grid on;
title(sprintf('L = 64 (16 ms) — Separation Ratio: %.2fx', max(corr_c64)/max(corr_g64)));
legend('Target (Chirp)', 'Non-Target (Gong)'); ylabel('Normalized Score');

subplot(2,1,2);
plot(corr_c256 / max(corr_c256), 'b'); hold on;
plot(corr_g256 / max(corr_c256), 'r'); grid on;
title(sprintf('L = 256 (64 ms) — Separation Ratio: %.2fx', max(corr_c256)/max(corr_g256)));
legend('Target (Chirp)', 'Non-Target (Gong)'); ylabel('Normalized Score'); xlabel('Sample');