function fpga_live_dashboard()
% Live Switchable FPGA Correlator Dashboard (Dark Theme, Fixed COM Port)

% ================= FIXED PORT SETTING =================
COM_PORT   = "COM6";   % <-- Set your fixed Nexys A7 COM port here
% ======================================================

WIN_LEN    = 2000;
THRESH_1CH = 4293;
CLASSES    = {'Channel 0: Horn', 'Channel 1: Chirp', 'Channel 2: Siren', 'Channel 3: Buzzer'};
SHORT_NAME = {'HORN', 'CHIRP', 'SIREN', 'BUZZER'};
THRESH_4CH = [2533, 2117, 2972, 3042];
COLORS_4CH = [1.00 0.55 0.15;   % Horn   (Orange)
              0.00 0.85 1.00;   % Chirp  (Cyan)
              0.85 0.35 1.00;   % Siren  (Violet)
              0.30 0.95 0.35];  % Buzzer (Green)

state.currentMode  = "4CH";
state.pendingMode  = "";
state.resetReq     = false;
state.reconnectReq = false;
state.s            = [];
state.rxBuf        = uint8([]);

fig = figure('Name', sprintf('Nexys A7 Live Correlator (%s)', COM_PORT), ...
             'Color', 'k', 'Position', [70 50 1260 760], ...
             'NumberTitle', 'off', 'CloseRequestFcn', @onClose);

cleanupAll = onCleanup(@() safeCleanup());

btn1Ch = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', '1-Ch (SW[0]=0 | 115200)', ...
    'Units', 'normalized', 'Position', [0.015 0.935 0.20 0.05], ...
    'FontWeight', 'bold', 'FontSize', 9.5, 'Callback', @(~,~) requestMode("1CH"));

btn4Ch = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', '4-Ch (SW[0]=1 | 921600)', ...
    'Units', 'normalized', 'Position', [0.225 0.935 0.20 0.05], ...
    'FontWeight', 'bold', 'FontSize', 9.5, 'Callback', @(~,~) requestMode("4CH"));

uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', 'Reconnect', ...
    'Units', 'normalized', 'Position', [0.435 0.935 0.10 0.05], ...
    'BackgroundColor', [0.22 0.22 0.22], 'ForegroundColor', 'w', ...
    'FontWeight', 'bold', 'FontSize', 9.5, 'Callback', @(~,~) requestReconnect());

hPortStatus = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', sprintf('Connecting to %s...', COM_PORT), ...
    'Units', 'normalized', 'Position', [0.545 0.938 0.325 0.042], ...
    'BackgroundColor', 'k', 'ForegroundColor', [0.75 0.75 0.75], ...
    'FontSize', 9.5, 'FontWeight', 'bold', 'HorizontalAlignment', 'left');

uicontrol('Parent', fig, 'Style', 'pushbutton', 'String', 'Reset Peaks', ...
    'Units', 'normalized', 'Position', [0.88 0.935 0.105 0.05], ...
    'BackgroundColor', [0.22 0.22 0.22], 'ForegroundColor', 'w', ...
    'FontWeight', 'bold', 'FontSize', 9.5, 'Callback', @(~,~) requestReset());

% 1-Ch Panel
panel1Ch = uipanel('Parent', fig, 'Units', 'normalized', ...
    'Position', [0.01 0.01 0.98 0.915], 'BackgroundColor', 'k', 'BorderType', 'none');

ax1 = axes('Parent', panel1Ch, 'Color', 'k', 'XColor', 'w', 'YColor', 'w', ...
    'GridColor', [0.35 0.35 0.35], 'GridAlpha', 0.6, 'LineWidth', 1.1, 'FontSize', 10);
hold(ax1, 'on'); grid(ax1, 'on');

buf1   = zeros(1, WIN_LEN);
peak1  = 0;
hLine1 = plot(ax1, buf1, 'Color', [0.00 0.85 1.00], 'LineWidth', 1.8);
yline(ax1, THRESH_1CH, '--', sprintf('Threshold = %d', THRESH_1CH), ...
    'Color', [1.00 0.30 0.30], 'LineWidth', 1.5, ...
    'LabelHorizontalAlignment', 'left', 'FontWeight', 'bold');

ylim(ax1, [0 8500]); xlim(ax1, [1 WIN_LEN]);
xlabel(ax1, 'Sample Index', 'Color', 'w', 'FontWeight', 'bold');
ylabel(ax1, 'Correlation Score', 'Color', 'w', 'FontWeight', 'bold');
hTitle1 = title(ax1, '1-Ch Baseline (Chirp) | STATUS: MONITORING...', ...
    'Color', 'w', 'FontSize', 13, 'FontWeight', 'bold');

