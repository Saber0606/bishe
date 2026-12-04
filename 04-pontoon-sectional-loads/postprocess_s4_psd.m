function psdOut = postprocess_s4_psd(resDir)
%% postprocess_s4_psd.m
% 阶段 4 频域功率谱密度 (PSD) 与频带能量占比分解脚本 (路线 V2.7 §6.4，对标罗扬好、李良 2026 Fig. 12/15/18)
%
% 特点:
%   - 纯基础 MATLAB (基于 FFT + Hann 窗 Welch 平均)，零工具箱依赖 (无需 Signal Processing Toolbox)
%   - 直接读取 s4_results/ 中已有 .mat，运行仅需数秒，无需重跑仿真
%   - 自动分析:
%       1) B0_LC5_rated_JS  (不规则波 300s 稳态窗): 300° I-0 弯矩 My、平台纵摇 Pitch、垂荡 Heave、塔基弯矩 TB_My
%       2) B0_LC2_rated_reg vs B0_S_hingeZeta0 (阻尼消融对比): 实证 1% 阻尼消除 1.00 Hz 振铃而不改变波浪主频能量
%       3) 若 s4_cmp_results/Fixed_LC2.mat 存在，同步纳入三档频谱对比
%
% 用法:
%   >> postprocess_s4_psd('s4_results')
%
% 输出 (写入 resDir):
%   - s4_psd_summary.txt
%   - s4_psd_summary.json
%   - fig_s4_psd_lc5.png
%   - fig_s4_psd_zeta_ablation.png

if nargin < 1 || isempty(resDir)
    resDir = 's4_results';
end
assert(isfolder(resDir), '结果目录不存在: %s', resDir);

% 频带定义 (Hz): 对齐平台固有频率 (Pitch 0.036 / Heave 0.049 Hz)、波浪主频 (~0.10 Hz)、一阶弯曲模态 (~1.00 Hz)
bands = {
    'Platform_NatFreq_0.01_0.065Hz', [0.010, 0.065];
    'Wave_Band_0.065_0.30Hz',        [0.065, 0.300];
    'Mid_Band_0.30_0.70Hz',          [0.300, 0.700];
    'Flex_Mode1_0.70_1.50Hz',        [0.700, 1.500];
    'High_Freq_gt1.50Hz',            [1.500, inf]
};

targetCases = {'B0_LC5_rated_JS', 'B0_LC2_rated_reg', 'B0_S_hingeZeta0'};
psdOut = struct();
psdOut.bands = bands;
psdOut.cases = struct();

