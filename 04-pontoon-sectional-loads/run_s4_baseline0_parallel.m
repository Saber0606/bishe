function run_s4_baseline0_parallel(nWorkers, tryAccel)
%% run_s4_baseline0_parallel.m
% 阶段 4 Phase B (Baseline 0 柔性铰全工况) 多核并行加速主控脚本 (Windows MATLAB R2025a / WEC-Sim v7.1.0)
%
% 提速策略 (针对 14 核 Windows 工作机 + 柔性铰 SModel_16body_s4.slx):
%   1) 独立沙盒 + parpool('Processes') + parfeval 异构调度:
%      - 将最长的 400 s 不规则波 B0_LC5_rated_JS 排在首位立即启动,
%        其余 9 个 60-120 s 工况分配至其他核并行求解, 彻底消除排队等待;
%      - 每个 worker 在 s4_par_work/<caseName>/ 独立运行 evalin('base','clearvars; wecSim;'),
%        只读共享根目录 futi_16body.h5 与 mostData/, 互不抢占 output/ 与 slprj/;
%   2) 可选 Accelerator C-MEX 加速 (启动前自动用 0.2s 探针测试, 失败则自动回退 'normal');
%   3) 自动复用 s4_cmp_results/Gimbal_LC2.mat (若存在且配置一致) 作为 B0_LC2_rated_reg, 并支持断点续跑;
%   4) 结束后自动调用 postprocess_s4_sectional_loads('s4_results') 并额外输出 15 截面三轴相对转角汇总表
%      s4_results/s4_flex_angles_summary.csv / .txt。
%
% 用法 (在工作目录 E:\S\科研\毕设\model\16\wecsim\ 运行):
%   >> run_s4_baseline0_parallel          % 默认 6 核并行 + 自动探测 accelerator (兼顾 16-32GB 内存)
%   >> run_s4_baseline0_parallel(8)       % 32GB+ 内存可手动开 8 核或 10 核
%   >> run_s4_baseline0_parallel(6, false)% 若需强制关闭 accelerator、仅用多核 normal 模式

%% ---------- 0. Worker 回调入口 (供 parfeval 跨进程安全调用) ----------
if nargin >= 1 && (ischar(nWorkers) || isstring(nWorkers)) && strcmp(char(nWorkers), '__worker__')
    s4par_worker_exec(tryAccel);
    return;
end

%% ---------- 1. 参数与环境前置检查 ----------
if nargin < 1 || isempty(nWorkers)
    nCores = feature('numcores');
    nWorkers = min(6, max(2, nCores - 2));
end
if nargin < 2 || isempty(tryAccel)
    tryAccel = true;
end

assert(license('test', 'Distrib_Computing_Toolbox') == 1, ...
    '未检测到 Parallel Computing Toolbox 授权，请改用 run_s4_verification_and_baseline0');

rootDir = pwd;
assert(isfile(fullfile(rootDir, 'futi_16body.h5')), '缺少 futi_16body.h5');
assert(isfile(fullfile(rootDir, 'SModel_16body_s4.slx')), '缺少 SModel_16body_s4.slx');
assert(isfile(fullfile(rootDir, 'w7.m')) || isfile(fullfile(rootDir, 'w7-assembly-data-16body.m')), ...
    '缺少 w7.m 或 w7-assembly-data-16body.m');
assert(isfile(fullfile(rootDir, 'wecSimInputFile_16body_s4.m')), '缺少 wecSimInputFile_16body_s4.m');
assert(isfile(fullfile(rootDir, 'postprocess_s4_sectional_loads.m')), '缺少 postprocess_s4_sectional_loads.m');
assert(isfolder(fullfile(rootDir, 'mostData')), '缺少 mostData/');

resDir = fullfile(rootDir, 's4_results');
if ~isfolder(resDir)
    mkdir(resDir);
end
workRoot = fullfile(rootDir, 's4_par_work');
if ~isfolder(workRoot)
    mkdir(workRoot);
end

