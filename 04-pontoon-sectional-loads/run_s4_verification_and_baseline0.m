%% run_s4_verification_and_baseline0.m
% 阶段 4 批处理主控脚本 (Windows MATLAB R2025a / WEC-Sim v7.1.0)
%
% 分两阶段开关执行:
%   Phase A (s4_run_verification = true, 建议首轮单跑):
%     1) V0: 分拆外柱系泊静平衡校验 (Fixed_ref, Body6/11/16, 0 m/s 静水)
%     2) V1: 分拆外柱系泊 + Fixed 刚接规则波参考 (H=2m, T=10s, Vw=10.59m/s, dt=0.001s)
%     3) V2: 15x Gimbal k×1000 刚接回归校验 (同工况, dt=5e-5s, 与 V1 逐截面对比)
%     4) V3: 15x Gimbal 1×k (1.0% 阻尼) dt=0.001 s 基准 + M=k*theta 自检
%     5) V4: 15x Gimbal 1×k (1.0% 阻尼) dt=0.0005 s 步长收敛检验 (与 V3 对比)
%
%   Phase B (s4_run_baseline0 = false, Phase A 通过后改为 true 再开跑):
%     - Baseline 0 全系统风浪工况矩阵 (LC0 静水 / LC1 8m/s / LC2 10.59m/s /
%       LC3 18m/s / LC4 错位 0°风×60°浪 / LC5 额定 JONSWAP 不规则波)
%     - LC2 工况下阻尼敏感性对照 (Z 置零 / S3 无径向标定 / K1_noEndcap 扣端盖 / 0% 铰阻尼)
%     - 自动调用 postprocess_s4_sectional_loads 生成 15 截面内力与 Von Mises 应力报告
%
% 用法: 在工作目录 E:\S\科研\毕设\model\16\wecsim\ 运行:
%   >> run_s4_verification_and_baseline0
% 输出统一存于 s4_results/ (避开会被 wecSim 清空的 output/)

%% ==================== 0. 执行开关 ====================
s4_run_verification = true;   % Phase A: 系泊分拆 + k×1000 回归 + dt 收敛
s4_run_baseline0    = false;  % Phase B: Baseline 0 工况矩阵与阻尼敏感性 (通过 Phase A 后改 true)
s4_run_postprocess  = true;   % 运行结束后自动统计 15 截面内力与应力

% 校准参数 (按需微调时长以平衡算力)
v_reg_endTime   = 40;         % V1/V2 刚接回归对比窗口 [s] (V2 k×1000 @ dt=5e-5s 为 80 万步)
v_k1000_endTime = 25;         % V2 k×1000 专设短窗 [s] (ramp=5s, 稳态比对 15..25s, 减少耗时)
v_k1000_dt      = 5e-5;       % V2 ode4 稳定步长 [s] (ω_max*dt < 1)
v_dtconv_end    = 60;         % V3/V4 dt 收敛对比时长 [s]

%% ==================== 1. 前置检查与环境备份 ====================
assert(isfile('futi_16body.h5'), '缺少 futi_16body.h5');
assert(isfile('SModel_16body_s4.slx') && isfile('SModel_16body_s4_fixed_ref.slx'), ...
    '缺少 SModel_16body_s4*.slx，请先运行 build_SModel_16body_s4');
assert(isfile('w7.m') || isfile('w7-assembly-data-16body.m'), '缺少 w7.m 或 w7-assembly-data-16body.m');
assert(isfile('wecSimInputFile_16body_s4.m'), '缺少 wecSimInputFile_16body_s4.m');
assert(isfolder('mostData'), '缺少 mostData/');

s4_res_dir = 's4_results';
if ~isfolder(s4_res_dir)
    mkdir(s4_res_dir);
end

% 静风停桨气动文件 (对齐 W7 停机静风口径)
s4_parked_aero = fullfile(s4_res_dir, 'Aeroloads_IEA15MW_parked.mat');
if ~isfile(s4_parked_aero)
    tmp_aero = load(fullfile('mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat'));
    aeroloads = tmp_aero.aeroloads;
    if isfield(aeroloads, 'ROSCO') && isfield(aeroloads.ROSCO, 'F_aero')
        aeroloads.ROSCO.F_aero(:) = 0;
    end
    if isfield(aeroloads, 'Baseline') && isfield(aeroloads.Baseline, 'F_aero')
        aeroloads.Baseline.F_aero(:) = 0;
    end
    save(s4_parked_aero, 'aeroloads');
    clear tmp_aero aeroloads;
