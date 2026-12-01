%% build_SModel_16body_s4.m
% 阶段 4 (Baseline 0) Simulink 建模脚本:
%   1) SModel_16body_s4.slx:
%      - 将集中挂接在 Body1 的 3 线 MooringNLStatic 拆分为 3 个单线 (nLines=1) 模块,
%        精准挂载至外柱 Body6 (180°) / Body11 (60°) / Body16 (300°)
%      - 将 15 道 Fixed 截面界面替换为 Simscape Gimbal Joint 三轴柔性铰
%        (锁 3 平动、放 3 转动, 保留 Fixed 内部位置/方位 Rigid Transform 与反力记录,
%         修正 CompositeWrenchDir='BaseOnFollower' 与 Weld Joint 符号一致,
%         并追加 3 轴转角 flexAngle<N>_out 输出用于 M=k*theta 校核)
%   2) SModel_16body_s4_fixed_ref.slx:
%      - 同样分拆 3 线外柱系泊, 但 15 道界面保留 Fixed 刚接,
%        用于隔离“系泊外柱分拆效应”与“Gimbal k×1000 刚接回归”严格对账
%
% 用法: 在工作目录 (含 SModel_16body.slx 或 SModel_16body_pure_backup.slx) 运行:
%   >> build_SModel_16body_s4

clearvars;

%% 0. 确定配置来源模板 (继承 WEC-Sim / Simscape Multibody 求解器配置)
cfgTemplate = '';
candTemplates = {'SModel_16body.slx', 'SModel_16body_pure_backup.slx', 'SModel_16body_template_backup.slx'};
for k = 1:numel(candTemplates)
    if isfile(candTemplates{k})
        cfgTemplate = candTemplates{k};
        break;
    end
end
if isempty(cfgTemplate)
    error('未找到模板 .slx (SModel_16body.slx 等)，请先确认工作目录正确。');
end
fprintf('[info] 将继承 %s 的求解器与模型配置。\n', cfgTemplate);

%% 1. 载入所需 Simulink 库
libs = {'WECSim_Lib_Frames', 'WECSim_Lib_Body_Elements', ...
        'WECSim_Lib_Constraints', 'WECSim_Lib_Moorings', 'MOST_Lib', 'sm_lib'};
for k = 1:numel(libs)
    try
        load_system(libs{k});
    catch ME
        error('无法载入库 %s: %s', libs{k}, ME.message);
    end
end

%% 2. 分别生成刚接参考版 (分拆系泊) 与柔性铰版 (分拆系泊 + 15x Gimbal)
build_one_s4_model('SModel_16body_s4_fixed_ref', cfgTemplate, false);
build_one_s4_model('SModel_16body_s4',           cfgTemplate, true);

fprintf('\n[DONE] 阶段 4 模型全部生成完成:\n  - SModel_16body_s4_fixed_ref.slx (分拆系泊 + Fixed 参考版)\n  - SModel_16body_s4.slx           (分拆系泊 + 15x Gimbal 柔性铰主版)\n');

