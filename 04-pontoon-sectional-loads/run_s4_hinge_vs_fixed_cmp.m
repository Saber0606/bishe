%% run_s4_hinge_vs_fixed_cmp.m
% 阶段 4 单工况“外柱分拆系泊：刚接 vs 三轴柔性铰”快速对比脚本 (约 10 分钟)
%
% 目的:
%   1) 若 s4_results/ 中已存在旧版 V1_fixed_split_reg.mat 与 V4_gimbal_k1_dt0005.mat，
%      先做 0.5 秒频谱与 0.10 Hz 最小二乘剥离诊断，查明此前 19.81% 偏差来源；
%   2) 在同一套外柱分拆系泊 + 额定风浪工况 LC2 (Vw=10.59 m/s, H=3.0 m, T=10.0 s, 0 deg) 下，
%      严格对比刚接参考版 (SModel_16body_s4_fixed_ref.slx, dt=0.01 s, ~50 s) 与
%      校准后三轴柔性铰版 (SModel_16body_s4.slx, hingeOmegaRef=6.28 rad/s, dt=0.0005 s, ~9 min)，
%      在稳态窗口 [80, 120] s 全面检验平台运动、发电功率、15 截面弯曲/扭转/侧弯及 Von Mises 应力偏差。
%
% 用法: 在工作目录 E:\S\科研\毕设\model\16\wecsim\ 运行:
%   >> run_s4_hinge_vs_fixed_cmp

%% ==================== 0. 前置检查与环境备份 ====================
assert(isfile('futi_16body.h5'), '缺少 futi_16body.h5');
assert(isfile('SModel_16body_s4.slx') && isfile('SModel_16body_s4_fixed_ref.slx'), ...
    '缺少 SModel_16body_s4*.slx，请先运行 build_SModel_16body_s4');
assert(isfile('w7.m') || isfile('w7-assembly-data-16body.m'), '缺少 w7.m 或 w7-assembly-data-16body.m');
assert(isfile('wecSimInputFile_16body_s4.m'), '缺少 wecSimInputFile_16body_s4.m');
assert(isfile('postprocess_s4_sectional_loads.m'), '缺少 postprocess_s4_sectional_loads.m');
assert(isfolder('mostData'), '缺少 mostData/');

s4cmp_resDir = 's4_cmp_results';
if ~isfolder(s4cmp_resDir)
    mkdir(s4cmp_resDir);
end
s4cmp_skip_existing = true;
s4cmp_log = {};

%% ==================== 1. 若已有旧版 V1/V4，先做 0.5 秒快速频谱诊断 ====================
if isfile(fullfile('s4_results', 'V1_fixed_split_reg.mat')) && ...
   isfile(fullfile('s4_results', 'V4_gimbal_k1_dt0005.mat'))
    try
        s4cmp_diagLines = s4cmp_diagnose_existing_v1_v4( ...
            fullfile('s4_results', 'V1_fixed_split_reg.mat'), ...
            fullfile('s4_results', 'V4_gimbal_k1_dt0005.mat'));
        for s4cmp_i = 1:numel(s4cmp_diagLines)
            s4cmp_log{end+1} = s4cmp_diagLines{s4cmp_i}; %#ok<SAGROW>
            fprintf('%s\n', s4cmp_diagLines{s4cmp_i});
        end
        clear s4cmp_diagLines s4cmp_i;
    catch s4cmp_me
        fprintf('[warn] 旧版 V1/V4 快速诊断跳过: %s\n', s4cmp_me.message);
        clear s4cmp_me;
    end
end

%% ==================== 2. 备份并切换 wecSimInputFile.m ====================
s4cmp_bakFile = '';
if isfile('wecSimInputFile.m')
    s4cmp_bakFile = 'wecSimInputFile_backup_before_s4cmp.m';
    copyfile('wecSimInputFile.m', s4cmp_bakFile);
end
s4cmp_cleanup = onCleanup(@() s4cmp_restore_env(s4cmp_bakFile));
copyfile('wecSimInputFile_16body_s4.m', 'wecSimInputFile.m');

