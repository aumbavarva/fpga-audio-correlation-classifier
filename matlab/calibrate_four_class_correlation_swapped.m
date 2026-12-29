
%% ============================================================
% FINAL FPGA FOUR-CHANNEL AUDIO CORRELATION ANALYSIS
%
% Categories:
%   1. Dog
%   2. Rain
%   3. Car Horn
%   4. Clapping
%
% Architecture:
%   Four parallel sliding cross-correlation channels
%
% Fixed-point:
%   Input       : Signed INT16
%   Template    : Signed Q1.15
%   Accumulator : 48-bit signed
%   SHIFT       : 22
%   Output      : Saturated 16-bit unsigned score
%
% IMPORTANT:
%   Templates and selection positions are LOCKED.
% ============================================================

clear;
clc;
close all;

%% 1. CONFIGURATION

CLASSES = {'dog','rain','car_horn','clapping'};

L = 256;
PREFIX = 256;
FS = 4000;

SHIFT = 22;
MAX_SCORE = 32767;

CONFIDENCE_LIMIT = 5;  % Percentage

OUTPUT_DIR = 'FINAL_FPGA_RESULTS';

if ~exist(OUTPUT_DIR,'dir')
    mkdir(OUTPUT_DIR);
end

%% 2. LOCKED TEMPLATE POSITIONS
%
% Positions are 1-based indices within the audio portion,
% excluding the initial 256 zero samples.
%
% Taken from template_selection(1).csv.

START_POS = [16897, 3425, 6209, 11905];

%% 3. LOAD REFERENCE AND TEST RECORDINGS

REF = cell(1,4);
TEST = cell(1,4);

fprintf('\n========== AUDIO LOADING ==========\n');

for c = 1:4

    REF{c} = read_audio_bin( ...
        [CLASSES{c} '_REF.bin']);

    TEST{c} = read_audio_bin( ...
        [CLASSES{c} '_TEST.bin']);

    % Remove initial 256-sample prefix
    REF{c} = REF{c}(PREFIX+1:end);
    TEST{c} = TEST{c}(PREFIX+1:end);

    fprintf('%-12s REF: %d | TEST: %d samples\n',...
        CLASSES{c},length(REF{c}),length(TEST{c}));

end

%% 4. EXTRACT LOCKED TEMPLATES

TEMPLATES = cell(1,4);

fprintf('\n========== TEMPLATE GENERATION ==========\n');

for c = 1:4

    x = double(REF{c});

    idx = START_POS(c);

    if idx < 1 || idx+L-1 > length(x)
        error('Invalid template position for %s',CLASSES{c});
    end

    % Extract selected 256-sample segment
    h = x(idx:idx+L-1);

    % Remove DC offset
    h = h - mean(h);

    % Normalize for Q1.15 representation
    peak = max(abs(h));

    if peak == 0
        error('Invalid zero template: %s',CLASSES{c});
    end

    h = h * (0.95*32767/peak);

    % Quantize to signed Q1.15
    TEMPLATES{c} = int16(round(h));

    % Export Vivado memory file
    hex_data = typecast(TEMPLATES{c}(:),'uint16');

    filename = fullfile(OUTPUT_DIR,...
        ['template_' CLASSES{c} '.mem']);

    fid = fopen(filename,'w');

    for k = 1:L
        fprintf(fid,'%04X\n',hex_data(k));
    end

    fclose(fid);

    fprintf('%-12s Start: %d | Peak: %.2f\n',...
        CLASSES{c},idx,peak);

end

%% 5. FOUR-CHANNEL SLIDING CORRELATION

SCORE_MATRIX = zeros(4,4);
PEAK_POSITION = zeros(4,4);

CORRELATION_TRACES = cell(4,4);

fprintf('\n========== SLIDING CORRELATION ==========\n');

for input_class = 1:4

    x = double(TEST{input_class});

    fprintf('\nInput: %s\n',CLASSES{input_class});

    for template_class = 1:4

        h = double(TEMPLATES{template_class});

        % Sliding dot product
        correlation = conv(x,flipud(h),'valid');

        % FPGA scaling
        scaled = floor(abs(correlation)/(2^SHIFT));

        % Saturation
        scaled = min(scaled,MAX_SCORE);

        % Peak score and location
        [peak_score,peak_index] = max(scaled);

        SCORE_MATRIX(input_class,template_class) = ...
            peak_score;

        PEAK_POSITION(input_class,template_class) = ...
            peak_index;

        CORRELATION_TRACES{input_class,template_class} = ...
            scaled;

        fprintf('%-12s Score: %5d | Position: %d\n',...
            CLASSES{template_class},...
            peak_score,peak_index);

    end

end

%% 6. SCORE MATRIX

fprintf('\n========== FINAL SCORE MATRIX ==========\n');

