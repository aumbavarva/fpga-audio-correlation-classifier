%% Live FPGA UART Correlator Plotter (Separate 4-Ch Subplots + 1-Ch Mode)
clear; clc; close all;

% ================= USER SETTINGS =================
COM_PORT = "COM6";      % <-- Change to your Nexys A7 USB-UART port
MODE     = "4CH";       % "1CH" (SW[0]=0, 115200) or "4CH" (SW[0]=1, 921600)
WIN_LEN  = 2000;        % Number of live points shown per graph
% =================================================

if MODE == "1CH"
    BAUD = 115200;
else
    BAUD = 921600;
end

% Open Serial Port & Flush Old Bytes
s = serialport(COM_PORT, BAUD);
flush(s);
cleanupObj = onCleanup(@() clear('s'));

if MODE == "1CH"
    % =========================================================
    % SINGLE-CHANNEL BASELINE MODE (115,200 baud, 2-byte frames)
    % =========================================================
    fig = figure('Name', 'FPGA Live Correlator (1-Ch Baseline)', ...
                 'Color', 'w', 'Position', [100 100 1000 500]);
    buf = zeros(1, WIN_LEN);
    hLine = plot(buf, 'Color', [0.00 0.45 0.74], 'LineWidth', 1.6); hold on;
    yline(4293, '--r', 'Threshold = 4293', 'LineWidth', 1.4, 'LabelHorizontalAlignment', 'left');
    ylim([0 8500]); xlim([1 WIN_LEN]); grid on;
    xlabel('Sample Index'); ylabel('Correlation Score');
    hTitle = title('1-Ch Baseline (Chirp) | Peak: 0 | Status: Monitoring', 'FontSize', 12);
    peak_val = 0;

    fprintf('Listening on %s @ %d baud (1-Ch Mode). Press BTNC on FPGA, then trigger ESP32...\n', COM_PORT, BAUD);
    while ishandle(fig)
        nSamples = floor(s.NumBytesAvailable / 2);
        if nSamples > 0
            raw = double(abs(read(s, nSamples, "int16")));
            peak_val = max(peak_val, max(raw));

            if nSamples >= WIN_LEN
                buf = raw(end-WIN_LEN+1:end);
            else
                buf = [buf(nSamples+1:end), raw];
            end

            set(hLine, 'YData', buf);
            if max(raw) > 4293
                set(hTitle, 'String', sprintf('1-Ch Baseline | Peak: %d | STATUS: TARGET DETECTED (Chirp)', round(peak_val)), ...
                            'Color', [0.0 0.55 0.1]);
            else
                set(hTitle, 'String', sprintf('1-Ch Baseline | Live: %d | Peak: %d | Status: Monitoring', round(raw(end)), round(peak_val)), ...
                            'Color', [0.1 0.1 0.1]);
            end
            drawnow limitrate;
        else
            pause(0.005);
        end
    end