%% ==================== 3. 组装对比工况 (Fixed_LC2 vs Gimbal_LC2) ====================
s4cmp_baseCfg = struct( ...
    'solver',              'ode4', ...
    'endTime',             120, ...
    'rampTime',            20, ...
    'dtOut',               0.01, ...
    'cicDt',               0.1, ...
    'cicEndTime',          60, ...
    'saveWorkspace',       0, ...
    'waveType',            'regular', ...
    'waveHeight',          3.0, ...
    'wavePeriod',          10.0, ...
    'waveDir',             0.0, ...
    'waveSeed',            1, ...
    'dampingVer',          'K1', ...
    'windMode',            'constant', ...
    'windSpeed',           10.59, ...
    'aeroLoadsType',       1, ...
    'aeroLoadsName',       fullfile('mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat'), ...
    'hingeK0',             [3.04e11, 3.54e11, 8.53e11], ...
    'hingeStiffnessScale', 1.0, ...
    'hingeZeta',           0.01, ...
    'hingeOmegaRef',       6.28, ...
    'hingeDampingScale',   1.0);

s4cmp_queue = struct('name', {}, 'cfg', {});
s4cmp_cFix = s4cmp_baseCfg;
s4cmp_cFix.slxFile = 'SModel_16body_s4_fixed_ref.slx';
s4cmp_cFix.dt      = 0.01;
s4cmp_queue(1) = struct('name', 'Fixed_LC2', 'cfg', s4cmp_cFix);

s4cmp_cFlx = s4cmp_baseCfg;
s4cmp_cFlx.slxFile = 'SModel_16body_s4.slx';
s4cmp_cFlx.dt      = 0.0005;
s4cmp_queue(2) = struct('name', 'Gimbal_LC2', 'cfg', s4cmp_cFlx);
clear s4cmp_baseCfg s4cmp_cFix s4cmp_cFlx;

%% ==================== 4. 顶层 base 工作区运行仿真 ====================
s4cmp_res = struct();
for s4cmp_iq = 1:numel(s4cmp_queue)
    s4cmp_item = s4cmp_queue(s4cmp_iq);
    s4cmp_matPath = fullfile(s4cmp_resDir, [s4cmp_item.name '.mat']);
    if s4cmp_skip_existing && isfile(s4cmp_matPath)
        s4cmp_cached = load(s4cmp_matPath);
        if isfield(s4cmp_cached, 'cfg') && s4cmp_cfg_matches(s4cmp_cached.cfg, s4cmp_item.cfg)
            s4cmp_res.(s4cmp_item.name) = s4cmp_cached;
            fprintf('[Skip/Cached %d/2] %s 配置一致，直接载入缓存 (%s)\n', ...
                s4cmp_iq, s4cmp_item.name, s4cmp_matPath);
            clear s4cmp_cached s4cmp_matPath;
            continue;
        end
        clear s4cmp_cached;
    end
    clear s4cmp_matPath;

    cfg = s4cmp_item.cfg;
    save('s4_case_cfg.mat', 'cfg');
    clear simOut flexAngle1_out flexAngle2_out flexAngle3_out flexAngle4_out flexAngle5_out ...
          flexAngle6_out flexAngle7_out flexAngle8_out flexAngle9_out flexAngle10_out ...
          flexAngle11_out flexAngle12_out flexAngle13_out flexAngle14_out flexAngle15_out;

    fprintf('\n[%s %d/2] slx=%s | dt=%.4g s | wave=regular H=%.1f T=%.1f | wind=%.2f m/s | end=%.0fs\n', ...
        s4cmp_item.name, s4cmp_iq, cfg.slxFile, cfg.dt, cfg.waveHeight, cfg.wavePeriod, cfg.windSpeed, cfg.endTime);

    s4cmp_t0 = tic;
    wecSim;
    s4cmp_elapsed = toc(s4cmp_t0);

    s4cmp_saved = s4cmp_save_case(s4cmp_item.name, s4cmp_item.cfg, s4cmp_elapsed, output, s4cmp_resDir);
    s4cmp_res.(s4cmp_item.name) = s4cmp_saved;
    clear s4cmp_t0 s4cmp_elapsed s4cmp_saved;
end