hBox1 = text(ax1, 0.98, 0.95, sprintf('Live Score: 0\nPeak Score: 0\nThreshold:  %d', THRESH_1CH), ...
    'Units', 'normalized', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', ...
    'Color', 'w', 'BackgroundColor', [0.12 0.12 0.12], 'EdgeColor', [0.5 0.5 0.5], ...
    'FontName', 'Consolas', 'FontSize', 11, 'Margin', 6);

% 4-Ch Panel
panel4Ch = uipanel('Parent', fig, 'Units', 'normalized', ...
    'Position', [0.01 0.01 0.98 0.915], 'BackgroundColor', 'k', 'BorderType', 'none');

tlo = tiledlayout(panel4Ch, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
hBanner4 = title(tlo, 'CLASSIFIED SOUND: MONITORING...', ...
    'FontSize', 15, 'FontWeight', 'bold', 'Color', 'w');

buf4     = zeros(4, WIN_LEN);
peaks4   = zeros(1, 4);
hAxes4   = gobjects(1, 4);
hLines4  = gobjects(1, 4);
hTitles4 = gobjects(1, 4);

for c = 1:4
    hAxes4(c) = nexttile(tlo);
    set(hAxes4(c), 'Color', 'k', 'XColor', 'w', 'YColor', 'w', ...
        'GridColor', [0.35 0.35 0.35], 'GridAlpha', 0.6, 'LineWidth', 1.1, 'FontSize', 10);
    hold(hAxes4(c), 'on'); grid(hAxes4(c), 'on');

    hLines4(c) = plot(hAxes4(c), buf4(c,:), 'Color', COLORS_4CH(c,:), 'LineWidth', 1.7);
    yline(hAxes4(c), THRESH_4CH(c), '--', sprintf('Threshold = %d', THRESH_4CH(c)), ...
        'Color', [1.00 0.30 0.30], 'LineWidth', 1.3, ...
        'LabelHorizontalAlignment', 'left', 'FontWeight', 'bold');

    ylim(hAxes4(c), [0 5200]); xlim(hAxes4(c), [1 WIN_LEN]);
    xlabel(hAxes4(c), 'Sample Index', 'Color', 'w');
    ylabel(hAxes4(c), 'Correlation Score', 'Color', 'w');
    hTitles4(c) = title(hAxes4(c), sprintf('%s | Peak: 0 | Monitoring', CLASSES{c}), ...
        'Color', 'w', 'FontSize', 11, 'FontWeight', 'bold');
end

applyMode(state.currentMode);

while isvalid(fig)
    if state.pendingMode ~= ""
        newMode = state.pendingMode;
        state.pendingMode = "";
        applyMode(newMode);
    end

    if state.reconnectReq
        state.reconnectReq = false;
        applyMode(state.currentMode);
    end

    if state.resetReq
        state.resetReq = false;
        doReset();
    end

    if isempty(state.s) || ~isvalid(state.s)
        pause(0.05);
        continue;
    end

    if state.currentMode == "1CH"
        nSamples = floor(state.s.NumBytesAvailable / 2);
        if nSamples > 0
            raw = double(abs(read(state.s, nSamples, "int16")));
            peak1 = max(peak1, max(raw));
            if nSamples >= WIN_LEN
                buf1 = raw(end-WIN_LEN+1:end);
            else
                buf1 = [buf1(nSamples+1:end), raw];
            end
            set(hLine1, 'YData', buf1);
            set(hBox1, 'String', sprintf('Live Score: %d\nPeak Score: %d\nThreshold:  %d', ...
                round(raw(end)), round(peak1), THRESH_1CH));
            if max(raw) > THRESH_1CH
                set(hTitle1, 'String', sprintf('1-Ch Baseline | TARGET DETECTED (Chirp) | Peak = %d', round(peak1)), ...
                    'Color', [0.25 1.00 0.35]);
                set(ax1, 'Color', [0.03 0.14 0.05]);
            else
                set(hTitle1, 'String', sprintf('1-Ch Baseline | Monitoring | Peak = %d', round(peak1)), ...
                    'Color', 'w');
                set(ax1, 'Color', 'k');
            end
            drawnow limitrate;
        else
            pause(0.005);
        end
    else
        nBytes = state.s.NumBytesAvailable;
        if nBytes > 0
            state.rxBuf = [state.rxBuf, read(state.s, nBytes, "uint8")];
            newScores = [];
            detFlags  = false(1, 4);
            anyDet    = false;
            winIdx    = 1;

            while numel(state.rxBuf) >= 10
                if state.rxBuf(1) ~= hex2dec('AA')
                    idx = find(state.rxBuf == hex2dec('AA'), 1, 'first');
                    if isempty(idx)
                        state.rxBuf = uint8([]);
                        break;
                    else
                        state.rxBuf = state.rxBuf(idx:end);
                        continue;
                    end
                end

                pkt = state.rxBuf(1:10);
                state.rxBuf = state.rxBuf(11:end);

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
                peaks4 = max(peaks4, s_vals);
            end

            if ~isempty(newScores)
                k = size(newScores, 2);
                if k >= WIN_LEN
                    buf4 = newScores(:, end-WIN_LEN+1:end);
                else
                    buf4 = [buf4(:, k+1:end), newScores];
                end

                for c = 1:4
                    set(hLines4(c), 'YData', buf4(c,:));
                    if detFlags(c) || max(newScores(c,:)) > THRESH_4CH(c)
                        set(hTitles4(c), 'String', sprintf('%s | Peak: %d | [TARGET DETECTED]', ...
                            CLASSES{c}, round(peaks4(c))), 'Color', [0.25 1.00 0.35]);
                        set(hAxes4(c), 'Color', [0.03 0.14 0.05]);
                    else
                        set(hTitles4(c), 'String', sprintf('%s | Peak: %d | Monitoring', ...
                            CLASSES{c}, round(peaks4(c))), 'Color', 'w');
                        set(hAxes4(c), 'Color', 'k');
                    end
                end

                if anyDet
                    set(hBanner4, 'String', sprintf('CLASSIFIED SOUND: %s (Peak = %d)', ...
                        SHORT_NAME{winIdx}, round(peaks4(winIdx))), 'Color', [0.25 1.00 0.35]);
                end
                drawnow limitrate;
            end
        else
            pause(0.005);
        end
    end
end

    function requestMode(m)
        if m ~= state.currentMode
            state.pendingMode = m;
        end
    end

    function requestReconnect()
        state.reconnectReq = true;
    end

    function requestReset()
        state.resetReq = true;
    end

    function applyMode(m)
        state.currentMode = m;
        state.rxBuf = uint8([]);

        if ~isempty(state.s) && isvalid(state.s)
            delete(state.s);
        end
        state.s = [];

        % Release any leftover MATLAB handle holding this fixed port
        oldPorts = serialportfind("Port", COM_PORT);
        if ~isempty(oldPorts)
            delete(oldPorts);
        end
        pause(0.05);

        if m == "1CH"
            baud = 115200;
            set(panel1Ch, 'Visible', 'on');
            set(panel4Ch, 'Visible', 'off');
            set(btn1Ch, 'BackgroundColor', [0.00 0.55 0.85], 'ForegroundColor', 'w');
            set(btn4Ch, 'BackgroundColor', [0.18 0.18 0.18], 'ForegroundColor', [0.7 0.7 0.7]);
        else
            baud = 921600;
            set(panel1Ch, 'Visible', 'off');
            set(panel4Ch, 'Visible', 'on');
            set(btn4Ch, 'BackgroundColor', [0.00 0.55 0.85], 'ForegroundColor', 'w');
            set(btn1Ch, 'BackgroundColor', [0.18 0.18 0.18], 'ForegroundColor', [0.7 0.7 0.7]);
        end

        doReset();

        try
            state.s = serialport(COM_PORT, baud, "Timeout", 2);
            flush(state.s);
            set(hPortStatus, 'String', sprintf('Connected: %s @ %d baud (%s)', COM_PORT, baud, m), ...
                'ForegroundColor', [0.25 1.00 0.35]);
        catch ME
            state.s = [];
            set(hPortStatus, 'String', sprintf('Failed on %s: %s', COM_PORT, ME.message), ...
                'ForegroundColor', [1.00 0.35 0.35]);
        end
        drawnow;
    end

    function doReset()
        peak1   = 0;
        buf1(:) = 0;
        set(hLine1, 'YData', buf1);
        set(ax1, 'Color', 'k');
        set(hTitle1, 'String', '1-Ch Baseline (Chirp) | STATUS: MONITORING...', 'Color', 'w');
        set(hBox1, 'String', sprintf('Live Score: 0\nPeak Score: 0\nThreshold:  %d', THRESH_1CH));

        peaks4(:) = 0;
        buf4(:,:) = 0;
        for idx = 1:4
            set(hLines4(idx), 'YData', buf4(idx,:));
            set(hAxes4(idx), 'Color', 'k');
            set(hTitles4(idx), 'String', sprintf('%s | Peak: 0 | Monitoring', CLASSES{idx}), 'Color', 'w');
        end
        set(hBanner4, 'String', 'CLASSIFIED SOUND: MONITORING...', 'Color', 'w');
    end

    function onClose(~, ~)
        safeCleanup();
    end

    function safeCleanup()
        if ~isempty(state.s) && isvalid(state.s)
            delete(state.s);
        end
        state.s = [];
        if isvalid(fig)
            delete(fig);
        end
    end
end