%% ==================== 本地建模函数 ====================
function build_one_s4_model(sys, cfgTemplate, useGimbal)
    slxFile = [sys '.slx'];
    if bdIsLoaded(sys)
        close_system(sys, 0);
    end
    copyfile(cfgTemplate, slxFile, 'f');
    load_system(sys);
    Simulink.BlockDiagram.deleteContents(sys);

    % 1) Global Reference Frame + Constraint16 (Floating 6DOF) + Body1 (CEN) + Wind turbine
    add_block('WECSim_Lib_Frames/Global Reference Frame', [sys '/Global Reference Frame'], ...
        'Position', [40, 290, 190, 330], ...
        'waves', 'waves', 'simu', 'simu');

    add_block('WECSim_Lib_Constraints/Floating (6DOF)', [sys '/Constraint16'], ...
        'Position', [250, 280, 360, 340], ...
        'constraint', 'constraint(16)', ...
        'AttributesFormatString', '%<constraint>');

    add_block('WECSim_Lib_Body_Elements/Rigid Body', [sys '/Body1'], ...
        'Position', [430, 280, 540, 340], ...
        'body', 'body(1)', ...
        'AttributesFormatString', '%<body>');

    add_block('MOST_Lib/Wind turbine', [sys '/Wind turbine'], ...
        'Position', [420, 120, 555, 190], ...
        'windTurbine', 'windTurbine', ...
        'BEMstruct', 'windTurbine.BEMstruct');
    try
        set_param([sys '/Wind turbine'], 'VariantControl', 'sv_1_IEA15MW');
    catch
    end

    add_line(sys, 'Global Reference Frame/RConn1', 'Constraint16/LConn1', 'autorouting', 'on');
    add_line(sys, 'Constraint16/RConn1', 'Body1/RConn1', 'autorouting', 'on');
    add_line(sys, 'Wind turbine/RConn1', 'Body1/RConn1', 'autorouting', 'on');

    % 2) 三条浮筒链: 180° (C1..5, Body2..6), 60° (C6..10, Body7..11), 300° (C11..15, Body12..16)
    pairs = [
         1  2;   2  3;   3  4;   4  5;   5  6;
         1  7;   7  8;   8  9;   9 10;  10 11;
         1 12;  12 13;  13 14;  14 15;  15 16;
    ];

    rowY = [80, 280, 480];
    for c = 1:3
        y = rowY(c);
        for s = 1:5
            ic = (c - 1) * 5 + s;
            bBase = pairs(ic, 1);
            bFol  = pairs(ic, 2);

            xCon = 650 + (s - 1) * 330;
            xBod = xCon + 160;

            conName = sprintf('Constraint%d', ic);
            bodName = sprintf('Body%d', bFol);
            conPath = [sys '/' conName];

            add_block('WECSim_Lib_Constraints/Fixed', conPath, ...
                'Position', [xCon, y, xCon + 100, y + 60], ...
                'constraint', sprintf('constraint(%d)', ic), ...
                'AttributesFormatString', '%<constraint>');

            if useGimbal
                convert_fixed_to_gimbal(conPath, ic);
            end

            add_block('WECSim_Lib_Body_Elements/Rigid Body', [sys '/' bodName], ...
                'Position', [xBod, y, xBod + 110, y + 60], ...
                'body', sprintf('body(%d)', bFol), ...
                'AttributesFormatString', '%<body>');

            add_line(sys, sprintf('Body%d/RConn1', bBase), [conName '/LConn1'], 'autorouting', 'on');
            add_line(sys, [conName '/RConn1'], [bodName '/RConn1'], 'autorouting', 'on');
        end
    end

    % 3) 分拆 3 个单线 MooringNLStatic 并精准挂回外柱 Body6 (180°), Body11 (60°), Body16 (300°)
    outerBodies = [6, 11, 16];
    for m = 1:3
        y = rowY(m);
        bodName = sprintf('Body%d', outerBodies(m));
        moorName = sprintf('Mooring%d', m);
        xMoor = 650 + 4 * 330 + 310;
        add_block('WECSim_Lib_Moorings/MooringNLStatic', [sys '/' moorName], ...
            'Position', [xMoor, y + 10, xMoor + 70, y + 50], ...
            'mooring', sprintf('mooring(%d)', m), ...
            'nonlinearStaticData', sprintf('mooring(%d).nonlinearStaticData', m), ...
            'AttributesFormatString', '%<mooring>');
        add_line(sys, [moorName '/LConn1'], [bodName '/RConn1'], 'autorouting', 'on');
    end

    save_system(sys, slxFile);
    nBlks  = numel(find_system(sys, 'SearchDepth', 1, 'Type', 'block'));
    nLines = numel(find_system(sys, 'SearchDepth', 1, 'FindAll', 'on', 'Type', 'line'));
    fprintf('[ok] 已生成 %s: 顶层模块 %d 个 (预期 37 = 1 Frame + 16 Body + 16 Constraint + 1 Wind turbine + 3 Mooring), 连线 %d 条\n', ...
        slxFile, nBlks, nLines);
    close_system(sys, 0);
