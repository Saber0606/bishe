function patch_h5_capped_hydrostatics(h5Path, ah1Dir)
%% patch_h5_capped_hydrostatics.m
% 将 16 个“补齐水下切口端盖单算”的 AQWA .AH1 静水参数替换写入 futi_16body.h5，
% 仅更新各体 /properties/disp_vol、/properties/cb 与 /hydro_coeffs/linear_restoring_stiffness，
% 保留原有 16 体耦合附加质量 A、辐射阻尼 B、波浪激励力 F_exc 及 IRF 不变。
%
% 用法 (在工作目录 E:\S\科研\毕设\model\16\wecsim\ 运行):
%   >> patch_h5_capped_hydrostatics
% 或显式指定路径:
%   >> patch_h5_capped_hydrostatics('futi_16body.h5', 'AH1')

    here = fileparts(mfilename('fullpath'));

    %% 1. 自动定位 futi_16body.h5 与 16 个 cap_body*.AH1 目录
    if nargin < 1 || isempty(h5Path)
        h5Cands = { ...
            fullfile(pwd, 'futi_16body.h5'), ...
            fullfile(here, 'futi_16body.h5'), ...
            fullfile(pwd, '..', 'wecsim', 'futi_16body.h5'), ...
            'E:\S\科研\毕设\model\16\wecsim\futi_16body.h5'};
        h5Path = '';
        for k = 1:numel(h5Cands)
            if isfile(h5Cands{k})
                h5Path = h5Cands{k};
                break;
            end
        end
        assert(~isempty(h5Path), '未找到 futi_16body.h5，请显式传入路径: patch_h5_capped_hydrostatics(h5Path, ah1Dir)');
    else
        assert(isfile(h5Path), '指定的 .h5 文件不存在: %s', h5Path);
    end

    if nargin < 2 || isempty(ah1Dir)
        dirCands = { ...
            fullfile(pwd, 'AH1'), ...
            fullfile(pwd, 'result_16'), ...
            fullfile(here, 'AH1'), ...
            fullfile(fileparts(pwd), 'result_16'), ...
            'E:\S\科研\毕设\model\16\hydrostatic-cap-check\hydrostatic-cap-check\dat', ...
            'E:\S\科研\毕设\model\16\wecsim\result_16'};
        ah1Dir = '';
        for k = 1:numel(dirCands)
            if isfolder(dirCands{k}) && has_all_16_ah1(dirCands{k})
                ah1Dir = dirCands{k};
                break;
            end
        end
        assert(~isempty(ah1Dir), '未找到包含全部 16 个 cap_body01..16*.AH1 的目录，请显式传入 ah1Dir');
    else
        assert(isfolder(ah1Dir) && has_all_16_ah1(ah1Dir), '目录中缺少全部 16 个 cap_body*.AH1: %s', ah1Dir);
    end

    fprintf('[Target H5] %s\n', h5Path);
    fprintf('[Source AH1] %s\n', ah1Dir);

    %% 2. 首次运行前自动备份原版 open-16 .h5 (若已有备份则不覆盖)
    [h5Dir, h5Name, h5Ext] = fileparts(h5Path);
    bakPath = fullfile(h5Dir, [h5Name '_open16_backup' h5Ext]);
    if ~isfile(bakPath)
        copyfile(h5Path, bakPath);
        fprintf('[Backup] 已备份原版 .h5 -> %s\n', bakPath);
    else
        fprintf('[Backup] 已存在原版备份 (保留不覆盖): %s\n', bakPath);
    end

    %% 3. 解析全部 16 个补盖 .AH1
    bodyNames = {'CEN','180_S1','180_S2','180_S3','180_S4','180_COL', ...
                 '60_S1','60_S2','60_S3','60_S4','60_COL', ...
                 '300_S1','300_S2','300_S3','300_S4','300_COL'};
    capped = repmat(struct('file','', 'cog',zeros(1,3), 'cob',zeros(1,3), 'disp',0.0, 'K',zeros(6,6)), 16, 1);
    for b = 1:16
        hits = dir(fullfile(ah1Dir, sprintf('cap_body%02d_*.AH1', b)));
        if isempty(hits)
            hits = dir(fullfile(ah1Dir, sprintf('cap_body%02d_*.ah1', b)));
        end
        assert(numel(hits) == 1, 'Body %d 的 AH1 文件数异常 (%d): %s', b, numel(hits), ah1Dir);
        fp = fullfile(hits(1).folder, hits(1).name);
        capped(b) = parse_single_ah1(fp);
    end

    %% 4. 读取 .h5 参数并执行写前对齐/方向自检
    rho = double(h5read(h5Path, '/simulation_parameters/rho')); rho = rho(1);
    g   = double(h5read(h5Path, '/simulation_parameters/g'));   g   = g(1);
    rg  = rho * g;
    fprintf('[H5 Params] rho = %.2f kg/m^3, g = %.4f m/s^2, rho*g = %.4f\n', rho, g, rg);

    oldRec   = repmat(struct('disp',0.0, 'cb',zeros(3,1), 'K',zeros(6,6)), 16, 1);
    oldKCell = cell(16, 1);
    maxRow6  = 0.0;
    maxCol6  = 0.0;
    for b = 1:16
        cgDs   = sprintf('/body%d/properties/cg', b);
        cbDs   = sprintf('/body%d/properties/cb', b);
        dispDs = sprintf('/body%d/properties/disp_vol', b);
        kDs    = sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b);

        oldCg   = h5read(h5Path, cgDs);
        oldCb   = h5read(h5Path, cbDs);
        oldDisp = h5read(h5Path, dispDs);
        oldK    = h5read(h5Path, kDs);

        cgDiff = max(abs(double(oldCg(:)) - capped(b).cog(:)));
        assert(cgDiff <= 1e-3, 'Body %d 重心不匹配 (max diff = %.4g m)，终止写入', b, cgDiff);
        assert(isequal(size(oldK), [6 6]), 'Body %d linear_restoring_stiffness 维度不是 [6 6]', b);

        oldKCell{b} = double(oldK);
        maxRow6 = max(maxRow6, max(abs(oldKCell{b}(6, :))));
        maxCol6 = max(maxCol6, max(abs(oldKCell{b}(:, 6))));

        oldRec(b).disp = double(oldDisp(1));
        oldRec(b).cb   = double(oldCb(:));
    end

    k6Raw = oldKCell{6} * rg;
    if maxCol6 < 1e-8 && maxRow6 > 1e-3
        % BEMIO writeBEMIOH5 写入 hydro.Khs(:,:,i)'，MATLAB h5read 直接读出为转置 K.' (第6列全0、第6行含K46/K56)
        storeTransposed = true;
        assert(k6Raw(6, 4) < -1e6 && abs(k6Raw(4, 6)) < 1e-3 && capped(6).K(4, 6) < -1e6, ...
            'Body 6 转置矩阵方向复核失败: K_h5(6,4)=%.3e, K_h5(4,6)=%.3e', k6Raw(6, 4), k6Raw(4, 6));
        fprintf('[H5 Orientation] 检测到 BEMIO 转置存储 (K_h5 = K.'', 第6列=0, Body6 K_h5(6,4)=%.3e)\n', k6Raw(6, 4));
    elseif maxRow6 < 1e-8 && maxCol6 > 1e-3
        storeTransposed = false;
        assert(k6Raw(4, 6) < -1e6 && abs(k6Raw(6, 4)) < 1e-3 && capped(6).K(4, 6) < -1e6, ...
            'Body 6 正序矩阵方向复核失败: K_h5(4,6)=%.3e, K_h5(6,4)=%.3e', k6Raw(4, 6), k6Raw(6, 4));
        fprintf('[H5 Orientation] 检测到正序存储 (K_h5 = K, 第6行=0, Body6 K_h5(4,6)=%.3e)\n', k6Raw(4, 6));
    else
        error('未能识别 .h5 刚度矩阵存储方向 (maxRow6=%.3e, maxCol6=%.3e)', maxRow6, maxCol6);
    end

    for b = 1:16
        if storeTransposed
            oldRec(b).K = oldKCell{b}.' * rg;
        else
            oldRec(b).K = oldKCell{b} * rg;
        end
    end

    %% 5. 覆盖写入 16 个体的静水属性 (保持精确维度、数据类型与 BEMIO 存储方向)
    for b = 1:16
        cbDs   = sprintf('/body%d/properties/cb', b);
        dispDs = sprintf('/body%d/properties/disp_vol', b);
        kDs    = sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b);

        oldCb   = h5read(h5Path, cbDs);
        oldDisp = h5read(h5Path, dispDs);
        oldK    = h5read(h5Path, kDs);

        kWrite = capped(b).K / rg;
        if storeTransposed
            kWrite = kWrite.';
        end

        newDisp = cast(reshape(double(capped(b).disp), size(oldDisp)), 'like', oldDisp);
        newCb   = cast(reshape(double(capped(b).cob),  size(oldCb)),   'like', oldCb);
        newK    = cast(reshape(double(kWrite),         size(oldK)),    'like', oldK);

        h5write(h5Path, dispDs, newDisp);
        h5write(h5Path, cbDs,   newCb);
        h5write(h5Path, kDs,    newK);
    end

    %% 6. 写后回读校验并打印替换前后对比表
    fprintf('\n%-4s %-8s | %8s -> %8s | %10s -> %10s | %10s -> %10s\n', ...
        'Body', 'Name', 'DISP_old', 'DISP_new', 'K33_old', 'K33_new', 'K44_old', 'K44_new');
    fprintf('%s\n', repmat('-', 1, 86));

    dispSumNew = 0.0;
    k33SumNew  = 0.0;
    pontoonIdx = [2:5, 7:10, 12:15];
    maxPontoonK33 = 0.0;
    maxPontoonKrot = 0.0;

    for b = 1:16
        dNow    = double(h5read(h5Path, sprintf('/body%d/properties/disp_vol', b))); dNow = dNow(1);
        cbNow   = double(h5read(h5Path, sprintf('/body%d/properties/cb', b)));
        kNowRaw = double(h5read(h5Path, sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b))) * rg;
        if storeTransposed
            kNow = kNowRaw.';
        else
            kNow = kNowRaw;
        end

        assert(abs(dNow - capped(b).disp) <= 1e-8, 'Body %d disp_vol 写后回读偏差', b);
        assert(max(abs(cbNow(:) - capped(b).cob(:))) <= 1e-8, 'Body %d cb 写后回读偏差', b);
        assert(max(abs(kNow(:) - capped(b).K(:))) <= 1e-5 * max(1, max(abs(capped(b).K(:)))), ...
            'Body %d linear_restoring_stiffness 写后回读偏差', b);

        dispSumNew = dispSumNew + dNow;
        k33SumNew  = k33SumNew  + kNow(3, 3);
        if ismember(b, pontoonIdx)
            maxPontoonK33  = max(maxPontoonK33,  abs(kNow(3, 3)));
            maxPontoonKrot = max(maxPontoonKrot, max(abs(kNow(4, 4)), abs(kNow(5, 5))));
        end

        fprintf('%4d %-8s | %8.2f -> %8.2f | %10.2e -> %10.2e | %10.2e -> %10.2e\n', ...
            b, bodyNames{b}, oldRec(b).disp, dNow, oldRec(b).K(3,3), kNow(3,3), oldRec(b).K(4,4), kNow(4,4));
    end

    fprintf('%s\n', repmat('-', 1, 86));
    fprintf('[Verify] Σ DISP = %.2f m^3 (单体基准 20157.80, 偏差 %+.4f%%)\n', ...
        dispSumNew, (dispSumNew / 20157.80 - 1) * 100);
    fprintf('[Verify] Σ K33  = %.6e N/m (单体基准 4.460270e6, 偏差 %+.4f%%)\n', ...
        k33SumNew, (k33SumNew / 4.460270e6 - 1) * 100);
    fprintf('[Verify] 12 全浸浮筒段最大残差: |K33|max = %.3f N/m, |K44/K55|max = %.2e N*m/rad\n', ...
        maxPontoonK33, maxPontoonKrot);

    assert(abs(dispSumNew - 20157.80) / 20157.80 < 0.001, '总排水量校验超出 0.1%%');
    assert(abs(k33SumNew - 4.46027e6) / 4.46027e6 < 0.001, '总 K33 校验超出 0.1%%');
    assert(maxPontoonK33 < 2.0 && maxPontoonKrot < 5e4, '全浸浮筒段静水刚度未成功归零量级');

    %% 7. 重跑阶段 4 前防误跳提醒
    fprintf('\n[DONE] futi_16body.h5 静水属性已更新为补盖封闭精确值！\n');
    if isfolder(fullfile(pwd, 's4_results')) && ~isempty(dir(fullfile(pwd, 's4_results', 'B0_*.mat')))
        fprintf(2, '[WARN] 检测到当前目录 s4_results/ 内仍有旧 B0_*.mat：重跑前请先将其改名备份 (如 s4_results_open16)，否则会全部缓存跳过！\n');
    end
    if isfile(fullfile(pwd, 's4_cmp_results', 'Gimbal_LC2.mat'))
        fprintf(2, '[WARN] 检测到 s4_cmp_results/Gimbal_LC2.mat 仍存在：请先改名为 Gimbal_LC2_open16.mat，否则 B0_LC2_rated_reg 会被旧缓存复用！\n');
    end