% 确保静风停桨气动文件就绪
parkedAeroRel = fullfile('s4_results', 'Aeroloads_IEA15MW_parked.mat');
parkedAeroAbs = fullfile(rootDir, parkedAeroRel);
if ~isfile(parkedAeroAbs)
    tmpAero = load(fullfile(rootDir, 'mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat'));
    aeroloads = tmpAero.aeroloads;
    if isfield(aeroloads, 'ROSCO') && isfield(aeroloads.ROSCO, 'F_aero')
        aeroloads.ROSCO.F_aero(:) = 0;
    end
    if isfield(aeroloads, 'Baseline') && isfield(aeroloads.Baseline, 'F_aero')
        aeroloads.Baseline.F_aero(:) = 0;
    end
    save(parkedAeroAbs, 'aeroloads');
end

%% ---------- 2. 组装 Phase B Baseline 0 队列 (最长 400s LC5 置顶优先调度) ----------
queue = s4par_build_baseline0_queue(parkedAeroRel);
% 将 B0_LC5_rated_JS 移至第 1 位，确保它最先开工
idxLC5 = find(strcmp({queue.name}, 'B0_LC5_rated_JS'), 1);
if ~isempty(idxLC5) && idxLC5 > 1
    lc5Item = queue(idxLC5);
    queue(idxLC5) = [];
    queue = [lc5Item, queue];
end

% 若 s4_cmp_results/Gimbal_LC2.mat 已存在且配置与 B0_LC2_rated_reg 一致，直接复用
cmpLc2Path = fullfile(rootDir, 's4_cmp_results', 'Gimbal_LC2.mat');
b0Lc2Path  = fullfile(resDir, 'B0_LC2_rated_reg.mat');
if ~isfile(b0Lc2Path) && isfile(cmpLc2Path)
    idxLC2 = find(strcmp({queue.name}, 'B0_LC2_rated_reg'), 1);
    if ~isempty(idxLC2)
        cachedCmp = load(cmpLc2Path);
        if isfield(cachedCmp, 'cfg') && s4par_cfg_matches(cachedCmp.cfg, queue(idxLC2).cfg)
            cachedCmp.caseName = 'B0_LC2_rated_reg';
            save(b0Lc2Path, '-struct', 'cachedCmp');
            fprintf('[Reuse] 已将 s4_cmp_results/Gimbal_LC2.mat 复用为 s4_results/B0_LC2_rated_reg.mat\n');
        end
    end
end

% 筛选尚未完成的工况
pending = struct('name', {}, 'cfg', {}, 'phase', {});
for i = 1:numel(queue)
    matPath = fullfile(resDir, [queue(i).name '.mat']);
    if isfile(matPath)
        cached = load(matPath, 'cfg');
        if isfield(cached, 'cfg') && s4par_cfg_matches(cached.cfg, queue(i).cfg)
            fprintf('[Skip/Cached] %s 已存在且配置一致，跳过\n', queue(i).name);
            continue;
        end
    end
    pending(end+1) = queue(i); %#ok<AGROW>
end

if isempty(pending)
    fprintf('[info] Baseline 0 全部 10 个工况均已存在，直接进入后处理。\n');