score_table = array2table(SCORE_MATRIX,...
    'VariableNames',CLASSES,...
    'RowNames',CLASSES);

disp(score_table);

writetable(score_table,...
    fullfile(OUTPUT_DIR,'final_score_matrix.csv'),...
    'WriteRowNames',true);

%% 7. WINNER AND CONFIDENCE ANALYSIS

fprintf('\n========== CLASSIFICATION ==========\n');

RESULTS = cell(4,6);

for r = 1:4

    scores = SCORE_MATRIX(r,:);

    [sorted_scores,order] = sort(scores,'descend');

    winner_index = order(1);

    winner_score = sorted_scores(1);

    second_score = sorted_scores(2);

    margin = winner_score-second_score;

    if winner_score > 0

        margin_percent = ...
            100*margin/winner_score;

    else

        margin_percent = 0;

    end

    predicted = CLASSES{winner_index};

    % Confidence decision
    if margin_percent >= CONFIDENCE_LIMIT

        status = 'CONFIDENT';

    else

        status = 'UNCERTAIN';

    end

    correct = strcmp(predicted,CLASSES{r});

    RESULTS(r,:) = { ...
        CLASSES{r},...
        predicted,...
        winner_score,...
        second_score,...
        margin_percent,...
        status};

    fprintf('\nInput: %s\n',CLASSES{r});

    fprintf('Prediction: %s\n',predicted);

    fprintf('Winner score: %d\n',winner_score);

    fprintf('Second score: %d\n',second_score);

    fprintf('Margin: %.2f%%\n',margin_percent);

    fprintf('Status: %s\n',status);

    fprintf('Correct class: %d\n',correct);

end

RESULT_TABLE = cell2table(RESULTS,...
    'VariableNames',{...
    'Input_Class',...
    'Predicted_Class',...
    'Winner_Score',...
    'Second_Score',...
    'Margin_Percent',...
    'Status'});

disp(RESULT_TABLE);

writetable(RESULT_TABLE,...
    fullfile(OUTPUT_DIR,'final_classification.csv'));

%% 8. SCORE MATRIX VISUALIZATION

figure('Name','Final Correlation Score Matrix');

imagesc(SCORE_MATRIX);

colorbar;

xticks(1:4);
yticks(1:4);

xticklabels(CLASSES);
yticklabels(CLASSES);

xlabel('Correlation Templates');
ylabel('Input Recordings');

title('Four-Channel Sliding Cross-Correlation');

for r = 1:4
    for c = 1:4

        text(c,r,num2str(SCORE_MATRIX(r,c)),...
            'HorizontalAlignment','center',...
            'FontWeight','bold',...
            'Color','white');

    end
end

saveas(gcf,...
    fullfile(OUTPUT_DIR,'final_score_matrix.png'));

%% 9. CORRELATION RESPONSE PLOTS

for r = 1:4

    figure('Name',[CLASSES{r} ' Correlation']);

    hold on;

    for c = 1:4

        trace = CORRELATION_TRACES{r,c};

        time = (0:length(trace)-1)/FS;

        plot(time,trace,'DisplayName',CLASSES{c});

    end

    xlabel('Time (seconds)');
    ylabel('Correlation Score');

    title([CLASSES{r} ' Input - Four Template Responses']);

    legend('Location','best');

    grid on;

    saveas(gcf,...
        fullfile(OUTPUT_DIR,...
        [CLASSES{r} '_final_correlation.png']));

end

%% 10. SAVE PEAK POSITIONS

position_table = array2table(PEAK_POSITION,...
    'VariableNames',CLASSES,...
    'RowNames',CLASSES);

writetable(position_table,...
    fullfile(OUTPUT_DIR,'peak_positions.csv'),...
    'WriteRowNames',true);

%% 11. FINAL SUMMARY

fprintf('\n========================================\n');
fprintf('FINAL FPGA AUDIO ANALYSIS COMPLETED\n');
fprintf('========================================\n');

fprintf('Classes             : 4\n');
fprintf('Template length     : %d\n',L);
fprintf('Sampling frequency  : %d Hz\n',FS);
fprintf('SHIFT               : %d\n',SHIFT);
fprintf('Template format     : Q1.15\n');
fprintf('Accumulator         : 48-bit\n');
fprintf('Output              : 16-bit saturated\n');

fprintf('\nResults saved in: %s\n',OUTPUT_DIR);

fprintf('\n========================================\n');

%% LOCAL FUNCTION

function x = read_audio_bin(filename)

    if ~isfile(filename)
        error('Missing file: %s',filename);
    end

    fid = fopen(filename,'r','ieee-le');

    if fid < 0
        error('Cannot open file: %s',filename);
    end

    x = fread(fid,inf,'int16=>int16');

    fclose(fid);

    if isempty(x)
        error('Empty file: %s',filename);
    end

end