txtLines = {};
txtLines{end+1} = sprintf('=== Stage 4 PSD Frequency-Band Energy Decomposition (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
txtLines{end+1} = 'Bands (Hz): NatFreq=[0.01,0.065] | Wave=[0.065,0.30] | Mid=[0.30,0.70] | Flex1Hz=[0.70,1.50] | High=[>1.50]';

specStore = struct();

for ic = 1:numel(targetCases)
    cname = targetCases{ic};
    matPath = fullfile(resDir, [cname '.mat']);
    if ~isfile(matPath)
        fprintf('[Skip] 未找到 %s\n', matPath);
        continue;
    end
    d = load(matPath);
    t = d.t(:);
    iWin = s4psd_steady_mask(t, d.cfg);
    tW = t(iWin);
    dt = median(diff(tW));
    fs = 1.0 / dt;

    % 提取 4 个核心通道 (去均值后计算波动能量谱)
    sigList = {};
    % 1) 控制截面 300° I-0 (Constraint 11) 垂向弯矩 My [MN·m]
    sigList(end+1, :) = {'My_300_I0_MNm', d.constraintForces(iWin, 5, 11) / 1e6}; %#ok<AGROW>
    % 2) 平台纵摇 Pitch [deg]
    if isfield(d, 'pos1') && size(d.pos1, 2) >= 5
        sigList(end+1, :) = {'Pitch_deg', d.pos1(iWin, 5) * 180 / pi}; %#ok<AGROW>
        sigList(end+1, :) = {'Heave_m',   d.pos1(iWin, 3)}; %#ok<AGROW>
    end
    % 3) 塔基前后弯矩 TB_My [MN·m]
    if isfield(d, 'towerBaseLoad') && size(d.towerBaseLoad, 2) >= 5
        sigList(end+1, :) = {'TowerBase_My_MNm', d.towerBaseLoad(iWin, 5) / 1e6}; %#ok<AGROW>
    end

    % 窗长选择: 300s 不规则波用 100s 子窗 Welch (df=0.01 Hz, 5 段 50% 重叠); 40s 规则波用全窗 (df=0.025 Hz)
    dur = tW(end) - tW(1);
    if dur >= 180
        winSec = 100.0;
    else
        winSec = dur;
    end

    txtLines{end+1} = '';
    txtLines{end+1} = sprintf('--- Case: %s (win=[%.1f, %.1f]s, dur=%.1fs, dt=%.1e, welchWin=%.1fs) ---', ...
        cname, tW(1), tW(end), dur, dt, winSec);
    txtLines{end+1} = sprintf('  %-18s | %9s | %7s %7s %7s %7s %7s | %10s', ...
        'Channel', 'Var_Total', 'NatFreq', 'Wave%', 'Mid%', 'Flex1Hz', 'High%', 'PeakFreq');

    caseRes = struct('winStart', tW(1), 'winEnd', tW(end), 'dt', dt, 'channels', struct());
    for is = 1:size(sigList, 1)
        chName = sigList{is, 1};
        x = sigList{is, 2}(:);
        [f, Pxx] = s4psd_welch_hann(x, fs, winSec);

        % 限制积分至 Nyquist (含所有波动方差)
        df = f(2) - f(1);
        totalE = sum(Pxx(2:end)) * df; % 排除 f=0 直流分量
        bandPct = zeros(size(bands, 1), 1);
        for ib = 1:size(bands, 1)
            rng = bands{ib, 2};
            m = (f >= rng(1)) & (f < rng(2));
            if totalE > 0
                bandPct(ib) = 100.0 * sum(Pxx(m)) * df / totalE;
            end
        end
        [~, iPk] = max(Pxx(2:end));
        fPk = f(iPk + 1);

        txtLines{end+1} = sprintf('  %-18s | %9.4g | %6.2f%% %6.2f%% %6.2f%% %6.2f%% %6.2f%% | %7.4f Hz', ...
            chName, totalE, bandPct(1), bandPct(2), bandPct(3), bandPct(4), bandPct(5), fPk);

        chStruct = struct('varTotal', totalE, 'peakFreqHz', fPk, ...
            'pct_NatFreq', bandPct(1), 'pct_Wave', bandPct(2), ...
            'pct_Mid', bandPct(3), 'pct_Flex1Hz', bandPct(4), 'pct_High', bandPct(5));
        caseRes.channels.(chName) = chStruct;

        % 仅保留 <= 2.0 Hz 用于绘图
        mPlot = f <= 2.0;
        specStore.(cname).(chName) = struct('f', f(mPlot), 'Pxx', Pxx(mPlot), 'pct', bandPct);
    end
    psdOut.cases.(cname) = caseRes;
end

% 写入 TXT 与 JSON
txtPath  = fullfile(resDir, 's4_psd_summary.txt');
jsonPath = fullfile(resDir, 's4_psd_summary.json');
fid = fopen(txtPath, 'w');
if fid ~= -1
    for i = 1:numel(txtLines)
        fprintf(fid, '%s\n', txtLines{i});
    end
    fclose(fid);
end
fidJ = fopen(jsonPath, 'w');
if fidJ ~= -1
    fprintf(fidJ, '%s\n', jsonencode(psdOut, 'PrettyPrint', true));
    fclose(fidJ);
end

% 绘图 1: B0_LC5_rated_JS (不规则波) 关键通道 PSD (0–1.5 Hz)
if isfield(specStore, 'B0_LC5_rated_JS')
    fig1 = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1000 420]);
    sp1 = specStore.B0_LC5_rated_JS;
    subplot(1, 2, 1);
    plot(sp1.My_300_I0_MNm.f, sp1.My_300_I0_MNm.Pxx, 'b-', 'LineWidth', 1.4); grid on;
    xlim([0 1.5]); xlabel('Frequency (Hz)'); ylabel('PSD [(MN\cdotm)^2/Hz]');
    title(sprintf('LC5 300^\\circ I-0 M_y PSD (Wave %.1f%% | Nat %.1f%% | 1Hz %.1f%%)', ...
        sp1.My_300_I0_MNm.pct(2), sp1.My_300_I0_MNm.pct(1), sp1.My_300_I0_MNm.pct(4)));
    if isfield(sp1, 'TowerBase_My_MNm')
        subplot(1, 2, 2);
        plot(sp1.TowerBase_My_MNm.f, sp1.TowerBase_My_MNm.Pxx, 'r-', 'LineWidth', 1.4); grid on;
        xlim([0 1.5]); xlabel('Frequency (Hz)'); ylabel('PSD [(MN\cdotm)^2/Hz]');
        title(sprintf('LC5 Tower-Base M_y PSD (Wave %.1f%% | Nat %.1f%% | 1Hz %.1f%%)', ...
            sp1.TowerBase_My_MNm.pct(2), sp1.TowerBase_My_MNm.pct(1), sp1.TowerBase_My_MNm.pct(4)));
    end
    saveas(fig1, fullfile(resDir, 'fig_s4_psd_lc5.png'));
    close(fig1);