else
    %% ---------- 3. 预探针检测 Accelerator 模式 ----------
    simuModeUse = 'normal';
    if tryAccel
        fprintf('[Probe] 正在用 0.2s 预测试 Simulink Accelerator 模式...\n');
        [okAccel, msgAccel] = s4par_probe_accelerator(rootDir, workRoot, queue(end).cfg);
        if okAccel
            simuModeUse = 'accelerator';
            fprintf('[PASS] Accelerator 模式可用 (%s)，后续并行工况默认启用。\n', msgAccel);
        else
            fprintf('[WARN] Accelerator 不可用 (%s)，自动回退 normal 模式并行。\n', msgAccel);
        end
    end

    %% ---------- 4. 启动 Process 并行池并分发任务 ----------
    nPool = min(nWorkers, numel(pending));
    pool = gcp('nocreate');
    if isempty(pool) || ~isa(pool, 'parallel.ProcessPool') || pool.NumWorkers ~= nPool
        if ~isempty(pool)
            delete(pool);
        end
        fprintf('[Pool] 正在启动 %d 核 Process 并行池...\n', nPool);
        pool = parpool('Processes', nPool);
    else
        fprintf('[Pool] 复用现有 %d 核 Process 并行池。\n', pool.NumWorkers);
    end

    % 确保每个 worker 均能解析本函数路径
    pctRunOnAll(sprintf('addpath(''%s'')', strrep(rootDir, '''', '''''')));

    tWall0 = tic;
    futures = repmat(parallel.FevalFuture, 1, numel(pending));
    for k = 1:numel(pending)
        task = struct();
        task.item       = pending(k);
        task.rootDir    = rootDir;
        task.resDir     = resDir;
        task.workRoot   = workRoot;
        task.simuMode   = simuModeUse;
        futures(k) = parfeval(pool, @run_s4_baseline0_parallel, 1, '__worker__', task);
        fprintf('[Queued %2d/%2d] %-20s (end=%.0fs, mode=%s)\n', ...
            k, numel(pending), pending(k).name, pending(k).cfg.endTime, simuModeUse);
    end

    fprintf('\n[Running] 已提交 %d 个并行工况，按完成先后实时回传...\n', numel(pending));
    logLines = {};
    logLines{end+1} = sprintf('=== Stage 4 Baseline 0 Parallel Run (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    logLines{end+1} = sprintf('Workers=%d | DefaultSimuMode=%s | Pending=%d', nPool, simuModeUse, numel(pending));
    nFail = 0;
    for doneCnt = 1:numel(pending)
        try
            [~, outInfo] = fetchNext(futures);
            msg = sprintf('[Done %2d/%2d | Wall %.1f min] %-20s | mode=%-11s | elapsed=%.1fs | C16max=%.1e | maxAng=%.4f deg', ...
                doneCnt, numel(pending), toc(tWall0)/60, outInfo.caseName, outInfo.usedMode, ...
                outInfo.elapsedSec, outInfo.c16Max, outInfo.maxAngleDeg);
            fprintf('%s\n', msg);
            logLines{end+1} = msg; %#ok<SAGROW>
        catch ME
            nFail = nFail + 1;
            msg = sprintf('[FAIL %2d/%2d] %s', doneCnt, numel(pending), ME.message);
            fprintf(2, '%s\n', msg);
            logLines{end+1} = msg; %#ok<SAGROW>
        end
    end
    fprintf('\n[Parallel Batch Finished] 总墙钟耗时 %.2f 分钟 | 成功 %d / 失败 %d\n', ...
        toc(tWall0)/60, numel(pending) - nFail, nFail);

    fidL = fopen(fullfile(resDir, 's4_parallel_run_log.txt'), 'w');
    if fidL ~= -1
        for i = 1:numel(logLines), fprintf(fidL, '%s\n', logLines{i}); end
        fclose(fidL);
    end
end

%% ---------- 5. 自动后处理：15 截面内力应力 + 15 截面三轴相对转角 ----------
postprocess_s4_sectional_loads(resDir);
s4par_write_flex_angles_summary(resDir);
end

%% ==================== Worker 执行函数 ====================
function outInfo = s4par_worker_exec(task)
    origDir = pwd;
    item     = task.item;
    rootDir  = task.rootDir;
    resDir   = task.resDir;
    workRoot = task.workRoot;
    caseName = item.name;

    sandboxDir = fullfile(workRoot, caseName);
    if isfolder(sandboxDir)
        try, rmdir(sandboxDir, 's'); catch, end
    end
    mkdir(sandboxDir);
    cleanupObj = onCleanup(@() s4par_cleanup_sandbox(origDir, sandboxDir));

    % 复制轻量必需文件 (不复制 mostData/ 与 115MB .h5，改用绝对路径只读)
    copyfile(fullfile(rootDir, 'wecSimInputFile_16body_s4.m'), fullfile(sandboxDir, 'wecSimInputFile.m'));
    copyfile(fullfile(rootDir, 'SModel_16body_s4.slx'), fullfile(sandboxDir, 'SModel_16body_s4.slx'));
    if isfile(fullfile(rootDir, 'w7.m'))
        copyfile(fullfile(rootDir, 'w7.m'), fullfile(sandboxDir, 'w7.m'));
    end
    if isfile(fullfile(rootDir, 'w7-assembly-data-16body.m'))
        copyfile(fullfile(rootDir, 'w7-assembly-data-16body.m'), fullfile(sandboxDir, 'w7-assembly-data-16body.m'));
    end

    cfgRun = item.cfg;
    cfgRun.simuMode    = task.simuMode;
    cfgRun.h5File      = fullfile(rootDir, 'futi_16body.h5');
    cfgRun.mostDataDir = fullfile(rootDir, 'mostData');
    cfgRun.aeroLoadsName = fullfile(rootDir, item.cfg.aeroLoadsName);

    cd(sandboxDir);
    cfg = cfgRun;
    save(fullfile(sandboxDir, 's4_case_cfg.mat'), 'cfg');

    usedMode = cfgRun.simuMode;
    t0 = tic;
    try
        evalin('base', 'clearvars; wecSim;');
    catch ME
        if strcmpi(usedMode, 'accelerator')
            fprintf('[Worker %s] Accelerator 失败 (%s)，自动回退 normal 重跑...\n', caseName, ME.message);
            usedMode = 'normal';
            cfg.simuMode = 'normal';
            save(fullfile(sandboxDir, 's4_case_cfg.mat'), 'cfg');
            t0 = tic;
            evalin('base', 'clearvars; wecSim;');
        else
            rethrow(ME);
        end
    end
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
    flexAngles = s4par_collect_flex_angles(nt);

    % 存盘时恢复标准相对口径 cfg (去除临时绝对路径字段)
    cfgSaved = item.cfg;
    cfgSaved.simuMode = usedMode;

    res = struct();
    res.caseName         = caseName;
    res.cfg              = cfgSaved;
    res.elapsedSec       = elapsed;
    res.t                = t;
    res.pos1             = output.bodies(1).position;
    res.constraintForces = conForces;
    res.mooringForces    = moorForces;
    res.towerBaseLoad    = output.windTurbine(1).towerBaseLoad;
    res.turbinePower     = output.windTurbine(1).turbinePower;
    res.flexAngles       = flexAngles;

    tmpMat = fullfile(resDir, sprintf('%s_tmp_%d.mat', caseName, randi(99999999)));
    dstMat = fullfile(resDir, [caseName '.mat']);
    save(tmpMat, '-struct', 'res');
    movefile(tmpMat, dstMat, 'f');

    maxAngDeg = 0;
    if ~isempty(flexAngles)
        maxAngDeg = max(abs(flexAngles), [], 'all') * 180 / pi;
    end
    outInfo = struct('caseName', caseName, 'usedMode', usedMode, 'elapsedSec', elapsed, ...
        'c16Max', max(abs(conForces(:, :, 16)), [], 'all'), 'maxAngleDeg', maxAngDeg);
    clear cleanupObj;
end

function [ok, msg] = s4par_probe_accelerator(rootDir, workRoot, refCfg)
    origDir = pwd;
    probeDir = fullfile(workRoot, '_probe_accel');
    if isfolder(probeDir)
        try, rmdir(probeDir, 's'); catch, end
    end
    mkdir(probeDir);
    cleanupObj = onCleanup(@() s4par_cleanup_sandbox(origDir, probeDir));

    copyfile(fullfile(rootDir, 'wecSimInputFile_16body_s4.m'), fullfile(probeDir, 'wecSimInputFile.m'));
    copyfile(fullfile(rootDir, 'SModel_16body_s4.slx'), fullfile(probeDir, 'SModel_16body_s4.slx'));
    if isfile(fullfile(rootDir, 'w7.m'))
        copyfile(fullfile(rootDir, 'w7.m'), fullfile(probeDir, 'w7.m'));
    end
    if isfile(fullfile(rootDir, 'w7-assembly-data-16body.m'))
        copyfile(fullfile(rootDir, 'w7-assembly-data-16body.m'), fullfile(probeDir, 'w7-assembly-data-16body.m'));
    end

    cfg = refCfg;
    cfg.simuMode      = 'accelerator';
    cfg.endTime       = 0.2;
    cfg.rampTime      = 0.0;
    cfg.dt            = 0.0005;
    cfg.h5File        = fullfile(rootDir, 'futi_16body.h5');
    cfg.mostDataDir   = fullfile(rootDir, 'mostData');
    cfg.aeroLoadsName = fullfile(rootDir, refCfg.aeroLoadsName);

    cd(probeDir);
    save(fullfile(probeDir, 's4_case_cfg.mat'), 'cfg');
    try
        t0 = tic;
        evalin('base', 'clearvars; wecSim;');
        ok = true;
        msg = sprintf('0.2s 预测试通过 (%.1fs)', toc(t0));
    catch ME
        ok = false;
        msg = ME.message;
    end
    clear cleanupObj;
end

function s4par_cleanup_sandbox(origDir, sandboxDir)
    try, cd(origDir); catch, end
    try, bdclose('all'); catch, end
    if isfolder(sandboxDir)
        try, rmdir(sandboxDir, 's'); catch, end
    end
end

%% ==================== 工况构造与辅助函数 ====================
function cfg = s4par_default_cfg()
    cfg = struct();
    cfg.slxFile             = 'SModel_16body_s4.slx';
    cfg.solver              = 'ode4';
    cfg.simuMode            = 'normal';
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

function cases = s4par_build_baseline0_queue(parkedAeroRel)
    cases = struct('name', {}, 'cfg', {}, 'phase', {});

    c = s4par_default_cfg();
    c.waveType = 'noWave'; c.windMode = 'still'; c.windSpeed = 0;
    c.aeroLoadsType = 0; c.aeroLoadsName = parkedAeroRel;
    c.rampTime = 0; c.endTime = 60;
    cases(end+1) = struct('name', 'B0_LC0_still', 'cfg', c, 'phase', 'B0');

    c = s4par_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 2.0; c.wavePeriod = 8.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 8.0; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC1_below_8mps', 'cfg', c, 'phase', 'B0');

    c = s4par_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC2_rated_reg', 'cfg', c, 'phase', 'B0');

    c = s4par_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 4.0; c.wavePeriod = 12.0; c.waveDir = 0.0;
    c.windMode = 'constant'; c.windSpeed = 18.0; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC3_above_18mps', 'cfg', c, 'phase', 'B0');

    c = s4par_default_cfg();
    c.waveType = 'regular'; c.waveHeight = 3.0; c.wavePeriod = 10.0; c.waveDir = 60.0;
    c.windMode = 'constant'; c.windSpeed = 10.59; c.rampTime = 20; c.endTime = 120;
    cases(end+1) = struct('name', 'B0_LC4_misaligned60', 'cfg', c, 'phase', 'B0');

    c = s4par_default_cfg();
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

function angs = s4par_collect_flex_angles(nt)
    angs = [];
    hasSimOut = evalin('base', 'exist(''simOut'', ''var'')');
    tmp = zeros(nt, 3, 15);
    foundAny = false;
    for ic = 1:15
        vname = sprintf('flexAngle%d_out', ic);
        val = [];
        if hasSimOut
            try, val = evalin('base', sprintf('simOut.get(''%s'')', vname)); catch, val = []; end
        end
        if isempty(val) && evalin('base', sprintf('exist(''%s'', ''var'')', vname))
            val = evalin('base', vname);
        end
        if isempty(val), continue; end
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

function ok = s4par_cfg_matches(a, b)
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

function s4par_write_flex_angles_summary(resDir)
    mats = dir(fullfile(resDir, 'B0_*.mat'));
    if isempty(mats), return; end

    chainLabels = {'180','180','180','180','180','60','60','60','60','60','300','300','300','300','300'};
    ifaceLabels = {'I-0','I-1','I-2','I-3','I-4','I-0','I-1','I-2','I-3','I-4','I-0','I-1','I-2','I-3','I-4'};
    radLocs = [7.4090, 16.9108, 26.4125, 35.9143, 45.4160];

    txtLines = {};
    txtLines{end+1} = sprintf('=== Stage 4 15-Section Triaxial Relative Rotation Angles (deg) (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    csvRows = {};

    for im = 1:numel(mats)
        d = load(fullfile(resDir, mats(im).name));
        if ~isfield(d, 'flexAngles') || isempty(d.flexAngles) || ~isfield(d, 't') || ~isfield(d, 'cfg')
            continue;
        end
        cname = erase(mats(im).name, '.mat');
        t = d.t(:);
        iWin = s4par_steady_mask(t, d.cfg);
        tW = t(iWin);
        angDeg = d.flexAngles(iWin, :, :) * 180.0 / pi; % [nt, 3, 15]: [Rx_Torsion, Ry_VertBend, Rz_HorizBend]

        txtLines{end+1} = '';
        txtLines{end+1} = sprintf('--- %s (win=[%.1f, %.1f]s) ---', cname, tW(1), tW(end));
        txtLines{end+1} = sprintf('  %-4s %-4s %-7s | %8s %8s %8s | %8s %8s %8s', ...
            'Arm', 'Sec', 'r(m)', 'RxMaxDeg', 'RyMaxDeg', 'RzMaxDeg', 'RxRmsDeg', 'RyRmsDeg', 'RzRmsDeg');
        for ic = 1:15
            a = angDeg(:, :, ic);
            aMax = max(abs(a), [], 1);
            aRms = sqrt(mean(a.^2, 1));
            aMean = mean(a, 1);
            rPos = radLocs(mod(ic - 1, 5) + 1);
            txtLines{end+1} = sprintf('  %-4s %-4s %7.4f | %8.4f %8.4f %8.4f | %8.4f %8.4f %8.4f', ...
                chainLabels{ic}, ifaceLabels{ic}, rPos, aMax(1), aMax(2), aMax(3), aRms(1), aRms(2), aRms(3));
            csvRows(end+1, :) = {cname, ic, chainLabels{ic}, ifaceLabels{ic}, rPos, ...
                aMean(1), aMean(2), aMean(3), aMax(1), aMax(2), aMax(3), aRms(1), aRms(2), aRms(3)}; %#ok<AGROW>
        end
    end

    txtPath = fullfile(resDir, 's4_flex_angles_summary.txt');
    fid = fopen(txtPath, 'w');
    if fid ~= -1
        for i = 1:numel(txtLines), fprintf(fid, '%s\n', txtLines{i}); end
        fclose(fid);
    end
    if ~isempty(csvRows)
        T = cell2table(csvRows, 'VariableNames', { ...
            'Case','ConstraintIdx','ArmDeg','Interface','r_m', ...
            'RxMean_deg','RyMean_deg','RzMean_deg','RxAbsMax_deg','RyAbsMax_deg','RzAbsMax_deg', ...
            'RxRms_deg','RyRms_deg','RzRms_deg'});
        writetable(T, fullfile(resDir, 's4_flex_angles_summary.csv'));
    end
    fprintf('[FlexAngles DONE] 已生成 15 截面三轴转角汇总表: %s\n', txtPath);
end

function iWin = s4par_steady_mask(t, cfg)
    tEnd = t(end);
    switch lower(cfg.waveType)
        case {'nowave', 'nowavecic'}
            t0 = max(0.5 * tEnd, tEnd - 20.0);
        case 'regular'
            T = max(cfg.wavePeriod, 1.0);
            tSkip = max(cfg.rampTime + 2.0 * T, 0.65 * tEnd);
            if tEnd - tSkip < T, tSkip = max(cfg.rampTime, tEnd - 2.0 * T); end
            nCyc = max(1, floor((tEnd - tSkip) / T));
            t0 = tEnd - nCyc * T;
        case 'irregular'
            t0 = min(max(cfg.rampTime, 100.0), 0.4 * tEnd);
        otherwise
            t0 = 0.5 * tEnd;
    end
    iWin = t >= t0;
end