%% ==================== 5. 截面后处理与刚接/柔性铰定量对比 ====================
s4cmp_sumOut = postprocess_s4_sectional_loads(s4cmp_resDir);
[s4cmp_cmpLines, s4cmp_summary] = s4cmp_evaluate_pair(s4cmp_res.Fixed_LC2, s4cmp_res.Gimbal_LC2, s4cmp_sumOut);
for s4cmp_i = 1:numel(s4cmp_cmpLines)
    s4cmp_log{end+1} = s4cmp_cmpLines{s4cmp_i}; %#ok<SAGROW>
    fprintf('%s\n', s4cmp_cmpLines{s4cmp_i});
end

s4cmp_txtFile = fullfile(s4cmp_resDir, 's4_hinge_vs_fixed_cmp_report.txt');
s4cmp_fid = fopen(s4cmp_txtFile, 'w');
if s4cmp_fid ~= -1
    for s4cmp_i = 1:numel(s4cmp_log)
        fprintf(s4cmp_fid, '%s\n', s4cmp_log{s4cmp_i});
    end
    fclose(s4cmp_fid);
end

s4cmp_jsonFile = fullfile(s4cmp_resDir, 's4_hinge_vs_fixed_cmp_summary.json');
s4cmp_fidJ = fopen(s4cmp_jsonFile, 'w');
if s4cmp_fidJ ~= -1
    fprintf(s4cmp_fidJ, '%s\n', jsonencode(s4cmp_summary, 'PrettyPrint', true));
    fclose(s4cmp_fidJ);
end
fprintf('\n[DONE] 对比报告已保存:\n  %s\n  %s\n', s4cmp_txtFile, s4cmp_jsonFile);

%% ==================== 本地辅助函数 ====================
function lines = s4cmp_diagnose_existing_v1_v4(v1Path, v4Path)
    lines = {};
    v1 = load(v1Path);
    v4 = load(v4Path);
    i4 = v4.t >= 30.0 & v4.t <= 40.0;
    tW = v4.t(i4);
    tW = tW(:);
    my1 = interp1(v1.t(:), squeeze(v1.constraintForces(:, 5, 1:15)), tW, 'linear', 'extrap');
    my4 = squeeze(v4.constraintForces(i4, 5, 1:15));

    X = [ones(size(tW)), cos(2*pi*0.1*tW), sin(2*pi*0.1*tW)];
    b1 = X \ my1; b4 = X \ my4;
    mean1 = b1(1,:) / 1e6; mean4 = b4(1,:) / 1e6;
    amp1  = hypot(b1(2,:), b1(3,:)) / 1e6;
    amp4  = hypot(b4(2,:), b4(3,:)) / 1e6;

    nLP = max(1, round(1.0 / max(median(diff(tW)), 1e-4)) + 1);
    my1LP = movmean(my1, nLP, 1);
    my4LP = movmean(my4, nLP, 1);
    [~, idxMax] = max(max(abs(my4LP - my1LP), [], 1));

    lines{end+1} = '=== [前置诊断] 已有旧版 V1(刚接) vs V4(柔性铰 omegaRef=221) @ [30,40]s ===';
    lines{end+1} = sprintf('最大 1s滑均 偏差位于第 %d 号截面 (LP_FixMax=%.2f, LP_FlxMax=%.2f MNm):', ...
        idxMax, max(abs(my1LP(:,idxMax)))/1e6, max(abs(my4LP(:,idxMax)))/1e6);
    lines{end+1} = sprintf('  [均值 Mean]      Fix=%.2f MNm vs Flx=%.2f MNm (相对差 %.2f%%)', ...
        mean1(idxMax), mean4(idxMax), abs(mean4(idxMax)-mean1(idxMax))/max(abs(mean1(idxMax)),1)*100);
    lines{end+1} = sprintf('  [0.10Hz波频幅值] Fix=%.2f MNm vs Flx=%.2f MNm (相对差 %.2f%%)', ...
        amp1(idxMax), amp4(idxMax), abs(amp4(idxMax)-amp1(idxMax))/max(amp1(idxMax),1)*100);

    dSig = (my4(:, idxMax) - my1(:, idxMax)) / 1e6;
    dSig = dSig - mean(dSig);
    Fs = 1.0 / median(diff(tW));
    Nfft = 2^nextpow2(numel(dSig) * 8);
    f = (0:Nfft/2)' * Fs / Nfft;
    P = abs(fft(dSig, Nfft)) * 2 / numel(dSig);
    P = P(1:numel(f));
    bands = [0 0.07; 0.07 0.20; 0.20 0.70; 0.70 1.50; 1.50 10.0];
    bNames = {'低频瞬态(<0.07Hz)', '波频带(0.07-0.2Hz)', '中频带(0.2-0.7Hz)', '一阶弯曲(0.7-1.5Hz)', '高频(>1.5Hz)'};
    for kb = 1:size(bands, 1)
        m = f >= bands(kb, 1) & f < bands(kb, 2);
        [pk, ip] = max(P(m));
        fb = f(m);
        lines{end+1} = sprintf('  差值频谱 %-18s: 峰值=%.2f MNm @ %.3f Hz', bNames{kb}, pk, fb(ip));
    end