end

s4_orig_input_bak = '';
if isfile('wecSimInputFile.m')
    s4_orig_input_bak = 'wecSimInputFile_backup_before_s4.m';
    copyfile('wecSimInputFile.m', s4_orig_input_bak);
end
s4_cleanup = onCleanup(@() s4_restore_env(s4_orig_input_bak));
copyfile('wecSimInputFile_16body_s4.m', 'wecSimInputFile.m');

logLines = {};
logLines{end+1} = sprintf('=== Stage 4 Verification & Baseline 0 Suite (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
logLines{end+1} = sprintf('MATLAB: %s | Damping = K1 | HingeZeta = 1.0%%', version);

verifSummary = struct();

%% ==================== 2. Phase A: 验证与标定 ====================
if s4_run_verification
    fprintf('\n========== [Phase A] Stage 4 模型校准与回归校验 ==========\n');

    % --- V0: 外柱分拆系泊静水平衡 (Fixed_ref, noWave, still) ---
    cfgV0 = s4_default_cfg();
    cfgV0.slxFile       = 'SModel_16body_s4_fixed_ref.slx';
    cfgV0.waveType      = 'noWave';
    cfgV0.windMode      = 'still';
    cfgV0.windSpeed     = 0;
    cfgV0.aeroLoadsType = 0;
    cfgV0.aeroLoadsName = s4_parked_aero;
    cfgV0.dt            = 0.01;
    cfgV0.dtOut         = 0.1;
    cfgV0.rampTime      = 0;
    cfgV0.endTime       = 30;
    resV0 = s4_run_one_case('V0_fixed_split_still', cfgV0, s4_res_dir);
    mSum0 = squeeze(sum(resV0.mooringForces, 3));
    c16Max0 = max(abs(resV0.constraintForces(:, :, 16)), [], 'all');
    line180 = resV0.mooringForces(end, 1:3, 1);
    line60  = resV0.mooringForces(end, 1:3, 2);
    line300 = resV0.mooringForces(end, 1:3, 3);
    FzSymErr = max(abs([line60(3) - line180(3), line300(3) - line180(3)])) / max(1, abs(line180(3))) * 100;
    logLines{end+1} = sprintf('[V0 Split Mooring Still] HeaveEnd=%.4f m | SumMoorFzEnd=%.3f MN | LineFzSymErr=%.4f%% | C16max=%.1e (%.1fs)', ...
        resV0.pos1(end, 3) - (-3.731), mSum0(end, 3)/1e6, FzSymErr, c16Max0, resV0.elapsedSec);
    fprintf('%s\n', logLines{end});

    % --- V1: 分拆系泊 + Fixed 刚接规则波参考 (dt=0.001 s) ---
    cfgV1 = s4_default_cfg();
    cfgV1.slxFile    = 'SModel_16body_s4_fixed_ref.slx';
    cfgV1.waveType   = 'regular';
    cfgV1.waveHeight = 2.0;
    cfgV1.wavePeriod = 10.0;
    cfgV1.waveDir    = 0.0;
    cfgV1.windMode   = 'constant';
    cfgV1.windSpeed  = 10.59;
    cfgV1.dt         = 0.001;
    cfgV1.dtOut      = 0.01;
    cfgV1.rampTime   = 5.0;
    cfgV1.endTime    = v_reg_endTime;
    resV1 = s4_run_one_case('V1_fixed_split_reg', cfgV1, s4_res_dir);

    % 根据 V1 实测步速估算 V2 耗时并提示
    secPerStep = resV1.elapsedSec / (cfgV1.endTime / cfgV1.dt);
    estV2Min = secPerStep * (v_k1000_endTime / v_k1000_dt) / 60;
    fprintf('[info] V1 实测单步耗时 %.3f ms, 预计 V2 (k×1000, %.0fs @ dt=%.1es) 约需 %.1f 分钟...\n', ...
        secPerStep*1e3, v_k1000_endTime, v_k1000_dt, estV2Min);

    % --- V2: Gimbal k×1000 刚接回归校验 ---
    cfgV2 = cfgV1;
    cfgV2.slxFile             = 'SModel_16body_s4.slx';
    cfgV2.hingeStiffnessScale = 1000.0;
    cfgV2.hingeDampingScale   = 1.0; % 输入脚本会自动按 sqrt(1000) 缩放保持 1.0% 阻尼比
    cfgV2.dt                  = v_k1000_dt;
    cfgV2.dtOut               = 0.01;
    cfgV2.endTime             = v_k1000_endTime;
    resV2 = s4_run_one_case('V2_gimbal_k1000_reg', cfgV2, s4_res_dir);

    % 比对 V1 vs V2 重叠稳态区 [15, v_k1000_endTime] s
    regCmp = s4_compare_cases(resV1, resV2, [15.0, v_k1000_endTime]);
    verifSummary.k1000Regression = regCmp;
    logLines{end+1} = sprintf('[V2 k×1000 vs V1 Fixed] PosMaxRel=%.3f%% | ForceMaxRel=%.3f%% | MomentMaxRel=%.3f%% (%.1fs)', ...
        regCmp.posMaxRelPct, regCmp.forceMaxRelPct, regCmp.momentMaxRelPct, resV2.elapsedSec);
    fprintf('%s\n', logLines{end});

    % --- V3: Gimbal 1×k (1.0% 阻尼), dt = 0.001 s ---
    cfgV3 = cfgV1;
    cfgV3.slxFile             = 'SModel_16body_s4.slx';
    cfgV3.hingeStiffnessScale = 1.0;
    cfgV3.hingeDampingScale   = 1.0;
    cfgV3.dt                  = 0.001;
    cfgV3.dtOut               = 0.01;
    cfgV3.rampTime            = 10.0;
    cfgV3.endTime             = v_dtconv_end;
    resV3 = s4_run_one_case('V3_gimbal_k1_dt001', cfgV3, s4_res_dir);

    % M = k*theta + c*theta_dot 弹性自检
    if ~isempty(resV3.flexAngles)
        angMaxDeg = max(abs(resV3.flexAngles), [], 'all') * 180 / pi;
        % 检验稳态区弯矩与 k*theta 关系 (R^2 / 相对残差)
        iSteady = resV3.t >= 20.0;
        kVec = reshape(cfgV3.hingeK0, [1, 3, 1]);
        M_el = -resV3.flexAngles(iSteady, :, :) .* kVec;
        M_tot = resV3.constraintForces(iSteady, 4:6, 1:15);
        % 注意方向约定对比 (取相关系数与幅值比)
        mAbsMax = max(abs(M_tot), [], 'all');
        diffSame = max(abs(M_tot - M_el), [], 'all') / max(1, mAbsMax);
        diffFlip = max(abs(M_tot + M_el), [], 'all') / max(1, mAbsMax);
        verifSummary.elasticSelfCheck = struct('maxAngleDeg', angMaxDeg, ...
            'relDiffSameSign', diffSame, 'relDiffFlipSign', diffFlip);
        logLines{end+1} = sprintf('[V3 M=k*theta Check] MaxHingeAngle=%.4f deg | RelDiff(same/flip)=%.3f%% / %.3f%%', ...
            angMaxDeg, diffSame*100, diffFlip*100);
        fprintf('%s\n', logLines{end});
    end

    % --- V4: Gimbal 1×k (1.0% 阻尼), dt = 0.0005 s 步长收敛检验 ---
    cfgV4 = cfgV3;
    cfgV4.dt = 0.0005;
    resV4 = s4_run_one_case('V4_gimbal_k1_dt0005', cfgV4, s4_res_dir);
    dtCmp = s4_compare_cases(resV3, resV4, [20.0, v_dtconv_end]);
    verifSummary.dtConvergence = dtCmp;
    logLines{end+1} = sprintf('[V4 dt=0.0005 vs V3 dt=0.001] PosMaxRel=%.4f%% | ForceMaxRel=%.4f%% | MomentMaxRel=%.4f%% (%.1fs)', ...
        dtCmp.posMaxRelPct, dtCmp.forceMaxRelPct, dtCmp.momentMaxRelPct, resV4.elapsedSec);
    fprintf('%s\n', logLines{end});
end

%% ==================== 3. Phase B: Baseline 0 风浪工况矩阵 + 敏感性 ====================
if s4_run_baseline0
    fprintf('\n========== [Phase B] Stage 4 Baseline 0 风浪工况矩阵 ==========\n');
    cases = s4_build_baseline0_matrix(s4_parked_aero);
    for ic = 1:numel(cases)
        c = cases(ic);
        res = s4_run_one_case(c.name, c.cfg, s4_res_dir);
        logLines{end+1} = sprintf('[%s] EndTime=%.0fs | dt=%.4f | C16max=%.1e | Elapsed=%.1fs', ...
            c.name, c.cfg.endTime, c.cfg.dt, max(abs(res.constraintForces(:,:,16)), [], 'all'), res.elapsedSec);
        fprintf('%s\n', logLines{end});
    end
end

%% ==================== 4. 保存日志与自动后处理 ====================
fidLog = fopen(fullfile(s4_res_dir, 's4_run_log.txt'), 'w');
if fidLog ~= -1
    for i = 1:numel(logLines)
        fprintf(fidLog, '%s\n', logLines{i});
    end
    fclose(fidLog);
end
fidJ = fopen(fullfile(s4_res_dir, 's4_verification_summary.json'), 'w');
if fidJ ~= -1
    fprintf(fidJ, '%s\n', jsonencode(verifSummary, 'PrettyPrint', true));
    fclose(fidJ);
end

if s4_run_postprocess
    postprocess_s4_sectional_loads(s4_res_dir);
end

fprintf('\n[DONE] 阶段 4 批处理任务执行完毕，结果已写入 %s/\n', s4_res_dir);

%% ==================== 本地辅助函数 ====================
function cfg = s4_default_cfg()
    cfg = struct();
    cfg.slxFile             = 'SModel_16body_s4.slx';
    cfg.endTime             = 160;
    cfg.rampTime            = 20;
    cfg.dt                  = 0.001;
    cfg.dtOut               = 0.01;
    cfg.cicDt               = 0.1;
    cfg.cicEndTime          = 60;
    cfg.saveWorkspace       = 0;
    cfg.waveType            = 'regular';
    cfg.waveHeight          = 2.0;
    cfg.wavePeriod          = 10.0;
    cfg.waveDir             = 0.0;
    cfg.waveSeed            = 1;
    cfg.dampingVer          = 'K1';
    cfg.windMode            = 'constant';
    cfg.windSpeed           = 10.59;
    cfg.aeroLoadsType       = 1;
    cfg.aeroLoadsName       = fullfile('mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat');
    cfg.hingeK0             = [3.04e11, 3.54e11, 8.53e11];
    cfg.hingeStiffnessScale = 1.0;
    cfg.hingeZeta           = 0.01;
    cfg.hingeOmegaRef       = 221.0;
    cfg.hingeDampingScale   = 1.0;
end

function cases = s4_build_baseline0_matrix(parkedAeroMat)
    cases = struct('name', {}, 'cfg', {});

    % LC0: 静水静风停机 (60s, 提取静水+系泊+重力预载基准)
    c = s4_default_cfg();
    c.waveType = 'noWave'; c.windMode = 'still'; c.windSpeed = 0;
    c.aeroLoadsType = 0; c.aeroLoadsName = parkedAeroMat;
    c.rampTime = 0; c.endTime = 60;
    cases(end+1) = struct('name', 'B0_LC0_still', 'cfg', c);

    % LC1: 低于额定 (8.0 m/s + 规则波 H=2m, T=8s, 0°)
    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 2.0; c.wavePeriod = 8.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 8.0; c.rampTime = 20; c.endTime = 160;
    cases(end+1) = struct('name', 'B0_LC1_below_8mps', 'cfg', c);

    % LC2: 额定风浪基准 (10.59 m/s + 规则波 H=3m, T=10s, 0°)
    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 160;
    cases(end+1) = struct('name', 'B0_LC2_rated_reg', 'cfg', c);

    % LC3: 高于额定大波高长周期 (18.0 m/s + 规则波 H=4m, T=12s, 0°)
    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 4.0; c.wavePeriod = 12.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 18.0; c.rampTime = 20; c.endTime = 160;
    cases(end+1) = struct('name', 'B0_LC3_above_18mps', 'cfg', c);

    % LC4: D1 错位风浪 (0° 额定风 10.59 m/s × 60° 浪向 H=3m, T=10s, 三臂非对称峰值)
    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 60.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 160;
    cases(end+1) = struct('name', 'B0_LC4_misaligned60', 'cfg', c);

    % LC5: 额定风速 + JONSWAP 不规则波 (Hs=3m, Tp=10s, 400s 统计窗)
    c = s4_default_cfg();
    c.waveType = 'irregular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 0.0; c.waveSeed = 1;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 40; c.endTime = 400;
    cases(end+1) = struct('name', 'B0_LC5_rated_JS', 'cfg', c);

    % 敏感性对照 (均基于 LC2 额定工况): 置零 Z / 无径向标定 S3 / 扣端盖 K1_noEndcap / 0% 铰阻尼
    sensList = { ...
        'B0_S_K1_Z',        'Z',           1.0; ...
        'B0_S_K1_S3',       'S3',          1.0; ...
        'B0_S_K1_noEndcap', 'K1_noEndcap', 1.0; ...
        'B0_S_hingeZeta0',  'K1',          0.0};
    for k = 1:size(sensList, 1)
        c = cases(3).cfg; % 复制 LC2_rated_reg
        c.dampingVer        = sensList{k, 2};
        c.hingeDampingScale = sensList{k, 3};
        cases(end+1) = struct('name', sensList{k, 1}, 'cfg', c); %#ok<AGROW>
    end
end

function res = s4_run_one_case(caseName, cfg, resDir)
    save('s4_case_cfg.mat', 'cfg');
    fprintf('\n[Run %s] slx=%s | wave=%s (H=%.1f, T=%.1f, dir=%.0f) | wind=%s %.2f | dt=%.1e | end=%.0fs\n', ...
        caseName, cfg.slxFile, cfg.waveType, cfg.waveHeight, cfg.wavePeriod, cfg.waveDir, ...
        cfg.windMode, cfg.windSpeed, cfg.dt, cfg.endTime);
    t0 = tic;
    evalin('base', 'wecSim;');
    elapsed = toc(t0);

    output = evalin('base', 'output');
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

    flexAngles = s4_collect_flex_angles(nt);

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
    fprintf('[Saved %s] elapsed=%.1fs | C16max=%.1e\n', outFile, elapsed, max(abs(conForces(:,:,16)), [], 'all'));
end

function angs = s4_collect_flex_angles(nt)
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

function cmp = s4_compare_cases(refRes, testRes, win)
    iRef  = refRes.t  >= win(1) & refRes.t  <= win(2);
    iTest = testRes.t >= win(1) & testRes.t <= win(2);

    tCommon = testRes.t(iTest);
    posRef  = interp1(refRes.t(iRef), refRes.pos1(iRef, :), tCommon, 'linear', 'extrap');
    posTest = testRes.pos1(iTest, :);
    posScale = max(max(abs(posRef), [], 1), 1e-6);
    posRel   = max(abs(posTest - posRef), [], 1) ./ posScale * 100;

    fMaxRel = 0;
    mMaxRel = 0;
    for ic = 1:15
        fRef  = interp1(refRes.t(iRef), refRes.constraintForces(iRef, 1:3, ic), tCommon, 'linear', 'extrap');
        fTest = testRes.constraintForces(iTest, 1:3, ic);
        fScale = max(abs(fRef), [], 'all');
        if fScale > 1e3
            fMaxRel = max(fMaxRel, max(abs(fTest - fRef), [], 'all') / fScale * 100);
        end

        mRef  = interp1(refRes.t(iRef), refRes.constraintForces(iRef, 4:6, ic), tCommon, 'linear', 'extrap');
        mTest = testRes.constraintForces(iTest, 4:6, ic);
        mScale = max(abs(mRef), [], 'all');
        if mScale > 1e4
            mMaxRel = max(mMaxRel, max(abs(mTest - mRef), [], 'all') / mScale * 100);
        end
    end

    cmp = struct('window', win, ...
        'posMaxRelPct', max(posRel), ...
        'forceMaxRelPct', fMaxRel, ...
        'momentMaxRelPct', mMaxRel);
end

function s4_restore_env(bakFile)
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    end
    if isfile('s4_case_cfg.mat')
        delete('s4_case_cfg.mat');
    end
end
