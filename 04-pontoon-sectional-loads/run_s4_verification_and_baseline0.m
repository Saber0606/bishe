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
% 注意: 所有主流程变量均以 s4_ 为前缀，且 wecSim 直接在顶层脚本 (base 工作区) 调用，
%       避免局部函数 + evalin 触发 Simulink SrcWorkspace 隔离报错。

%% ==================== 0. 执行开关 ====================
s4_run_verification = true;   % Phase A: 系泊分拆 + k×1000 回归 + dt 收敛
s4_run_baseline0    = false;  % Phase B: Baseline 0 工况矩阵与阻尼敏感性 (通过 Phase A 后改 true)
s4_run_postprocess  = true;   % 运行结束后自动统计 15 截面内力与应力
s4_skip_existing    = true;   % true = 自动跳过 s4_results/ 中配置完全一致的已跑工况 (V0/V1 无需重跑)

% 校准参数 (按需微调时长以平衡算力)
s4_v_reg_endTime   = 40;      % V1 刚接规则波参考时长 [s]
s4_v_k1000_endTime = 16;      % V2 k×1000 回归时长 [s] (ramp=5s, 稳态比对 [6, 16]s 完整 1 波周期, 约 35 分钟)
s4_v_k1000_solver  = 'ode4';  % 实测 ode4 @ dt=2e-5 s 唯一稳定兼容 MooringNLStatic (2s 耗时 260s)
s4_v_k1000_dt      = 2e-5;    % V2 ode4 稳定步长 [s]
s4_v_dtconv_end    = 60;      % V3/V4 dt 收敛对比时长 [s]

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
    s4_tmp_aero = load(fullfile('mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat'));
    aeroloads = s4_tmp_aero.aeroloads;
    if isfield(aeroloads, 'ROSCO') && isfield(aeroloads.ROSCO, 'F_aero')
        aeroloads.ROSCO.F_aero(:) = 0;
    end
    if isfield(aeroloads, 'Baseline') && isfield(aeroloads.Baseline, 'F_aero')
        aeroloads.Baseline.F_aero(:) = 0;
    end
    save(s4_parked_aero, 'aeroloads');
    clear s4_tmp_aero aeroloads;
end

s4_orig_input_bak = '';
if isfile('wecSimInputFile.m')
    s4_orig_input_bak = 'wecSimInputFile_backup_before_s4.m';
    copyfile('wecSimInputFile.m', s4_orig_input_bak);
end
s4_cleanup = onCleanup(@() s4_restore_env(s4_orig_input_bak));
copyfile('wecSimInputFile_16body_s4.m', 'wecSimInputFile.m');

%% ==================== 2. 组装工况队列 ====================
s4_queue = struct('name', {}, 'cfg', {}, 'phase', {});
if s4_run_verification
    s4_vq = s4_build_verif_queue(s4_parked_aero, s4_v_reg_endTime, s4_v_k1000_endTime, s4_v_k1000_solver, s4_v_k1000_dt, s4_v_dtconv_end);
    for s4_k = 1:numel(s4_vq)
        s4_queue(end+1) = s4_vq(s4_k); %#ok<SAGROW>
    end
    clear s4_vq s4_k;
end
if s4_run_baseline0
    s4_bq = s4_build_baseline0_matrix(s4_parked_aero);
    for s4_k = 1:numel(s4_bq)
        s4_queue(end+1) = s4_bq(s4_k); %#ok<SAGROW>
    end
    clear s4_bq s4_k;
end