end

function res = s4cmp_save_case(caseName, cfg, elapsed, output, resDir)
    t = output.bodies(1).time;
    nt = numel(t);
    conForces = zeros(nt, 6, 16);
    for ic = 1:16
        conForces(:, :, ic) = output.constraints(ic).forceConstraint;
    end
    moorForces = zeros(nt, 6, numel(output.mooring));
    for im = 1:numel(output.mooring)
        moorForces(:, :, im) = output.mooring(im).forceMooring;
    end
    flexAngles = s4cmp_collect_flex_angles(nt);

    res = struct();
    res.caseName         = caseName;
    res.cfg              = cfg;
    res.elapsedSec       = elapsed;
    res.t                = t;
    res.pos1             = output.bodies(1).position;
    res.constraintForces = conForces;
    res.mooringForces    = moorForces;
    res.towerBaseLoad    = output.windTurbine(1).towerBaseLoad;
    res.turbinePower     = output.windTurbine(1).turbinePower;
    res.flexAngles       = flexAngles;

    outFile = fullfile(resDir, [caseName '.mat']);
    save(outFile, '-struct', 'res');
    fprintf('[Saved %s] 耗时=%.1fs | C16max=%.1e\n', outFile, elapsed, max(abs(conForces(:,:,16)), [], 'all'));
end

function angs = s4cmp_collect_flex_angles(nt)
    angs = [];
    hasSimOut = evalin('base', 'exist(''simOut'', ''var'')');
    tmp = zeros(nt, 3, 15);
    foundAny = false;
    for ic = 1:15
        vname = sprintf('flexAngle%d_out', ic);
        val = [];
        if hasSimOut
            try
                val = evalin('base', sprintf('simOut.get(''%s'')', vname));
            catch
                val = [];
            end
        end
        if isempty(val) && evalin('base', sprintf('exist(''%s'', ''var'')', vname))
            val = evalin('base', vname);
        end
        if isempty(val)
            continue;
        end
        foundAny = true;
        if isstruct(val) && isfield(val, 'signals')
            data = val.signals.values;
        elseif isa(val, 'timeseries')
            data = val.Data;
        else
            data = val;
        end
        if size(data, 1) == nt && size(data, 2) >= 3
            tmp(:, :, ic) = data(:, 1:3);
        end
    end
    if foundAny
        angs = tmp;
    end
end