end

function convert_fixed_to_gimbal(conPath, ic)
    % 仅断开本实例库链接，保留内部 Rigid Transform (Position & Orientation) 与 To Workspace
    if ~strcmp(get_param(conPath, 'LinkStatus'), 'none')
        set_param(conPath, 'LinkStatus', 'none');
    end

    wjList = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', 'Weld Joint');
    assert(numel(wjList) == 1, '在 %s 内未找到唯一的 Weld Joint', conPath);
    wj = wjList{1};
    wjPos = get_param(wj, 'Position');

    % 通过 PortConnectivity 定位 4 个远端连接模块 (LConn1=B, RConn1=F, RConn2=fc, RConn3=tc)
    pc = get_param(wj, 'PortConnectivity');
    mapTypes = {'LConn1', 'RConn1', 'RConn2', 'RConn3'};
    remoteBlks = zeros(1, 4);
    for t = 1:4
        idx = find(strcmp({pc.Type}, mapTypes{t}), 1);
        assert(~isempty(idx) && ~isempty(pc(idx).DstBlock) && pc(idx).DstBlock(1) > 0, ...
            '%s 中 Weld Joint 端口 %s 未找到远端连接模块', conPath, mapTypes{t});
        remoteBlks(t) = pc(idx).DstBlock(1);
    end

    % 断开并删除 Weld Joint
    lh = get_param(wj, 'LineHandles');
    for h = [lh.LConn(:); lh.RConn(:)]'
        if h > 0 && ishandle(h)
            delete_line(h);
        end
    end
    delete_block(wj);

    % 找出 4 个远端模块当前唯一悬空的物理端口句柄
    remotePorts = zeros(1, 4);
    for t = 1:4
        remotePorts(t) = find_unplugged_phys_port(remoteBlks(t));
    end

    % 插入 Gimbal Joint 并设定精确参数与单位
    gjPath = [conPath '/CONSTRAINT (Gimbal Joint)'];
    add_block('sm_lib/Joints/Gimbal Joint', gjPath, 'Position', wjPos);

    % 关键口径:
    %   1) CompositeWrenchDir = 'BaseOnFollower', CompositeWrenchFrame = 'BaseFrame' (与 Fixed/Weld Joint 完全对齐)
    %   2) R2025a 默认刚度/阻尼单位为 deg 口径，必须显式改为 N*m/rad 与 N*m/(rad/s)
    %   3) 刚度/阻尼引用工作区向量 hingeK(1:3) 与 hingeC(1:3), 便于无重建模型切换 k×1000 与阻尼敏感性
    set_param(gjPath, ...
        'JointMode',                 'Normal', ...
        'CompositeWrenchDir',        'BaseOnFollower', ...
        'CompositeWrenchFrame',      'BaseFrame', ...
        'SenseConstraintForce',      'on', ...
        'SenseConstraintTorque',     'off', ...
        'SenseTotalForce',           'off', ...
        'SenseTotalTorque',          'on', ...
        'RxEquilibriumPosition',     '0', ...
        'RxSpringStiffnessUnits',    'N*m/rad', ...
        'RxSpringStiffness',         'hingeK(1)', ...
        'RxDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RxDampingCoefficient',      'hingeC(1)', ...
        'RxSensePosition',           'on', ...
        'RyEquilibriumPosition',     '0', ...
        'RySpringStiffnessUnits',    'N*m/rad', ...
        'RySpringStiffness',         'hingeK(2)', ...
        'RyDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RyDampingCoefficient',      'hingeC(2)', ...
        'RySensePosition',           'on', ...
        'RzEquilibriumPosition',     '0', ...
        'RzSpringStiffnessUnits',    'N*m/rad', ...
        'RzSpringStiffness',         'hingeK(3)', ...
        'RzDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RzDampingCoefficient',      'hingeC(3)', ...
        'RzSensePosition',           'on');

    gjPH = get_param(gjPath, 'PortHandles');
    assert(numel(gjPH.LConn) == 1 && numel(gjPH.RConn) == 6, ...
        'Gimbal Joint 端口数异常: LConn=%d, RConn=%d (预期 1 与 6)', numel(gjPH.LConn), numel(gjPH.RConn));

    % R2025a Gimbal Joint 右侧端口自上而下顺序为:
    %   RConn(1)=F, RConn(2)=qx, RConn(3)=qy, RConn(4)=qz, RConn(5)=fc, RConn(6)=tt
    % (轴级传感排在复合力矩传感之前)
    add_line(conPath, remotePorts(1), gjPH.LConn(1), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(1),  remotePorts(2), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(5),  remotePorts(3), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(6),  remotePorts(4), 'autorouting', 'on');

    % 额外导出 3 轴相对转角 [qx, qy, qz] (rad) 到 flexAngle<ic>_out，供 M=k*theta 自检
    psList  = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^PS-Simulink');
    twList  = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^To Workspace$');
    muxList = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^Mux$');
    if ~isempty(psList) && ~isempty(twList) && ~isempty(muxList)
        psRef  = psList{1};
        twRef  = twList{1};
        muxRef = muxList{1};
        muxPath   = [conPath '/Mux_Angles'];
        twAngPath = [conPath '/To Workspace Angles'];
        baseY = wjPos(2) + 120;
        add_block(muxRef, muxPath, ...
            'Inputs', '3', ...
            'Position', [wjPos(1) + 190, baseY, wjPos(1) + 200, baseY + 90]);
        add_block(twRef, twAngPath, ...
            'Position', [wjPos(1) + 240, baseY + 25, wjPos(1) + 330, baseY + 65], ...
            'VariableName', sprintf('flexAngle%d_out', ic));

        muxPH = get_param(muxPath, 'PortHandles');
        twPH  = get_param(twAngPath, 'PortHandles');
        add_line(conPath, muxPH.Outport(1), twPH.Inport(1), 'autorouting', 'on');

        for ax = 1:3
            psAngPath = sprintf('%s/PS_Angle_%d', conPath, ax);
            yAx = baseY + (ax - 1) * 30;
            add_block(psRef, psAngPath, 'Position', [wjPos(1) + 110, yAx, wjPos(1) + 145, yAx + 22]);
            dp = get_param(psAngPath, 'DialogParameters');
            if isfield(dp, 'Unit')
                set_param(psAngPath, 'Unit', 'rad');
            elseif isfield(dp, 'OutputSignalUnit')
                set_param(psAngPath, 'OutputSignalUnit', 'rad');
            end
            psPH = get_param(psAngPath, 'PortHandles');
            add_line(conPath, gjPH.RConn(1 + ax), psPH.LConn(1), 'autorouting', 'on');
            add_line(conPath, psPH.Outport(1), muxPH.Inport(ax), 'autorouting', 'on');
        end
    end
end

function portH = find_unplugged_phys_port(blkH)
    ph = get_param(blkH, 'PortHandles');
    cands = [ph.LConn(:); ph.RConn(:)];
    unplugged = [];
    for i = 1:numel(cands)
        if get_param(cands(i), 'Line') == -1
            unplugged(end + 1) = cands(i); %#ok<AGROW>
        end
    end
    assert(numel(unplugged) == 1, '模块 %s 未连接物理端口数为 %d (预期 1)', ...
        strrep(get_param(blkH, 'Name'), newline, ' '), numel(unplugged));
    portH = unplugged(1);
end
