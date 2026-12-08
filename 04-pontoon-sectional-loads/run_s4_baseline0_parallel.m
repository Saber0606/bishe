function varargout = run_s4_baseline0_parallel(nWorkers, tryAccel)
%% run_s4_baseline0_parallel.m
% 阶段 4 Phase B (Baseline 0 柔性铰全工况) 多核并行加速主控脚本 (Windows MATLAB R2025a / WEC-Sim v7.1.0)
%
% 提速策略 (针对多核 Windows 工作机 + 柔性铰 SModel_16body_s4.slx):
%   1) 独立沙盒 + 多进程 matlab -batch 并行调度 (无需 Parallel Computing Toolbox 授权):
%      - 将最长的 400 s 不规则波 B0_LC5_rated_JS 排在首位立即启动,
%        其余 9 个 60-120 s 工况分配至其他进程核并行求解, 消除长尾排队等待;
%      - 每个独立 MATLAB 子进程在 s4_par_work/<caseName>/ 顶层 base 工作区直接运行 wecSim,
%        彻底规避 wecSim.m 第 42 行 sim(...,'SrcWorkspace','parent') 在局部函数/parfeval 内触发的
%        "'body' 不在模型的源工作区中" 报错, 且只读共享 futi_16body.h5 与 mostData/, 互不抢占 output/ 与 slprj/;
%   2) 可选 Accelerator C-MEX 加速 (启动前在独立子进程中用 0.2s 探针测试, 失败则自动回退 'normal');
%   3) 自动复用 s4_cmp_results/Gimbal_LC2.mat (若存在且配置一致) 作为 B0_LC2_rated_reg, 并支持断点续跑;
%   4) 结束后自动调用 postprocess_s4_sectional_loads('s4_results') 并额外输出 15 截面三轴相对转角汇总表
%      s4_results/s4_flex_angles_summary.csv / .txt。
%
% 用法 (在工作目录 E:\S\科研\毕设\model\16\wecsim\ 运行):
%   >> run_s4_baseline0_parallel          % 默认 6 核并行 + normal 模式 (稳定、免 C-MEX 编译)
%   >> run_s4_baseline0_parallel(4)       % 指定 4 核独立进程并行 (normal 模式)
%   >> run_s4_baseline0_parallel(8)       % 32GB+ 内存可手动开 8 核或 10 核
%   >> run_s4_baseline0_parallel(4, true) % 若工作目录为纯英文路径且已配好编译器，可开启 accelerator 探针

%% ---------- 0. 子进程后处理回调入口 ----------
varargout = {};
if nargin >= 1 && (ischar(nWorkers) || isstring(nWorkers)) && strcmp(char(nWorkers), '__collect_and_save__')
    varargout{1} = s4par_collect_and_save(tryAccel);
    return;
end

%% ---------- 1. 参数与环境前置检查 ----------
if nargin < 1 || isempty(nWorkers)
    nCores = feature('numcores');
    nWorkers = min(6, max(2, nCores - 2));
end
if nargin < 2 || isempty(tryAccel)
    tryAccel = false; % 中文路径下 Simulink Accelerator C-MEX 编译易卡死，默认关闭；纯英文路径可显式传 true
end

rootDir = pwd;
scriptDir = fileparts(mfilename('fullpath'));
assert(isfile(fullfile(rootDir, 'futi_16body.h5')), '缺少 futi_16body.h5');
assert(isfile(fullfile(rootDir, 'SModel_16body_s4.slx')), '缺少 SModel_16body_s4.slx');
assert(isfile(fullfile(rootDir, 'w7.m')) || isfile(fullfile(rootDir, 'w7-assembly-data-16body.m')), ...
    '缺少 w7.m 或 w7-assembly-data-16body.m');
assert(isfile(fullfile(rootDir, 'wecSimInputFile_16body_s4.m')), '缺少 wecSimInputFile_16body_s4.m');
assert(isfile(fullfile(rootDir, 'postprocess_s4_sectional_loads.m')) || isfile(fullfile(scriptDir, 'postprocess_s4_sectional_loads.m')), ...
    '缺少 postprocess_s4_sectional_loads.m');
assert(isfolder(fullfile(rootDir, 'mostData')), '缺少 mostData/');