function [lines, summary] = s4cmp_evaluate_pair(rFix, rFlx, sumOut)
    lines = {};
    summary = struct();

    iFlx = rFlx.t >= 80.0 & rFlx.t <= 120.0;
    tW = rFlx.t(iFlx);
    tW = tW(:);
    nLP = max(1, round(1.0 / max(median(diff(tW)), 1e-4)) + 1);

    posFix = interp1(rFix.t(:), rFix.pos1, tW, 'linear', 'extrap');
    posFlx = rFlx.pos1(iFlx, :);
    X = [ones(size(tW)), cos(2*pi*0.1*tW), sin(2*pi*0.1*tW)];
    bpFix = X \ posFix;
    bpFlx = X \ posFlx;
    pAmpFix = hypot(bpFix(2,:), bpFix(3,:));
    pAmpFlx = hypot(bpFlx(2,:), bpFlx(3,:));

    maxAngDeg = 0;
    if isfield(rFlx, 'flexAngles') && ~isempty(rFlx.flexAngles)
        maxAngDeg = max(abs(rFlx.flexAngles(iFlx, :, :)), [], 'all') * 180 / pi;
    end

    lines{end+1} = '';
    lines{end+1} = sprintf('================ [80, 120]s 刚接 (Fixed_LC2) vs 柔性铰 (Gimbal_LC2, wRef=6.28) ================');
    lines{end+1} = sprintf('运行耗时: Fixed=%.1fs | Gimbal=%.1fs | C16残差: Fix=%.1e, Flx=%.1e | 最大弹性转角=%.4f deg', ...
        rFix.elapsedSec, rFlx.elapsedSec, ...
        max(abs(rFix.constraintForces(:,:,16)),[],'all'), max(abs(rFlx.constraintForces(:,:,16)),[],'all'), maxAngDeg);

    dofNames = {'Surge(m)', 'Sway(m)', 'Heave(m)', 'Roll(rad)', 'Pitch(rad)', 'Yaw(rad)'};
    dofMaxRelPct = 0;
    for j = [1 3 5 4 6]
        rel = max(abs(posFlx(:,j) - posFix(:,j))) / max(max(abs(posFix(:,j))), 1e-6) * 100;
        ampRel = abs(pAmpFlx(j) - pAmpFix(j)) / max(pAmpFix(j), 1e-6) * 100;
        if ismember(j, [1 3 5])
            dofMaxRelPct = max(dofMaxRelPct, ampRel);
        end
        lines{end+1} = sprintf('  平台 %-9s: Mean Fix=%+.4g Flx=%+.4g | 0.1Hz幅值 Fix=%.4g Flx=%.4g (幅值差 %.2f%%, 瞬时差 %.2f%%)', ...
            dofNames{j}, bpFix(1,j), bpFlx(1,j), pAmpFix(j), pAmpFlx(j), ampRel, rel);
    end

    pwrFix = interp1(rFix.t(:), rFix.turbinePower(:), tW, 'linear', 'extrap');
    pwrFlx = rFlx.turbinePower(iFlx);
    pwrRel = abs(mean(pwrFlx) - mean(pwrFix)) / max(abs(mean(pwrFix)), 1) * 100;
    tblFix = interp1(rFix.t(:), rFix.towerBaseLoad, tW, 'linear', 'extrap');
    tblFlx = rFlx.towerBaseLoad(iFlx, :);
    tblRel = max(abs(tblFlx - tblFix), [], 'all') / max(abs(tblFix), [], 'all') * 100;
    lines{end+1} = sprintf('  风机功率均值差: %.3f%% (Fix=%.3f MW, Flx=%.3f MW) | 塔基载荷瞬时最大差: %.3f%%', ...
        pwrRel, mean(pwrFix)/1e6, mean(pwrFlx)/1e6, tblRel);

    lines{end+1} = '';
    lines{end+1} = sprintf('%-4s %-4s | %7s %7s %6s | %7s %7s %6s | %7s %7s %6s | %6s %6s | %7s %7s %6s', ...
        'Arm', 'Sec', 'My01_Fx', 'My01_Fl', '01Hz%', 'MyLP_Fx', 'MyLP_Fl', 'LP%', 'MyPk_Fx', 'MyPk_Fl', 'Pk%', 'T%', 'Mz%', 'VM_Fx', 'VM_Fl', 'VM%');

    sFix = sumOut.cases.Fixed_LC2.sections;
    sFlx = sumOut.cases.Gimbal_LC2.sections;
    maxMy01 = 0; maxMyLP = 0; maxMyPk = 0; maxTDiff = 0; maxMzDiff = 0; maxVmDiff = 0;

    for ic = 1:15
        myFix = interp1(rFix.t(:), rFix.constraintForces(:, 5, ic), tW, 'linear', 'extrap');
        myFlx = rFlx.constraintForces(iFlx, 5, ic);

        bFx = X \ myFix; bFl = X \ myFlx;
        a01Fx = hypot(bFx(2), bFx(3)) / 1e6;
        a01Fl = hypot(bFl(2), bFl(3)) / 1e6;
        d01 = abs(a01Fl - a01Fx) / max(a01Fx, 1e-3) * 100;

        lpFx = movmean(myFix, nLP); lpFl = movmean(myFlx, nLP);
        lpFxMax = max(abs(lpFx)) / 1e6; lpFlMax = max(abs(lpFl)) / 1e6;
        dLP = max(abs(lpFl - lpFx)) / max(max(abs(lpFx)), 1e4) * 100;

        pkFx = sFix(ic).absMax(5) / 1e6; pkFl = sFlx(ic).absMax(5) / 1e6;
        dPk = abs(pkFl - pkFx) / max(pkFx, 1e-3) * 100;

        tFx = sFix(ic).absMax(4) / 1e6; tFl = sFlx(ic).absMax(4) / 1e6;
        dT = abs(tFl - tFx) / max(tFx, 1e-3) * 100;

        zFx = sFix(ic).absMax(6) / 1e6; zFl = sFlx(ic).absMax(6) / 1e6;
        dMz = abs(zFl - zFx) / max(zFx, 1e-3) * 100;

        vmFx = sFix(ic).vmMax_376_MPa; vmFl = sFlx(ic).vmMax_376_MPa;
        dVM = abs(vmFl - vmFx) / max(vmFx, 1e-3) * 100;

        maxMy01   = max(maxMy01, d01);
        maxMyLP   = max(maxMyLP, dLP);
        maxMyPk   = max(maxMyPk, dPk);
        maxTDiff  = max(maxTDiff, dT);
        maxMzDiff = max(maxMzDiff, dMz);
        maxVmDiff = max(maxVmDiff, dVM);

        lines{end+1} = sprintf('%-4s %-4s | %7.2f %7.2f %5.2f%% | %7.2f %7.2f %5.2f%% | %7.2f %7.2f %5.2f%% | %5.2f%% %5.2f%% | %7.2f %7.2f %5.2f%%', ...
            sFlx(ic).armDeg, sFlx(ic).iface, a01Fx, a01Fl, d01, lpFxMax, lpFlMax, dLP, ...
            pkFx, pkFl, dPk, dT, dMz, vmFx, vmFl, dVM); %#ok<AGROW>
    end

    lines{end+1} = '----------------------------------------------------------------------------------------------------------------------';
    lines{end+1} = sprintf('15截面最大偏差汇总: 0.1Hz纯波频My=%.2f%% | 1s滑均My=%.2f%% | 未滤波My峰值=%.2f%% | 扭矩T=%.2f%% | 水平弯矩Mz=%.2f%% | VM37.6=%.2f%%', ...
        maxMy01, maxMyLP, maxMyPk, maxTDiff, maxMzDiff, maxVmDiff);

    summary = struct( ...
        'windowSec', [80, 120], ...
        'maxHingeAngleDeg', maxAngDeg, ...
        'platformWaveAmpMaxDiffPct', dofMaxRelPct, ...
        'turbinePowerMeanDiffPct', pwrRel, ...
        'towerBaseLoadMaxDiffPct', tblRel, ...
        'secMy01HzMaxDiffPct', maxMy01, ...
        'secMy1sLpMaxDiffPct', maxMyLP, ...
        'secMyRawPeakMaxDiffPct', maxMyPk, ...
        'secTorsionPeakMaxDiffPct', maxTDiff, ...
        'secMzPeakMaxDiffPct', maxMzDiff, ...
        'secVm376MaxDiffPct', maxVmDiff);
end

function ok = s4cmp_cfg_matches(a, b)
    if ~isfield(a, 'solver'), a.solver = 'ode4'; end
    if ~isfield(b, 'solver'), b.solver = 'ode4'; end
    if ~isfield(a, 'hingeOmegaRef'), a.hingeOmegaRef = 221.0; end
    if ~isfield(b, 'hingeOmegaRef'), b.hingeOmegaRef = 221.0; end
    keys = {'slxFile','solver','endTime','rampTime','dt','waveType','waveHeight','wavePeriod','waveDir','dampingVer','windMode','windSpeed','hingeStiffnessScale','hingeDampingScale','hingeOmegaRef'};
    ok = true;
    for i = 1:numel(keys)
        k = keys{i};
        if ~isfield(a, k) || ~isfield(b, k) || ~isequal(a.(k), b.(k))
            ok = false;
            return;
        end
    end
end

function s4cmp_restore_env(bakFile)
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    end
    if isfile('s4_case_cfg.mat')
        delete('s4_case_cfg.mat');
    end
end
