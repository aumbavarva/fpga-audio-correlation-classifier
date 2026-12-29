% files = {'chirp.mat', 'gong.mat', 'train.mat', 'laughter.mat', 'splat.mat', 'handel.mat'};
% 
% for i = 1:length(files)
%     s = load(files{i});
%     fprintf('Now playing: %s (Fs = %d Hz, %.2f sec)\n', files{i}, s.Fs, length(s.y)/s.Fs);
% 
%     soundsc(s.y, s.Fs);                 % Play normalized audio
%     pause(length(s.y)/s.Fs + 0.8);      % Wait until it finishes + 0.8s gap
% end

s = load('chirp.mat');
L = 256;
start_idx = 1000;

% 1. Play the full sound
soundsc(s.y, s.Fs);
pause(length(s.y)/s.Fs + 0.5);

% 2. Play the 256-sample BRAM template looped 15 times (~0.5 sec)
frame = s.y(start_idx : start_idx + L - 1);
soundsc(repmat(frame, 15, 1), s.Fs);
pause(1.0);

% 3. Play the noisy test clip
noisy_clip = s.y + 0.15 * randn(size(s.y));
soundsc(noisy_clip, s.Fs);