if ispc
    matlabExe = fullfile(matlabroot, 'bin', 'matlab.exe');
else
    matlabExe = fullfile(matlabroot, 'bin', 'matlab');
end
assert(isfile(matlabExe), '未找到 MATLAB 可执行文件: %s', matlabExe);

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
    cleanPath = s4par_build_clean_path(workRoot, scriptDir, rootDir);

    %% ---------- 3. 预探针检测 Accelerator 模式 (仅在显式开启 tryAccel=true 时运行) ----------
    simuModeUse = 'normal';
    if tryAccel
        if any(double(workRoot) > 127)
            fprintf('[WARN] 工作路径含非 ASCII 字符 (%s)，Simulink Accelerator 编译可能卡死或报错；如需取消可 Ctrl+C 后改传 tryAccel=false。\n', workRoot);
        end
        fprintf('[Probe] 正在独立子进程中用 0.2s 预测试 Simulink Accelerator 模式 (最多等待 120s)...\n');
        [okAccel, msgAccel] = s4par_probe_accelerator(rootDir, workRoot, queue(end).cfg, cleanPath, matlabExe);
        if okAccel
            simuModeUse = 'accelerator';
            fprintf('[PASS] Accelerator 模式可用 (%s)，后续并行工况默认启用。\n', msgAccel);
        else
            fprintf('[WARN] Accelerator 不可用 (%s)，自动回退 normal 模式并行。\n', msgAccel);
        end
    else
        fprintf('[Mode] 使用多核独立进程 normal 模式并行 (跳过 Accelerator 探针；基于实测 Gimbal_LC2 120s≈10min)。\n');
    end

    %% ---------- 4. 启动独立 MATLAB 多进程池并动态调度 ----------
    nPool = min(nWorkers, numel(pending));
    fprintf('[Pool] 启动 %d 路独立 MATLAB 后台进程并行求解 (共 %d 个待跑工况, 无需 PCT)...\n', ...
        nPool, numel(pending));

    tWall0 = tic;
    logLines = {};
    logLines{end+1} = sprintf('=== Stage 4 Baseline 0 Multi-Process Parallel Run (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    logLines{end+1} = sprintf('Workers=%d | DefaultSimuMode=%s | Pending=%d', nPool, simuModeUse, numel(pending));

    activeProcs = containers.Map('KeyType', 'double', 'ValueType', 'any'); % 仅用于 Ctrl+C 时清理仍在运行的子进程
    cleanupGuard = onCleanup(@() s4par_kill_all_children(activeProcs));

    active = struct('name', {}, 'sandboxDir', {}, 'proc', {}, 'pid', {}, 'slotKey', {}, 'tStart', {});
    nextIdx = 1;
    doneCnt = 0;
    nFail = 0;
    lastBeat = tic;

    while nextIdx <= numel(pending) || ~isempty(active)
        % 补满空闲核
        while numel(active) < nPool && nextIdx <= numel(pending)
            slotKey = nextIdx;
            item = pending(nextIdx);
            nextIdx = nextIdx + 1;

            sandboxDir = s4par_prepare_sandbox(rootDir, resDir, workRoot, item, simuModeUse, cleanPath, false);
            [procObj, pidVal] = s4par_launch_matlab_worker(matlabExe, sandboxDir);
            if ispc && ~isempty(procObj)
                activeProcs(slotKey) = struct('proc', procObj, 'sandboxDir', sandboxDir);
            end

            job = struct('name', item.name, 'sandboxDir', sandboxDir, ...
                'proc', procObj, 'pid', pidVal, 'slotKey', slotKey, 'tStart', tic);
            active(end+1) = job; %#ok<AGROW>
            fprintf('[Started %2d/%2d] %-20s (end=%.0fs, mode=%s, active=%d/%d)\n', ...
                nextIdx - 1, numel(pending), item.name, item.cfg.endTime, simuModeUse, numel(active), nPool);

            if numel(active) < nPool && nextIdx <= numel(pending)
                pause(2.5); % 错开 MATLAB 冷启动瞬时磁盘/授权峰值
            end
        end

        pause(2.0);

        % 轮询已完成子进程
        anyFinished = false;
        for ia = numel(active):-1:1
            job = active(ia);
            finished = s4par_is_process_done(job.proc, job.pid, job.sandboxDir);
            if ~finished
                continue;
            end
            anyFinished = true;

            doneCnt = doneCnt + 1;
            resFile = fullfile(job.sandboxDir, 'worker_result.mat');
            % 等待文件句柄刷盘完成 (最多 1.5s)
            for iw = 1:15
                if isfile(resFile)
                    break;
                end
                pause(0.1);
            end

            if isfile(resFile)
                r = load(resFile);
                if isfield(r, 's4w_ok') && r.s4w_ok && isfield(r, 's4w_outInfo')
                    oi = r.s4w_outInfo;
                    msg = sprintf('[Done %2d/%2d | Wall %.1f min] %-20s | mode=%-11s | elapsed=%.1fs | C16max=%.1e | maxAng=%.4f deg', ...
                        doneCnt, numel(pending), toc(tWall0)/60, oi.caseName, oi.usedMode, ...
                        oi.elapsedSec, oi.c16Max, oi.maxAngleDeg);
                    fprintf('%s\n', msg);
                    logLines{end+1} = msg; %#ok<SAGROW>
                    s4par_remove_sandbox(job.sandboxDir);
                else
                    nFail = nFail + 1;
                    errText = '';
                    if isfield(r, 's4w_errMsg'), errText = r.s4w_errMsg; end
                    if isempty(errText), errText = s4par_read_any_log_tail(job.sandboxDir); end
                    msg = sprintf('[FAIL %2d/%2d] %-20s | %s (日志保留于 %s)', ...
                        doneCnt, numel(pending), job.name, errText, job.sandboxDir);
                    fprintf(2, '%s\n', msg);
                    logLines{end+1} = msg; %#ok<SAGROW>
                end
            else
                nFail = nFail + 1;
                tailMsg = s4par_read_any_log_tail(job.sandboxDir);
                msg = sprintf('[FAIL %2d/%2d] %-20s | 未生成 worker_result.mat (%s) (日志保留于 %s)', ...
                    doneCnt, numel(pending), job.name, tailMsg, job.sandboxDir);
                fprintf(2, '%s\n', msg);
                logLines{end+1} = msg; %#ok<SAGROW>
            end

            if ispc && isKey(activeProcs, job.slotKey)
                try, remove(activeProcs, job.slotKey); catch, end
            end
            active(ia) = [];
        end

        if ~isempty(active) && (anyFinished || toc(lastBeat) >= 15.0)
            lastBeat = tic;
            statParts = cell(1, numel(active));
            for ia = 1:numel(active)
                j = active(ia);
                tailStr = s4par_get_worker_live_line(j.sandboxDir);
                statParts{ia} = sprintf('%s(%.1fm:%s)', j.name, toc(j.tStart)/60, tailStr);
            end
            fprintf('[Heartbeat | Wall %.1f min | Done %d/%d] %s\n', ...
                toc(tWall0)/60, doneCnt, numel(pending), strjoin(statParts, ' | '));
        end
    end

    clear cleanupGuard;
    fprintf('\n[Parallel Batch Finished] 总墙钟耗时 %.2f 分钟 | 成功 %d / 失败 %d\n', ...
        toc(tWall0)/60, numel(pending) - nFail, nFail);

    fidL = fopen(fullfile(resDir, 's4_parallel_run_log.txt'), 'w');
    if fidL ~= -1
        for i = 1:numel(logLines), fprintf(fidL, '%s\n', logLines{i}); end
        fclose(fidL);
    end
end

%% ---------- 5. 自动后处理：15 截面内力应力 + 15 截面三轴相对转角 ----------
matsB0 = dir(fullfile(resDir, 'B0_*.mat'));
if ~isempty(matsB0)
    postprocess_s4_sectional_loads(resDir);
    s4par_write_flex_angles_summary(resDir);
else
    fprintf(2, '[WARN] %s 中无有效的 B0_*.mat 结果，跳过后处理。\n', resDir);
end
end

%% ==================== 子进程准备与启动 ====================
function cleanPath = s4par_build_clean_path(workRoot, scriptDir, rootDir)
    parts = strsplit(path, pathsep);
    keep = true(size(parts));
    try
        workRootNorm = char(java.io.File(workRoot).getCanonicalPath());
    catch
        workRootNorm = workRoot;
    end
    for i = 1:numel(parts)
        p = parts{i};
        if isempty(p)
            keep(i) = false;
            continue;
        end
        if startsWith(lower(p), lower(workRoot)) || startsWith(lower(p), lower(workRootNorm))
            keep(i) = false;
        end
    end
    parts = parts(keep);
    % 确保脚本所在目录和 rootDir 在路径末尾 (避免覆盖 WEC-Sim 内置文件，sandboxDir 作为 pwd 仍具有最高优先级)
    extra = {scriptDir, rootDir};
    for j = 1:numel(extra)
        if ~isempty(extra{j}) && isfolder(extra{j}) && ~any(strcmpi(parts, extra{j}))
            parts = [parts, extra(j)]; %#ok<AGROW>
        end
    end
    cleanPath = strjoin(parts, pathsep);
end

function sandboxDir = s4par_prepare_sandbox(rootDir, resDir, workRoot, item, simuMode, cleanPath, isProbe)
    caseName = item.name;
    sandboxDir = fullfile(workRoot, caseName);
    s4par_remove_sandbox(sandboxDir);
    mkdir(sandboxDir);

    copyfile(fullfile(rootDir, 'wecSimInputFile_16body_s4.m'), fullfile(sandboxDir, 'wecSimInputFile.m'));
    copyfile(fullfile(rootDir, 'SModel_16body_s4.slx'), fullfile(sandboxDir, 'SModel_16body_s4.slx'));
    if isfile(fullfile(rootDir, 'w7.m'))
        copyfile(fullfile(rootDir, 'w7.m'), fullfile(sandboxDir, 'w7.m'));
    end
    if isfile(fullfile(rootDir, 'w7-assembly-data-16body.m'))
        copyfile(fullfile(rootDir, 'w7-assembly-data-16body.m'), fullfile(sandboxDir, 'w7-assembly-data-16body.m'));
    end

    cfg = item.cfg;
    cfg.simuMode      = simuMode;
    cfg.h5File        = fullfile(rootDir, 'futi_16body.h5');
    cfg.mostDataDir   = fullfile(rootDir, 'mostData');
    cfg.aeroLoadsName = fullfile(rootDir, item.cfg.aeroLoadsName);
    save(fullfile(sandboxDir, 's4_case_cfg.mat'), 'cfg');

    itemOrigCfg = item.cfg;
    save(fullfile(sandboxDir, 's4_worker_meta.mat'), ...
        'caseName', 'rootDir', 'resDir', 'cleanPath', 'isProbe', 'itemOrigCfg');

    s4par_write_worker_entry_script(sandboxDir);
end

function s4par_write_worker_entry_script(sandboxDir)
    entryPath = fullfile(sandboxDir, 's4_worker_entry.m');
    fid = fopen(entryPath, 'w', 'n', 'UTF-8');
    assert(fid ~= -1, '无法创建 worker 脚本: %s', entryPath);
    lines = {
        '%% Auto-generated top-level worker script (runs directly in base workspace)'
        'try, s4w_pid = feature(''getpid''); save(''s4_worker_pid.mat'', ''s4w_pid''); catch, end'
        'diary(''worker.log'');'
        'fprintf(''[WorkerBoot] MATLAB started in %s\n'', pwd);'
        's4w_ok = false;'
        's4w_errMsg = '''';'
        's4w_errReport = '''';'
        's4w_usedMode = ''normal'';'
        's4w_elapsed = 0;'
        'try'
        '    s4w_meta = load(''s4_worker_meta.mat'');'
        '    if isfield(s4w_meta, ''cleanPath'') && ~isempty(s4w_meta.cleanPath)'
        '        path(s4w_meta.cleanPath);'
        '        rehash;'
        '    end'
        '    s4w_cfg0 = load(''s4_case_cfg.mat'', ''cfg'');'
        '    s4w_usedMode = s4w_cfg0.cfg.simuMode;'
        '    s4w_tStart = datetime(''now'');'
        '    save(''s4_worker_tstart.mat'', ''s4w_tStart'');'
        '    try'
        '        clearvars;'
        '        wecSim;'
        '    catch s4w_ME'
        '        s4w_cfg1 = load(''s4_case_cfg.mat'', ''cfg'');'
        '        s4w_meta1 = load(''s4_worker_meta.mat'');'
        '        if ~s4w_meta1.isProbe && strcmpi(s4w_cfg1.cfg.simuMode, ''accelerator'')'
        '            fprintf(''[Worker %s] Accelerator 失败 (%s)，自动回退 normal 重跑...\n'', ...'
        '                s4w_meta1.caseName, s4w_ME.message);'
        '            try, bdclose(''all''); catch, end'
        '            cfg = s4w_cfg1.cfg;'
        '            cfg.simuMode = ''normal'';'
        '            save(''s4_case_cfg.mat'', ''cfg'');'
        '            s4w_tStart = datetime(''now'');'
        '            save(''s4_worker_tstart.mat'', ''s4w_tStart'');'
        '            clearvars;'
        '            wecSim;'
        '        else'
        '            rethrow(s4w_ME);'
        '        end'
        '    end'
        '    s4w_tEnd = datetime(''now'');'
        '    s4w_ts = load(''s4_worker_tstart.mat'', ''s4w_tStart'');'
        '    s4w_elapsed = seconds(s4w_tEnd - s4w_ts.s4w_tStart);'
        '    s4w_meta = load(''s4_worker_meta.mat'');'
        '    s4w_cfgNow = load(''s4_case_cfg.mat'', ''cfg'');'
        '    s4w_usedMode = s4w_cfgNow.cfg.simuMode;'
        '    if s4w_meta.isProbe'
        '        s4w_outInfo = struct(''caseName'', ''_probe_accel'', ''usedMode'', s4w_usedMode, ...'
        '            ''elapsedSec'', s4w_elapsed, ''c16Max'', 0, ''maxAngleDeg'', 0);'
        '    else'
        '        s4w_info = struct(''elapsed'', s4w_elapsed, ''usedMode'', s4w_usedMode);'
        '        s4w_outInfo = run_s4_baseline0_parallel(''__collect_and_save__'', s4w_info);'
        '    end'
        '    try, bdclose(''all''); catch, end'
        '    s4w_ok = true;'
        '    save(''worker_result.mat'', ''s4w_ok'', ''s4w_usedMode'', ''s4w_elapsed'', ''s4w_outInfo'');'
        'catch s4w_ME_outer'
        '    s4w_ok = false;'
        '    s4w_usedMode = ''normal'';'
        '    s4w_elapsed = 0;'
        '    try, s4w_cf = load(''s4_case_cfg.mat'', ''cfg''); s4w_usedMode = s4w_cf.cfg.simuMode; catch, end'
        '    try, s4w_ts = load(''s4_worker_tstart.mat'', ''s4w_tStart''); s4w_elapsed = seconds(datetime(''now'') - s4w_ts.s4w_tStart); catch, end'
        '    s4w_errMsg = regexprep(s4w_ME_outer.message, ''<[^>]+>'', '''');'
        '    s4w_errReport = getReport(s4w_ME_outer, ''extended'', ''hyperlinks'', ''off'');'
        '    fprintf(2, ''%s\n'', s4w_errReport);'
        '    try, bdclose(''all''); catch, end'
        '    save(''worker_result.mat'', ''s4w_ok'', ''s4w_errMsg'', ''s4w_errReport'', ''s4w_usedMode'', ''s4w_elapsed'');'
        'end'
        'diary off;'
    };
    for i = 1:numel(lines)
        fprintf(fid, '%s\n', lines{i});
    end
    fclose(fid);
end

function [procObj, pidVal] = s4par_launch_matlab_worker(matlabExe, sandboxDir)
    pidVal = -1;
    if ispc
        cmdPath = fullfile(sandboxDir, 'run_worker.cmd');
        fid = fopen(cmdPath, 'w');
        assert(fid ~= -1, '无法创建启动脚本: %s', cmdPath);
        fprintf(fid, '@echo off\r\n');
        fprintf(fid, '"%s" -wait -noFigureWindows -logfile "worker_cli.log" -batch "s4_worker_entry" < nul > "worker_stdout.log" 2>&1\r\n', matlabExe);
        fclose(fid);

        cmdExe = fullfile(getenv('SystemRoot'), 'System32', 'cmd.exe');
        if ~isfile(cmdExe)
            cmdExe = 'cmd.exe';
        end
        psi = System.Diagnostics.ProcessStartInfo();
        psi.FileName = cmdExe;
        psi.Arguments = '/c run_worker.cmd';
        psi.WorkingDirectory = sandboxDir;
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        procObj = System.Diagnostics.Process.Start(psi);
        try, pidVal = procObj.Id; catch, end
    else
        procObj = [];
        pidFile = fullfile(sandboxDir, 'worker.pid');
        cmd = sprintf('cd "%s" && "%s" -batch "s4_worker_entry" < /dev/null > worker_stdout.log 2>&1 & echo $! > "%s"', ...
            sandboxDir, matlabExe, pidFile);
        system(cmd);
        if isfile(pidFile)
            pidVal = str2double(strtrim(fileread(pidFile)));
        end
    end
end

function tf = s4par_is_process_done(procObj, pidVal, sandboxDir)
    if ispc && ~isempty(procObj)
        try, procObj.Refresh(); catch, end
        tf = logical(procObj.HasExited);
    else
        if isnan(pidVal) || pidVal <= 0
            tf = isfile(fullfile(sandboxDir, 'worker_result.mat'));
        else
            [st, ~] = system(sprintf('kill -0 %d >/dev/null 2>&1', pidVal));
            tf = (st ~= 0);
        end
    end
end

function s4par_kill_one_proc(p, sandboxDir)
    if ~ispc
        return;
    end
    if nargin >= 2 && ~isempty(sandboxDir)
        pidMat = fullfile(sandboxDir, 's4_worker_pid.mat');
        if isfile(pidMat)
            try
                w = load(pidMat, 's4w_pid');
                if isfield(w, 's4w_pid') && ~isempty(w.s4w_pid)
                    system(sprintf('taskkill /F /PID %d >nul 2>&1', double(w.s4w_pid)));
                end
            catch
            end
        end
    end
    if isempty(p)
        return;
    end
    try
        p.Refresh();
        if ~p.HasExited
            try
                pid = double(p.Id);
                system(sprintf('taskkill /T /F /PID %d >nul 2>&1', pid));
            catch
            end
            try
                p.Refresh();
                if ~p.HasExited, p.Kill(); end
            catch
            end
        end
    catch
    end
end

function s4par_kill_all_children(activeProcs)
    if ~ispc || isempty(activeProcs)
        return;
    end
    try
        vals = values(activeProcs);
        for i = 1:numel(vals)
            v = vals{i};
            if isstruct(v)
                s4par_kill_one_proc(v.proc, v.sandboxDir);
            else
                s4par_kill_one_proc(v, '');
            end
        end
    catch
    end
end

function line = s4par_get_worker_live_line(sandboxDir)
    cands = {'worker.log', 'worker_cli.log', 'worker_stdout.log'};
    for i = 1:numel(cands)
        fp = fullfile(sandboxDir, cands{i});
        if isfile(fp)
            txt = strtrim(fileread(fp));
            if ~isempty(txt)
                ls = splitlines(txt);
                ls = ls(~cellfun(@isempty, strtrim(ls)));
                if ~isempty(ls)
                    s = char(strtrim(ls{end}));
                    if numel(s) > 48
                        s = [s(1:45) '...'];
                    end
                    line = s;
                    return;
                end
            end
        end
    end
    line = '启动中';
end

function tail = s4par_read_any_log_tail(sandboxDir)
    cands = {'worker.log', 'worker_cli.log', 'worker_stdout.log'};
    for i = 1:numel(cands)
        t = s4par_read_log_tail(fullfile(sandboxDir, cands{i}));
        if ~strcmp(t, '无日志输出')
            tail = t;
            return;
        end
    end
    tail = '无日志输出';
end

function outInfo = s4par_collect_and_save(runInfo)
    meta = load('s4_worker_meta.mat');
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

    cfgSaved = meta.itemOrigCfg;
    cfgSaved.simuMode = runInfo.usedMode;

    res = struct();
    res.caseName         = meta.caseName;
    res.cfg              = cfgSaved;
    res.elapsedSec       = runInfo.elapsed;
    res.t                = t;
    res.pos1             = output.bodies(1).position;
    res.constraintForces = conForces;
    res.mooringForces    = moorForces;
    res.towerBaseLoad    = output.windTurbine(1).towerBaseLoad;
    res.turbinePower     = output.windTurbine(1).turbinePower;
    res.flexAngles       = flexAngles;

    tmpMat = fullfile(meta.resDir, sprintf('%s_tmp_%d.mat', meta.caseName, randi(99999999)));
    dstMat = fullfile(meta.resDir, [meta.caseName '.mat']);
    save(tmpMat, '-struct', 'res');
    movefile(tmpMat, dstMat, 'f');

    maxAngDeg = 0;
    if ~isempty(flexAngles)
        maxAngDeg = max(abs(flexAngles), [], 'all') * 180 / pi;
    end
    outInfo = struct('caseName', meta.caseName, 'usedMode', runInfo.usedMode, ...
        'elapsedSec', runInfo.elapsed, ...
        'c16Max', max(abs(conForces(:, :, 16)), [], 'all'), ...
        'maxAngleDeg', maxAngDeg);
end

function [ok, msg] = s4par_probe_accelerator(rootDir, workRoot, refCfg, cleanPath, matlabExe)
    probeItem = struct('name', '_probe_accel', 'cfg', refCfg, 'phase', 'probe');
    probeItem.cfg.endTime  = 0.2;
    probeItem.cfg.rampTime = 0.0;
    probeItem.cfg.dt       = 0.0005;

    probeDir = s4par_prepare_sandbox(rootDir, fullfile(rootDir, 's4_results'), ...
        workRoot, probeItem, 'accelerator', cleanPath, true);
    [procObj, pidVal] = s4par_launch_matlab_worker(matlabExe, probeDir);
    probeGuard = onCleanup(@() s4par_kill_one_proc(procObj, probeDir));

    t0 = tic;
    lastPrint = tic;
    timeoutSec = 120;
    while ~s4par_is_process_done(procObj, pidVal, probeDir)
        if toc(t0) > timeoutSec
            s4par_kill_one_proc(procObj, probeDir);
            s4par_remove_sandbox(probeDir);
            ok = false;
            msg = sprintf('Accelerator 预测试超时 (>%ds)', timeoutSec);
            return;
        end
        if toc(lastPrint) >= 10.0
            lastPrint = tic;
            fprintf('[Probe %.0fs] %s\n', toc(t0), s4par_get_worker_live_line(probeDir));
        end
        pause(1.0);
    end
    clear probeGuard;

    resFile = fullfile(probeDir, 'worker_result.mat');
    for iw = 1:15
        if isfile(resFile), break; end
        pause(0.1);
    end

    if isfile(resFile)
        r = load(resFile);
        if isfield(r, 's4w_ok') && r.s4w_ok
            ok = true;
            msg = sprintf('0.2s 预测试通过 (%.1fs)', r.s4w_elapsed);
        else
            ok = false;
            if isfield(r, 's4w_errMsg') && ~isempty(r.s4w_errMsg)
                msg = r.s4w_errMsg;
            else
                msg = s4par_read_any_log_tail(probeDir);
            end
        end
    else
        ok = false;
        msg = s4par_read_any_log_tail(probeDir);
    end
    s4par_remove_sandbox(probeDir);
end

function s4par_remove_sandbox(sandboxDir)
    if ~isfolder(sandboxDir)
        return;
    end
    % 若当前会话误将沙盒 temp/ 加入过路径，先静默移除再删目录
    parts = strsplit(path, pathsep);
    for i = 1:numel(parts)
        if ~isempty(parts{i}) && startsWith(lower(parts{i}), lower(sandboxDir))
            try, rmpath(parts{i}); catch, end
        end
    end
    try, rmdir(sandboxDir, 's'); catch, end
end

function tail = s4par_read_log_tail(logPath)
    tail = '无日志输出';
    if ~isfile(logPath)
        return;
    end
    txt = strtrim(fileread(logPath));
    if isempty(txt)
        return;
    end
    lines = splitlines(txt);
    lines = lines(~cellfun(@isempty, strtrim(lines)));
    if isempty(lines)
        return;
    end
    k0 = max(1, numel(lines) - 2);
    tail = strjoin(lines(k0:end), ' | ');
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
        if strcmp(sensList{k, 1}, 'B0_S_hingeZeta0')
            c.dt = 0.0002; % 无结构阻尼 1.00 Hz 模态下 dt=0.0005 s 会在 100.9s 发散，锁定 0.0002 s
        end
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