s4_logLines = {};
s4_logLines{end+1} = sprintf('=== Stage 4 Verification & Baseline 0 Suite (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
s4_logLines{end+1} = sprintf('MATLAB: %s | Damping = K1 | HingeZeta = 1.0%%', version);

s4_verifSummary = struct();
s4_resByName = struct();

%% ==================== 3. 顶层循环直接调用 wecSim (确保 base 为 SrcWorkspace) ====================
for s4_iq = 1:numel(s4_queue)
    s4_item = s4_queue(s4_iq);
    s4_matPath = fullfile(s4_res_dir, [s4_item.name '.mat']);
    if s4_skip_existing && isfile(s4_matPath)
        s4_cached = load(s4_matPath);
        if isfield(s4_cached, 'cfg') && s4_cfg_matches(s4_cached.cfg, s4_item.cfg)
            s4_resByName.(s4_item.name) = s4_cached;
            fprintf('[Skip/Cached %d/%d] %s 配置一致，已直接载入缓存 (%s)\n', ...
                s4_iq, numel(s4_queue), s4_item.name, s4_matPath);
            clear s4_cached s4_matPath;
            continue;
        end
        clear s4_cached;
    end
    clear s4_matPath;

    cfg = s4_item.cfg;
    save('s4_case_cfg.mat', 'cfg');
    clear simOut flexAngle1_out flexAngle2_out flexAngle3_out flexAngle4_out flexAngle5_out ...
          flexAngle6_out flexAngle7_out flexAngle8_out flexAngle9_out flexAngle10_out ...
          flexAngle11_out flexAngle12_out flexAngle13_out flexAngle14_out flexAngle15_out;

    fprintf('\n[%s %d/%d] slx=%s | solver=%s | wave=%s (H=%.1f, T=%.1f, dir=%.0f) | wind=%s %.2f | dt=%.1e | end=%.0fs\n', ...
        s4_item.name, s4_iq, numel(s4_queue), cfg.slxFile, cfg.solver, cfg.waveType, cfg.waveHeight, cfg.wavePeriod, ...
        cfg.waveDir, cfg.windMode, cfg.windSpeed, cfg.dt, cfg.endTime);

    s4_t0 = tic;
    wecSim;
    s4_elapsed = toc(s4_t0);

    s4_res = s4_save_case_result(s4_item.name, s4_item.cfg, s4_elapsed, output, s4_res_dir);
    s4_resByName.(s4_item.name) = s4_res;

    if strcmp(s4_item.name, 'V1_fixed_split_reg') && s4_run_verification
        s4_secPerStep = s4_elapsed / (s4_item.cfg.endTime / s4_item.cfg.dt);
        fprintf('[info] V1 (ode4, dt=0.001) 耗时 %.1fs (单步 %.3f ms), 下面进入 V2 (k×1000, %s, dt=%.4g)...\n', ...
            s4_elapsed, s4_secPerStep*1e3, s4_v_k1000_solver, s4_v_k1000_dt);
        clear s4_secPerStep;
    end

    if strcmp(s4_item.phase, 'B0')
        s4_c16max = max(abs(s4_res.constraintForces(:,:,16)), [], 'all');
        s4_logLines{end+1} = sprintf('[%s] EndTime=%.0fs | dt=%.4f | C16max=%.1e | Elapsed=%.1fs', ...
            s4_item.name, s4_item.cfg.endTime, s4_item.cfg.dt, s4_c16max, s4_elapsed); %#ok<SAGROW>
        fprintf('%s\n', s4_logLines{end});
        clear s4_c16max;
    end
end

%% ==================== 4. Phase A 校准汇总与自检 ====================
if s4_run_verification
    [s4_verifLines, s4_verifSummary] = s4_evaluate_phase_a(s4_resByName, s4_v_k1000_endTime, s4_v_dtconv_end);
    for s4_il = 1:numel(s4_verifLines)
        s4_logLines{end+1} = s4_verifLines{s4_il}; %#ok<SAGROW>
        fprintf('%s\n', s4_verifLines{s4_il});
    end
    clear s4_verifLines s4_il;
end

%% ==================== 5. 保存日志与自动后处理 ====================
s4_fidLog = fopen(fullfile(s4_res_dir, 's4_run_log.txt'), 'w');
if s4_fidLog ~= -1
    for s4_i = 1:numel(s4_logLines)
        fprintf(s4_fidLog, '%s\n', s4_logLines{s4_i});
    end
    fclose(s4_fidLog);
end
s4_fidJ = fopen(fullfile(s4_res_dir, 's4_verification_summary.json'), 'w');
if s4_fidJ ~= -1
    fprintf(s4_fidJ, '%s\n', jsonencode(s4_verifSummary, 'PrettyPrint', true));
    fclose(s4_fidJ);
end

if s4_run_postprocess
    postprocess_s4_sectional_loads(s4_res_dir);
end

fprintf('\n[DONE] 阶段 4 批处理任务执行完毕，结果已写入 %s/\n', s4_res_dir);

%% ==================== 本地辅助函数 ====================
function cfg = s4_default_cfg()
    cfg = struct();
    cfg.slxFile             = 'SModel_16body_s4.slx';
    cfg.solver              = 'ode4';
    cfg.endTime             = 120;
    cfg.rampTime            = 20;
    cfg.dt                  = 0.0005;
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
    cfg.hingeOmegaRef       = 6.28;
    cfg.hingeDampingScale   = 1.0;
end

function q = s4_build_verif_queue(parkedAeroMat, vRegEnd, vK1000End, vK1000Solver, vK1000Dt, vDtConvEnd)
    q = struct('name', {}, 'cfg', {}, 'phase', {});

    % 基准规则波模板 (保持 V0/V1/V2 历史兼容参数以直接命中 s4_results 缓存)
    cReg = s4_default_cfg();
    cReg.slxFile = 'SModel_16body_s4_fixed_ref.slx';
    cReg.waveType = 'regular'; cReg.waveHeight = 2.0; cReg.wavePeriod = 10.0; cReg.waveDir = 0.0;
    cReg.windMode = 'constant'; cReg.windSpeed = 10.59;
    cReg.dt = 0.001; cReg.dtOut = 0.01; cReg.rampTime = 5.0; cReg.endTime = vRegEnd;
    cReg.hingeOmegaRef = 221.0;

    % V2 放第一位: Gimbal k×1000 刚接回归 (保持 omegaRef=221 命中已跑缓存)
    c2 = cReg;
    c2.slxFile = 'SModel_16body_s4.slx';
    c2.solver  = vK1000Solver;
    c2.hingeStiffnessScale = 1000.0;
    c2.hingeDampingScale   = 1.0;
    c2.dt      = vK1000Dt;
    c2.endTime = vK1000End;
    q(end+1) = struct('name', 'V2_gimbal_k1000_reg', 'cfg', c2, 'phase', 'A');

    % V3: Gimbal 1×k (标定至 1.00 Hz 一阶弯曲模态 1.0% 阻尼, dt=0.0005 s)
    c3 = cReg;
    c3.slxFile = 'SModel_16body_s4.slx';
    c3.hingeStiffnessScale = 1.0;
    c3.hingeDampingScale   = 1.0;
    c3.hingeOmegaRef       = 6.28;
    c3.dt       = 0.0005;
    c3.rampTime = 10.0;
    c3.endTime  = vDtConvEnd;
    q(end+1) = struct('name', 'V3_gimbal_k1_dt0005_w628', 'cfg', c3, 'phase', 'A');

    % V4: Gimbal 1×k (omegaRef=6.28, dt=0.00025 s 步长收敛检验)
    c4 = c3;
    c4.dt = 0.00025;
    q(end+1) = struct('name', 'V4_gimbal_k1_dt00025_w628', 'cfg', c4, 'phase', 'A');

    % V0: 外柱分拆系泊静水平衡 (直接命中已跑缓存)
    c0 = s4_default_cfg();
    c0.slxFile = 'SModel_16body_s4_fixed_ref.slx';
    c0.waveType = 'noWave'; c0.windMode = 'still'; c0.windSpeed = 0;
    c0.aeroLoadsType = 0; c0.aeroLoadsName = parkedAeroMat;
    c0.dt = 0.01; c0.dtOut = 0.1; c0.rampTime = 0; c0.endTime = 30;
    c0.hingeOmegaRef = 221.0;
    q(end+1) = struct('name', 'V0_fixed_split_still', 'cfg', c0, 'phase', 'A');

    % V1: 分拆系泊 + Fixed 刚接规则波参考 (直接命中已跑缓存)
    q(end+1) = struct('name', 'V1_fixed_split_reg', 'cfg', cReg, 'phase', 'A');
end

function cases = s4_build_baseline0_matrix(parkedAeroMat)
    cases = struct('name', {}, 'cfg', {}, 'phase', {});

    c = s4_default_cfg();
    c.waveType = 'noWave'; c.windMode = 'still'; c.windSpeed = 0;
    c.aeroLoadsType = 0; c.aeroLoadsName = parkedAeroMat;
    c.rampTime = 0; c.endTime = 60;
    cases(end+1) = struct('name', 'B0_LC0_still', 'cfg', c, 'phase', 'B0');

    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 2.0; c.wavePeriod = 8.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 8.0; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC1_below_8mps', 'cfg', c, 'phase', 'B0');

    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC2_rated_reg', 'cfg', c, 'phase', 'B0');

    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 4.0; c.wavePeriod = 12.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 18.0; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC3_above_18mps', 'cfg', c, 'phase', 'B0');

    c = s4_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 60.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC4_misaligned60', 'cfg', c, 'phase', 'B0');

    c = s4_default_cfg();
    c.waveType = 'irregular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 0.0; c.waveSeed = 1;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 40; c.endTime = 400;
    cases(end+1) = struct('name', 'B0_LC5_rated_JS', 'cfg', c, 'phase', 'B0');

    sensList = { ...
        'B0_S_K1_Z',        'Z',           1.0; ...
        'B0_S_K1_S3',       'S3',          1.0; ...
        'B0_S_K1_noEndcap', 'K1_noEndcap', 1.0; ...
        'B0_S_hingeZeta0',  'K1',          0.0};
    for k = 1:size(sensList, 1)
        c = cases(3).cfg;
        c.dampingVer        = sensList{k, 2};
        c.hingeDampingScale = sensList{k, 3};
        cases(end+1) = struct('name', sensList{k, 1}, 'cfg', c, 'phase', 'B0'); %#ok<AGROW>
    end
end

function res = s4_save_case_result(caseName, cfg, elapsed, output, resDir)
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

function [lines, summary] = s4_evaluate_phase_a(resByName, vK1000End, vDtConvEnd)
    lines = {};
    summary = struct();

    resV0 = resByName.V0_fixed_split_still;
    mSum0 = squeeze(sum(resV0.mooringForces, 3));
    c16Max0 = max(abs(resV0.constraintForces(:, :, 16)), [], 'all');
    line180 = resV0.mooringForces(end, 1:3, 1);
    line60  = resV0.mooringForces(end, 1:3, 2);
    line300 = resV0.mooringForces(end, 1:3, 3);
    FzSymErr = max(abs([line60(3) - line180(3), line300(3) - line180(3)])) / max(1, abs(line180(3))) * 100;
    summary.splitMooringStill = struct('heaveEndM', resV0.pos1(end, 3) - (-3.731), ...
        'sumMoorFzEndMN', mSum0(end, 3)/1e6, 'lineFzSymErrPct', FzSymErr, 'c16Max', c16Max0);
    lines{end+1} = sprintf('[V0 Split Mooring Still] HeaveEnd=%.4f m | SumMoorFzEnd=%.3f MN | LineFzSymErr=%.4f%% | C16max=%.1e (%.1fs)', ...
        summary.splitMooringStill.heaveEndM, summary.splitMooringStill.sumMoorFzEndMN, FzSymErr, c16Max0, resV0.elapsedSec);

    resV1 = resByName.V1_fixed_split_reg;
    resV2 = resByName.V2_gimbal_k1000_reg;
    regWin = [max(5.0, vK1000End - 10.0), vK1000End];
    regCmp = s4_compare_cases(resV1, resV2, regWin);
    summary.k1000Regression = regCmp;
    lines{end+1} = sprintf('[V2 k×1000 vs V1 Fixed] PosMaxRel=%.3f%% | WaveBand(1s LP) Force=%.3f%%, Moment=%.3f%% | Raw(with 31Hz) Force=%.3f%%, Moment=%.3f%% (%.1fs)', ...
        regCmp.posMaxRelPct, regCmp.lpForceMaxRelPct, regCmp.lpMomentMaxRelPct, regCmp.forceMaxRelPct, regCmp.momentMaxRelPct, resV2.elapsedSec);

    resV3 = resByName.V3_gimbal_k1_dt0005_w628;
    if ~isempty(resV3.flexAngles)
        angMaxDeg = max(abs(resV3.flexAngles), [], 'all') * 180 / pi;
        iSteady = resV3.t >= 20.0;
        kVec = reshape(resV3.cfg.hingeK0, [1, 3, 1]);
        cVec = reshape(resV3.cfg.hingeDampingScale * (2.0 * resV3.cfg.hingeZeta / resV3.cfg.hingeOmegaRef) .* resV3.cfg.hingeK0, [1, 3, 1]);
        dtOutStep = median(diff(resV3.t));
        angA = resV3.flexAngles;
        angV = zeros(size(angA));
        angV(1,:,:) = (angA(2,:,:) - angA(1,:,:)) / dtOutStep;
        angV(2:end-1,:,:) = (angA(3:end,:,:) - angA(1:end-2,:,:)) / (2*dtOutStep);
        angV(end,:,:) = (angA(end,:,:) - angA(end-1,:,:)) / dtOutStep;
        M_el = -angA(iSteady, :, :) .* kVec - angV(iSteady, :, :) .* cVec;
        M_tot = resV3.constraintForces(iSteady, 4:6, 1:15);
        mAbsMax = max(abs(M_tot), [], 'all');
        diffSame = max(abs(M_tot - M_el), [], 'all') / max(1, mAbsMax);
        diffFlip = max(abs(M_tot + M_el), [], 'all') / max(1, mAbsMax);

        % 检验 1.00 Hz 弯曲瞬态在 1% 阻尼下 [10,20]s -> [50,60]s 衰减比
        m10 = resV3.t >= 10 & resV3.t <= 20;
        m50 = resV3.t >= 50 & resV3.t <= 60;
        hf10 = std(resV3.constraintForces(m10, 5, 11) - movmean(resV3.constraintForces(m10, 5, 11), 101));
        hf50 = std(resV3.constraintForces(m50, 5, 11) - movmean(resV3.constraintForces(m50, 5, 11), 101));
        summary.elasticSelfCheck = struct('maxAngleDeg', angMaxDeg, ...
            'relDiffSameSign', diffSame, 'relDiffFlipSign', diffFlip, ...
            'hf10Std', hf10, 'hf50Std', hf50, 'hfDecayRatio', hf50 / max(1, hf10));
        lines{end+1} = sprintf('[V3 M=k*theta+c*w Check] MaxAngle=%.4f deg | RelDiff(same/flip)=%.3f%% / %.3f%% | >=1Hz Decay(50-60/10-20s)=%.3f (%.1fs)', ...
            angMaxDeg, diffSame*100, diffFlip*100, hf50 / max(1, hf10), resV3.elapsedSec);
    end

    resV4 = resByName.V4_gimbal_k1_dt00025_w628;
    dtCmp = s4_compare_cases(resV3, resV4, [20.0, vDtConvEnd]);
    summary.dtConvergence = dtCmp;
    lines{end+1} = sprintf('[V4 dt=0.00025 vs V3 dt=0.0005] PosMaxRel=%.4f%% | ForceMaxRel=%.4f%% | MomentMaxRel=%.4f%% (%.1fs)', ...
        dtCmp.posMaxRelPct, dtCmp.forceMaxRelPct, dtCmp.momentMaxRelPct, resV4.elapsedSec);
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
    lpFMaxRel = 0;
    lpMMaxRel = 0;
    nLP = max(1, round(1.0 / max(median(diff(tCommon)), 1e-4)) + 1);
    for ic = 1:15
        fRef  = interp1(refRes.t(iRef), refRes.constraintForces(iRef, 1:3, ic), tCommon, 'linear', 'extrap');
        fTest = testRes.constraintForces(iTest, 1:3, ic);
        fScale = max(abs(fRef), [], 'all');
        if fScale > 1e3
            fMaxRel = max(fMaxRel, max(abs(fTest - fRef), [], 'all') / fScale * 100);
            fRefLP  = movmean(fRef, nLP, 1);
            fTestLP = movmean(fTest, nLP, 1);
            lpFMaxRel = max(lpFMaxRel, max(abs(fTestLP - fRefLP), [], 'all') / max(abs(fRefLP), [], 'all') * 100);
        end

        mRef  = interp1(refRes.t(iRef), refRes.constraintForces(iRef, 4:6, ic), tCommon, 'linear', 'extrap');
        mTest = testRes.constraintForces(iTest, 4:6, ic);
        mScale = max(abs(mRef), [], 'all');
        if mScale > 1e4
            mMaxRel = max(mMaxRel, max(abs(mTest - mRef), [], 'all') / mScale * 100);
            mRefLP  = movmean(mRef, nLP, 1);
            mTestLP = movmean(mTest, nLP, 1);
            lpMMaxRel = max(lpMMaxRel, max(abs(mTestLP - mRefLP), [], 'all') / max(abs(mRefLP), [], 'all') * 100);
        end
    end

    cmp = struct('window', win, ...
        'posMaxRelPct', max(posRel), ...
        'forceMaxRelPct', fMaxRel, ...
        'momentMaxRelPct', mMaxRel, ...
        'lpForceMaxRelPct', lpFMaxRel, ...
        'lpMomentMaxRelPct', lpMMaxRel);
end

function ok = s4_cfg_matches(a, b)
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

function s4_restore_env(bakFile)
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    end
    if isfile('s4_case_cfg.mat')
        delete('s4_case_cfg.mat');
    end
end
