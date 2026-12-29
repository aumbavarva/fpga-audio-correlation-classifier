%% Live FPGA Correlation Plotter with Separate Target / Non-Target Peak Tracking
clear; clc; close all;

% --- Configuration ---
COM_PORT    = "COM6";     % <-- Update to your Nexys A7 COM port
BAUD_RATE   = 115200;
THRESHOLD   = 4293;
NOISE_FLOOR = 250;        % Score above this starts a sound burst
SILENCE_GAP = 150;        % Consecutive quiet samples to end a burst
WIN_LEN     = 6000;       % Rolling plot window length

% --- Serial Setup ---
s = serialport(COM_PORT, BAUD_RATE);
flush(s);

% --- Figure Setup ---
fig = figure('Name', 'FPGA Real-Time Correlator', 'Color', [0.1 0.1 0.1]);
ax  = axes('Parent', fig, 'Color', [0.05 0.05 0.05], ...
           'XColor', 'w', 'YColor', 'w', 'GridColor', [0.3 0.3 0.3]);
hold(ax, 'on'); grid(ax, 'on');
ylim(ax, [0 9000]);
xlim(ax, [1 WIN_LEN]);
xlabel(ax, 'Sample Number', 'Color', 'w');
ylabel(ax, 'Correlation Score', 'Color', 'w');
title(ax, 'FPGA Live Sliding Cross-Correlation', 'Color', 'w', 'FontSize', 12);

y_buf = zeros(1, WIN_LEN);
hLine = plot(ax, 1:WIN_LEN, y_buf, 'w', 'LineWidth', 1.2);
yline(ax, THRESHOLD, 'r--', 'Threshold (4293)', 'LineWidth', 1.2, 'LabelHorizontalAlignment', 'right');

% Live Scoreboard HUD (top-left)
hText = text(ax, 150, 8200, ...
    sprintf('Target (Chirp) Max:    ---\nNon-Target (Gong) Max: ---\nLast Burst Peak:       ---'), ...
    'Color', 'y', 'FontName', 'FixedWidth', 'FontSize', 11, 'FontWeight', 'bold', ...
    'BackgroundColor', [0.15 0.15 0.15], 'EdgeColor', [0.5 0.5 0.5], 'Margin', 6);

% --- Burst Tracking State ---
in_burst       = false;
burst_peak     = 0;
quiet_cnt      = 0;
max_target     = 0;
max_nontarget  = 0;
last_peak      = 0;

disp('Listening to FPGA... Close the figure window to stop.');

while ishandle(fig)
    nBytes = s.NumBytesAvailable;
    if nBytes >= 2
        nSamples = floor(nBytes / 2);
        raw = read(s, nSamples, "int16");
        raw = double(raw(:)');

        % Update rolling plot buffer
        if nSamples >= WIN_LEN
            y_buf = raw(end-WIN_LEN+1:end);
        else
            y_buf = [y_buf(nSamples+1:end), raw];
        end

        % Track separate peaks per burst
        for k = 1:nSamples
            val = raw(k);
            if val > NOISE_FLOOR
                in_burst  = true;
                quiet_cnt = 0;
                if val > burst_peak
                    burst_peak = val;
                end
            elseif in_burst
                quiet_cnt = quiet_cnt + 1;
                if quiet_cnt >= SILENCE_GAP
                    % Burst finished — classify and update scoreboard
                    last_peak = burst_peak;
                    if burst_peak >= THRESHOLD
                        max_target = max(max_target, burst_peak);
                    else
                        max_nontarget = max(max_nontarget, burst_peak);
                    end
                    in_burst   = false;
                    burst_peak = 0;
                    quiet_cnt  = 0;
                end
            end
        end

        % Refresh plot and scoreboard
        set(hLine, 'YData', y_buf);
        set(hText, 'String', sprintf( ...
            'Target (Chirp) Max:    %d\nNon-Target (Gong) Max: %d\nLast Burst Peak:       %d', ...
            max_target, max_nontarget, last_peak));
        drawnow limitrate;
    else
        pause(0.005);
    end
end

clear s;
disp('Serial port closed.');