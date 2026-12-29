% %% Export audio_clips.h for ESP32 (Run while workspace variables are loaded)
% pad = zeros(300, 1);
% 
% % Build standalone Target and Non-Target clips with the same scaling as stream_q15
% peak_scale = max(abs([seg_target; seg_other]));
% target_q15 = int16(round(([pad; seg_target; pad] / peak_scale) * 32767));
% other_q15  = int16(round(([pad; seg_other;  pad] / peak_scale) * 32767));
% 
% fid = fopen('audio_clips.h', 'w');
% fprintf(fid, '#ifndef AUDIO_CLIPS_H\n#define AUDIO_CLIPS_H\n#include <stdint.h>\n\n');
% 
% write_c_array(fid, 'clip_full',   stream_q15);
% write_c_array(fid, 'clip_target', target_q15);
% write_c_array(fid, 'clip_other',  other_q15);
% 
% fprintf(fid, '#endif\n');
% fclose(fid);
% disp('Saved audio_clips.h — copy this file into your ESP32 Arduino sketch folder.');
% 
% function write_c_array(fid, name, arr)
% fprintf(fid, 'const int %s_len = %d;\n', name, length(arr));
% fprintf(fid, 'const int16_t %s[%d] = {\n', name, length(arr));
% for i = 1:length(arr)
%     fprintf(fid, '%d', arr(i));
%     if i < length(arr), fprintf(fid, ','); end
%     if mod(i, 16) == 0, fprintf(fid, '\n'); end
% end
% fprintf(fid, '\n};\n\n');
% end

%% Generate 1-Ch Clips (Native Samples, No Resample) & Pack All 6 into audio_clips.h
clear; clc;

PAD = 300;   % Leading & trailing zero-flush samples

% ---------------------------------------------------------
% 1. Load Native 1-Ch Chirp & Gong (NO resample — preserves 2-4 kHz chirp)
% ---------------------------------------------------------
s_chirp = load('chirp');
c_sig   = s_chirp.y(:) - mean(s_chirp.y);

s_gong  = load('gong');
g_sig   = s_gong.y(:)  - mean(s_gong.y);

% Joint peak normalization (matches original working script)
peak_scale = max(abs([c_sig; g_sig])) + 1e-12;

pad_zeros = zeros(PAD, 1);
c_q15 = int16(max(min(round(([pad_zeros; c_sig; pad_zeros] / peak_scale) * 32767), 32767), -32768));
g_q15 = int16(max(min(round(([pad_zeros; g_sig; pad_zeros] / peak_scale) * 32767), 32767), -32768));

fid = fopen('chirp_TEST.bin', 'w', 'ieee-le'); fwrite(fid, c_q15, 'int16'); fclose(fid);
fid = fopen('gong_TEST.bin',  'w', 'ieee-le'); fwrite(fid, g_q15, 'int16'); fclose(fid);

% Quick sanity check against template_0.mem if present in current folder
if exist('template_0.mem', 'file')
    hex_lines = readlines('template_0.mem');
    hex_lines = hex_lines(strlength(strtrim(hex_lines)) > 0);
    h_u16     = uint16(hex2dec(hex_lines));
    h_q15     = double(typecast(h_u16, 'int16'));

    pk_chirp = max(floor(abs(conv(double(c_q15), flipud(h_q15), 'valid')) / 2^22));
    pk_gong  = max(floor(abs(conv(double(g_q15), flipud(h_q15), 'valid')) / 2^22));
    fprintf('Expected FPGA Scores vs template_0.mem -> Chirp: %d | Gong: %d (Threshold: 4293)\n\n', ...
        pk_chirp, pk_gong);
end

% ---------------------------------------------------------
% 2. Pack All 6 Clips into ESP32 Header (audio_clips.h)
% ---------------------------------------------------------
files = {
    'chirp_1ch',  'chirp_TEST.bin';                             % Btn 1: Initial 1-Ch Target
    'gong_1ch',   'gong_TEST.bin';                              % Btn 2: Initial 1-Ch Non-Target
    'horn_4ch',   'FINAL_FPGA_RESULTS_4kHz/horn_TEST.bin';      % Btn 3: 4-Ch Horn (2s)
    'chirp_4ch',  'FINAL_FPGA_RESULTS_4kHz/chirp_TEST.bin';     % Btn 4: 4-Ch Chirp (3s)
    'siren_4ch',  'FINAL_FPGA_RESULTS_4kHz/siren_TEST.bin';     % Btn 5: 4-Ch Siren (4s)
    'buzzer_4ch', 'FINAL_FPGA_RESULTS_4kHz/buzzer_TEST.bin'     % Btn 6: 4-Ch Buzzer (5s)
};

fid_out = fopen('audio_clips.h', 'w');
fprintf(fid_out, '#pragma once\n#include <stdint.h>\n\n');

for i = 1:size(files, 1)
    name = files{i, 1};
    path = files{i, 2};
    fid_in = fopen(path, 'r', 'ieee-le');
    if fid_in < 0
        error('Cannot open %s — check the path!', path);
    end
    data = fread(fid_in, inf, 'int16=>int16');
    fclose(fid_in);

    fprintf(fid_out, 'const uint32_t %s_len = %d;\n', name, length(data));
    fprintf(fid_out, 'const int16_t %s_data[%d] = {\n', name, length(data));
    for k = 1:length(data)
        fprintf(fid_out, '%d', data(k));
        if k < length(data), fprintf(fid_out, ','); end
        if mod(k, 16) == 0,  fprintf(fid_out, '\n'); end
    end
    fprintf(fid_out, '\n};\n\n');
    fprintf('Packed %-12s : %6d samples (%.1f KB)\n', name, length(data), length(data)*2/1024);
end

fclose(fid_out);
fprintf('\nDone! Copy audio_clips.h to your ESP32 sketch folder and re-flash.\n');