else
    % =========================================================
    % 4-CHANNEL PARALLEL MODE (921,600 baud, 10-byte synced frames)
    % =========================================================
    classes    = {'Channel 0: Horn', 'Channel 1: Chirp', 'Channel 2: Siren', 'Channel 3: Buzzer'};
    shortNames = {'HORN', 'CHIRP', 'SIREN', 'BUZZER'};
    thresholds = [2533, 2117, 2972, 3042];
    colors     = [0.85 0.33 0.10;   % Horn   (Orange)
                  0.00 0.45 0.74;   % Chirp  (Blue)
                  0.49 0.18 0.56;   % Siren  (Purple)
                  0.20 0.60 0.25];  % Buzzer (Green)

    fig = figure('Name', 'FPGA 4-Channel Parallel Correlator (Live)', ...
                 'Color', 'w', 'Position', [80 60 1200 720]);

    tlo = tiledlayout(2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    hBanner = title(tlo, 'CLASSIFIED SOUND: MONITORING...', ...
                    'FontSize', 15, 'FontWeight', 'bold', 'Color', [0.15 0.15 0.15]);

    buf     = zeros(4, WIN_LEN);
    peaks   = zeros(1, 4);
    hLines  = gobjects(1, 4);
    hTitles = gobjects(1, 4);
    hAxes   = gobjects(1, 4);

    for c = 1:4
        hAxes(c) = nexttile;
        hold on;
        hLines(c) = plot(buf(c,:), 'Color', colors(c,:), 'LineWidth', 1.6);
        yline(thresholds(c), '--r', sprintf('Target Threshold = %d', thresholds(c)), ...
              'LineWidth', 1.3, 'LabelHorizontalAlignment', 'left', 'FontWeight', 'bold');
        ylim([0 5200]);
        xlim([1 WIN_LEN]);
        grid on;
        xlabel('Sample Index');
        ylabel('Correlation Score');
        hTitles(c) = title(sprintf('%s | Peak: 0 | Monitoring', classes{c}), 'FontSize', 11);
    end

    rxBuf = uint8([]);
    lastWinner = "MONITORING...";
    fprintf('Listening on %s @ %d baud (4-Ch Separate Subplots). Trigger ESP32...\n', COM_PORT, BAUD);

    while ishandle(fig)
        nBytes = s.NumBytesAvailable;
        if nBytes > 0
            rxBuf = [rxBuf, read(s, nBytes, "uint8")];

            newScores = [];
            detFlags  = false(1, 4);
            anyDet    = false;
            winIdx    = 1;

            % Parse all complete 10-byte frames starting with 0xAA
            while numel(rxBuf) >= 10
                if rxBuf(1) ~= hex2dec('AA')
                    idx = find(rxBuf == hex2dec('AA'), 1, 'first');
                    if isempty(idx)
                        rxBuf = uint8([]);
                        break;
                    else
                        rxBuf = rxBuf(idx:end);
                        continue;
                    end
                end

                pkt   = rxBuf(1:10);
                rxBuf = rxBuf(11:end);

                flags = pkt(2);
                if bitand(bitshift(flags, -6), 1)
                    anyDet = true;
                    winIdx = bitand(bitshift(flags, -4), 3) + 1;
                end
                for c = 1:4
                    if bitand(bitshift(flags, -(c-1)), 1)
                        detFlags(c) = true;
                    end
                end

                s_vals = double(typecast(pkt(3:10), 'int16'));
                newScores = [newScores, s_vals(:)];
                peaks = max(peaks, s_vals);
            end

            if ~isempty(newScores)
                k = size(newScores, 2);
                if k >= WIN_LEN
                    buf = newScores(:, end-WIN_LEN+1:end);
                else
                    buf = [buf(:, k+1:end), newScores];
                end

                % Update each channel's separate graph & detection status
                for c = 1:4
                    set(hLines(c), 'YData', buf(c,:));
                    if detFlags(c) || max(newScores(c,:)) > thresholds(c)
                        set(hTitles(c), 'String', sprintf('%s | Peak: %d | [TARGET DETECTED]', ...
                            classes{c}, round(peaks(c))), 'Color', [0.0 0.55 0.1]);
                        set(hAxes(c), 'Color', [0.94 1.00 0.94]); % Subtle green highlight
                    else
                        set(hTitles(c), 'String', sprintf('%s | Peak: %d | Monitoring', ...
                            classes{c}, round(peaks(c))), 'Color', [0.1 0.1 0.1]);
                        set(hAxes(c), 'Color', [1 1 1]);
                    end
                end

                % Update top classification banner
                if anyDet
                    lastWinner = shortNames{winIdx};
                    set(hBanner, 'String', sprintf('CLASSIFIED SOUND: %s (Peak = %d)', ...
                        lastWinner, round(peaks(winIdx))), 'Color', [0.0 0.50 0.10]);
                end

                drawnow limitrate;
            end
        else
            pause(0.005);
        end
    end
end