end

function tf = has_all_16_ah1(d)
    tf = true;
    for b = 1:16
        hits = dir(fullfile(d, sprintf('cap_body%02d_*.AH1', b)));
        if isempty(hits)
            hits = dir(fullfile(d, sprintf('cap_body%02d_*.ah1', b)));
        end
        if numel(hits) ~= 1
            tf = false;
            return;
        end
    end
end

function s = parse_single_ah1(fp)
    fid = fopen(fp, 'r');
    assert(fid ~= -1, '无法打开 AH1 文件: %s', fp);
    cleaner = onCleanup(@() fclose(fid));
    lines = {};
    while ~feof(fid)
        ln = fgetl(fid);
        if ischar(ln)
            lines{end+1} = ln; %#ok<AGROW>
        end
    end
    clear cleaner;

    iCog  = find_ah1_sec(lines, 'COG', fp);
    iCob  = find_ah1_sec(lines, 'COB', fp);
    iDisp = find_ah1_sec(lines, 'DISPLACEMENT', fp);
    iHyd  = find_ah1_sec(lines, 'HYDSTIFFNESS', fp);

    tCog = sscanf(lines{iCog + 1}, '%f');
    assert(numel(tCog) >= 4 && tCog(1) == 1, 'COG 解析失败: %s', fp);
    tCob = sscanf(lines{iCob + 1}, '%f');
    assert(numel(tCob) >= 4 && tCob(1) == 1, 'COB 解析失败: %s', fp);
    tDisp = sscanf(lines{iDisp + 1}, '%f');
    assert(numel(tDisp) >= 2 && tDisp(1) == 1, 'DISPLACEMENT 解析失败: %s', fp);

    K = zeros(6, 6);
    for r = 1:6
        toks = sscanf(lines{iHyd + r}, '%f');
        if r == 1
            assert(numel(toks) == 7 && toks(1) == 1, 'HYDSTIFFNESS 第 1 行解析失败: %s', fp);
            K(r, :) = toks(2:7).';
        else
            assert(numel(toks) == 6, 'HYDSTIFFNESS 第 %d 行解析失败: %s', r, fp);
            K(r, :) = toks(1:6).';
        end
    end

    s = struct('file', fp, 'cog', tCog(2:4).', 'cob', tCob(2:4).', 'disp', tDisp(2), 'K', K);
end

function idx = find_ah1_sec(lines, name, fp)
    idx = find(strcmp(strtrim(lines), name), 1);
    assert(~isempty(idx), 'AH1 文件缺少节 %s: %s', name, fp);
end