end

% 绘图 2: B0_LC2_rated_reg (1% 阻尼) vs B0_S_hingeZeta0 (0% 阻尼) 频谱消融对比
if isfield(specStore, 'B0_LC2_rated_reg') && isfield(specStore, 'B0_S_hingeZeta0')
    fig2 = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 720 420]);
    s1 = specStore.B0_LC2_rated_reg.My_300_I0_MNm;
    s0 = specStore.B0_S_hingeZeta0.My_300_I0_MNm;
    semilogy(s0.f, max(s0.Pxx, 1e-6), 'r--', 'LineWidth', 1.4); hold on;
    semilogy(s1.f, max(s1.Pxx, 1e-6), 'b-',  'LineWidth', 1.5); grid on;
    xlim([0 1.6]); xlabel('Frequency (Hz)'); ylabel('PSD [(MN\cdotm)^2/Hz] (log scale)');
    legend(sprintf('\\zeta = 0%% (Wave %.1f%%, 1Hz %.1f%%)', s0.pct(2), s0.pct(4)), ...
           sprintf('\\zeta = 1%% (Wave %.1f%%, 1Hz %.1f%%)', s1.pct(2), s1.pct(4)), ...
           'Location', 'northeast');
    title('300^\circ I-0 M_y PSD Ablation: \zeta = 0% vs \zeta = 1% (LC2)');
    saveas(fig2, fullfile(resDir, 'fig_s4_psd_zeta_ablation.png'));
    close(fig2);
end

fprintf('[PSD DONE] 已输出:\n  %s\n  %s\n', txtPath, jsonPath);
for i = 1:numel(txtLines)
    fprintf('%s\n', txtLines{i});
end
end

%% ---------- 辅助函数 ----------
function [f, Pxx] = s4psd_welch_hann(x, fs, winSec)
    x = x(:) - mean(x);
    N = numel(x);
    nWin = min(N, max(64, round(winSec * fs)));
    nHop = max(1, floor(nWin / 2));
    if N < nWin
        nWin = N;
        nHop = N;
    end
    % Hann 窗 (纯基础公式，不依赖 Signal Processing Toolbox)
    idx = (0:nWin-1)';
    w = 0.5 * (1 - cos(2 * pi * idx / max(nWin - 1, 1)));
    U = sum(w.^2);

    starts = 1:nHop:(N - nWin + 1);
    nSeg = numel(starts);
    nFft = nWin;
    nHalf = floor(nFft / 2) + 1;
    acc = zeros(nHalf, 1);

    for k = 1:nSeg
        seg = x(starts(k):(starts(k) + nWin - 1));
        seg = seg - mean(seg);
        X = fft(seg .* w, nFft);
        P2 = (abs(X).^2) / (fs * U);
        P1 = P2(1:nHalf);
        if nHalf > 2
            P1(2:end-1) = 2.0 * P1(2:end-1);
        end
        acc = acc + P1;
    end
    Pxx = acc / nSeg;
    f = (0:nHalf-1)' * (fs / nFft);
end

function iWin = s4psd_steady_mask(t, cfg)
    tEnd = t(end);
    switch lower(cfg.waveType)
        case {'nowave', 'nowavecic'}
            t0 = max(0.5 * tEnd, tEnd - 20.0);
        case 'regular'
            T = max(cfg.wavePeriod, 1.0);
            tSkip = max(cfg.rampTime + 2.0 * T, 0.65 * tEnd);
            if tEnd - tSkip < T
                tSkip = max(cfg.rampTime, tEnd - 2.0 * T);
            end
            nCyc = max(1, floor((tEnd - tSkip) / T));
            t0 = tEnd - nCyc * T;
        case 'irregular'
            t0 = min(max(cfg.rampTime, 100.0), 0.4 * tEnd);
        otherwise
            t0 = 0.5 * tEnd;
    end
    iWin = t >= t0;
end
