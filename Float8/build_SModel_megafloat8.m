% build_SModel_megafloat8.m — Float8 Stage 3: Build Simulink/Simscape models
%
% PURPOSE:
%   Build the 8-body, 7-hinge Mega-Float WEC-Sim Simulink models aligned
%   with Task Plan v3.1:
%     1) SModel_megafloat8_gimbal.slx
%        - Global Reference Frame -> Constraint8 (Floating 6DOF with weak
%          horizontal soft springs Px/Py/Rz, strictly zero Pz/Rx/Ry)
%        - Chain: Body1 -> Constraint1 -> Body2 -> ... -> Constraint7 -> Body8
%        - Constraint1..7: Gimbal Joint (3 rotational DOFs, BaseOnFollower,
%          BaseFrame, units N*m/rad & N*m/(rad/s), per-hinge stiffness
%          hingeK(ic, 1:3) & damping hingeC(ic, 1:3), plus flexAngle<ic>_out)
%        - Shared by Groups A (interface), B1 (upstream CG), B2 (downstream CG)
%          via runtime constraint(1..7).location in wecSimInputFile_float8.m
%     2) SModel_megafloat8_revolute.slx
%        - Same chain, Constraint1..7 replaced by uniaxial Revolute Joint
%          (Group C equivalence check; local Z aligned with global +Y in
%          wecSimInputFile_float8.m via constraint(j).orientation)
%
% USAGE:
%   Run in the Float8 MATLAB working directory (with WEC-Sim v7.1.0 on path):
%     >> build_SModel_megafloat8

clearvars;

%% 1. Load required WEC-Sim & Simscape Multibody libraries
libs = {'WECSim_Lib_Frames', 'WECSim_Lib_Body_Elements', 'WECSim_Lib_Constraints', 'sm_lib'};
for k = 1:numel(libs)
    try
        load_system(libs{k});
    catch ME
        error('Cannot load library %s (ensure WEC-Sim source is on MATLAB path): %s', libs{k}, ME.message);
    end
end

%% 2. Locate a WEC-Sim .slx template (inherits official Simscape solver config)
cfgTemplate = find_wecsim_template();
if isempty(cfgTemplate)
    fprintf('[info] No external template .slx found; using clean new_system + fixed-step ode4 setup.\n');
else
    fprintf('[info] Inheriting Simulink/Simscape solver configuration from: %s\n', cfgTemplate);
end

%% 3. Build both Simulink topologies
build_one_float8_model('SModel_megafloat8_gimbal',   cfgTemplate, 'gimbal');
build_one_float8_model('SModel_megafloat8_revolute', cfgTemplate, 'revolute');

fprintf('\n[DONE] Generated Float8 Stage 3 models:\n');
fprintf('  - SModel_megafloat8_gimbal.slx   (Groups A, B1, B2, A_SW)\n');
fprintf('  - SModel_megafloat8_revolute.slx (Group C uniaxial equivalence)\n');

%% ==================== Local Helper Functions ====================
function tpl = find_wecsim_template()
    tpl = '';
    localCands = {'SModel_megafloat8_template.slx', 'SModel_16body.slx', 'RM3.slx', 'OSWEC.slx'};
    for k = 1:numel(localCands)
        if isfile(localCands{k})
            tpl = localCands{k};
            return;
        end
    end
    wsPath = which('wecSim');
    if ~isempty(wsPath)
        wsRoot = fileparts(fileparts(wsPath));
        exCands = { ...
            fullfile(wsRoot, 'examples', 'RM3', 'RM3.slx'), ...
            fullfile(wsRoot, 'examples', 'OSWEC', 'OSWEC.slx'), ...
            fullfile(wsRoot, 'tutorials', 'RM3', 'RM3.slx'), ...
            fullfile(wsRoot, 'tutorials', 'OSWEC', 'OSWEC.slx')};
        for k = 1:numel(exCands)
            if isfile(exCands{k})
                tpl = exCands{k};
                return;
            end
        end
    end
end

function build_one_float8_model(sys, cfgTemplate, jointType)
    slxFile = [sys '.slx'];
    if bdIsLoaded(sys)
        close_system(sys, 0);
    end
    if ~isempty(cfgTemplate)
        copyfile(cfgTemplate, slxFile, 'f');
        load_system(sys);
        Simulink.BlockDiagram.deleteContents(sys);
    else
        new_system(sys);
        load_system(sys);
        set_param(sys, ...
            'SolverType',          'Fixed-step', ...
            'Solver',              'ode4', ...
            'FixedStep',           'simu.dt', ...
            'StartTime',           'simu.startTime', ...
            'StopTime',            'simu.endTime', ...
            'SimscapeLogType',     'none');
    end

    % 1) Global Reference Frame -> Constraint8 (Floating 6DOF) -> Body1
    add_block('WECSim_Lib_Frames/Global Reference Frame', [sys '/Global Reference Frame'], ...
        'Position', [40, 200, 190, 240], ...
        'waves', 'waves', 'simu', 'simu');

    c8Path = [sys '/Constraint8'];
    add_block('WECSim_Lib_Constraints/Floating (6DOF)', c8Path, ...
        'Position', [250, 190, 360, 250], ...
        'constraint', 'constraint(8)', ...
        'AttributesFormatString', '%<constraint>');
    configure_ground_horizontal_springs(c8Path);

    add_block('WECSim_Lib_Body_Elements/Rigid Body', [sys '/Body1'], ...
        'Position', [430, 190, 540, 250], ...
        'body', 'body(1)', ...
        'AttributesFormatString', '%<body>');

    add_line(sys, 'Global Reference Frame/RConn1', 'Constraint8/LConn1', 'autorouting', 'on');
    add_line(sys, 'Constraint8/RConn1', 'Body1/RConn1', 'autorouting', 'on');

    % 2) Linear chain: Body1 -> Constraint1 -> Body2 -> ... -> Constraint7 -> Body8
    for ic = 1:7
        bBase = ic;
        bFol  = ic + 1;
        rowY  = 190;
        xCon  = 610 + (ic - 1) * 320;
        xBod  = xCon + 160;

        conName = sprintf('Constraint%d', ic);
        bodName = sprintf('Body%d', bFol);
        conPath = [sys '/' conName];

        add_block('WECSim_Lib_Constraints/Fixed', conPath, ...
            'Position', [xCon, rowY, xCon + 100, rowY + 60], ...
            'constraint', sprintf('constraint(%d)', ic), ...
            'AttributesFormatString', '%<constraint>');

        if strcmp(jointType, 'gimbal')
            convert_fixed_to_gimbal(conPath, ic);
        elseif strcmp(jointType, 'revolute')
            convert_fixed_to_revolute(conPath, ic);
        else
            error('Unsupported jointType: %s', jointType);
        end

        add_block('WECSim_Lib_Body_Elements/Rigid Body', [sys '/' bodName], ...
            'Position', [xBod, rowY, xBod + 110, rowY + 60], ...
            'body', sprintf('body(%d)', bFol), ...
            'AttributesFormatString', '%<body>');

        add_line(sys, sprintf('Body%d/RConn1', bBase), [conName '/LConn1'], 'autorouting', 'on');
        add_line(sys, [conName '/RConn1'], [bodName '/RConn1'], 'autorouting', 'on');
    end

    save_system(sys, slxFile);
    nBlks  = numel(find_system(sys, 'SearchDepth', 1, 'Type', 'block'));
    nLines = numel(find_system(sys, 'SearchDepth', 1, 'FindAll', 'on', 'Type', 'line'));
    fprintf('[ok] Saved %s: %d top blocks (expected 17 = 1 Frame + 8 Body + 8 Constraint), %d lines\n', ...
        slxFile, nBlks, nLines);
    close_system(sys, 0);
end

function configure_ground_horizontal_springs(c8Path)
    % Apply ultra-soft horizontal planar restraint (Px, Py, Rz) matching Yago & Endo
    % universal-joint pipes; leave Pz, Rx, Ry strictly free (0 stiffness/damping).
    if ~strcmp(get_param(c8Path, 'LinkStatus'), 'none')
        set_param(c8Path, 'LinkStatus', 'none');
    end
    bjList = find_system(c8Path, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'RegExp', 'on', 'Name', 'Bushing Joint');
    assert(~isempty(bjList), 'Bushing Joint not found inside %s', c8Path);
    bj = bjList{1};
    dp = get_param(bj, 'DialogParameters');
    assert(isfield(dp, 'PxSpringStiffness'), 'Unexpected Bushing Joint parameter layout in %s', bj);

    set_param(bj, ...
        'PxEquilibriumPosition',     '0', ...
        'PxSpringStiffnessUnits',    'N/m', ...
        'PxSpringStiffness',         'horizSpringK(1)', ...
        'PxDampingCoefficientUnits', 'N*s/m', ...
        'PxDampingCoefficient',      'horizSpringC(1)', ...
        'PyEquilibriumPosition',     '0', ...
        'PySpringStiffnessUnits',    'N/m', ...
        'PySpringStiffness',         'horizSpringK(2)', ...
        'PyDampingCoefficientUnits', 'N*s/m', ...
        'PyDampingCoefficient',      'horizSpringC(2)', ...
        'PzSpringStiffness',         '0', ...
        'PzDampingCoefficient',      '0', ...
        'RxSpringStiffness',         '0', ...
        'RxDampingCoefficient',      '0', ...
        'RySpringStiffness',         '0', ...
        'RyDampingCoefficient',      '0', ...
        'RzEquilibriumPosition',     '0', ...
        'RzSpringStiffnessUnits',    'N*m/rad', ...
        'RzSpringStiffness',         'horizSpringK(3)', ...
        'RzDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RzDampingCoefficient',      'horizSpringC(3)');
end

function [wjPos, remotePorts] = detach_weld_joint(conPath)
    if ~strcmp(get_param(conPath, 'LinkStatus'), 'none')
        set_param(conPath, 'LinkStatus', 'none');
    end
    wjList = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', 'Weld Joint');
    assert(numel(wjList) == 1, 'Expected unique Weld Joint in %s', conPath);
    wj = wjList{1};
    wjPos = get_param(wj, 'Position');

    pc = get_param(wj, 'PortConnectivity');
    mapTypes = {'LConn1', 'RConn1', 'RConn2', 'RConn3'};
    remoteBlks = zeros(1, 4);
    for t = 1:4
        idx = find(strcmp({pc.Type}, mapTypes{t}), 1);
        assert(~isempty(idx) && ~isempty(pc(idx).DstBlock) && pc(idx).DstBlock(1) > 0, ...
            'Missing port %s connection in %s', mapTypes{t}, conPath);
        remoteBlks(t) = pc(idx).DstBlock(1);
    end

    lh = get_param(wj, 'LineHandles');
    for h = [lh.LConn(:); lh.RConn(:)]'
        if h > 0 && ishandle(h)
            delete_line(h);
        end
    end
    delete_block(wj);

    remotePorts = zeros(1, 4);
    for t = 1:4
        remotePorts(t) = find_unplugged_phys_port(remoteBlks(t));
    end
end

function convert_fixed_to_gimbal(conPath, ic)
    [wjPos, remotePorts] = detach_weld_joint(conPath);
    gjPath = [conPath '/CONSTRAINT (Gimbal Joint)'];
    add_block('sm_lib/Joints/Gimbal Joint', gjPath, 'Position', wjPos);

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
        'RxSpringStiffness',         sprintf('hingeK(%d, 1)', ic), ...
        'RxDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RxDampingCoefficient',      sprintf('hingeC(%d, 1)', ic), ...
        'RxSensePosition',           'on', ...
        'RyEquilibriumPosition',     '0', ...
        'RySpringStiffnessUnits',    'N*m/rad', ...
        'RySpringStiffness',         sprintf('hingeK(%d, 2)', ic), ...
        'RyDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RyDampingCoefficient',      sprintf('hingeC(%d, 2)', ic), ...
        'RySensePosition',           'on', ...
        'RzEquilibriumPosition',     '0', ...
        'RzSpringStiffnessUnits',    'N*m/rad', ...
        'RzSpringStiffness',         sprintf('hingeK(%d, 3)', ic), ...
        'RzDampingCoefficientUnits', 'N*m/(rad/s)', ...
        'RzDampingCoefficient',      sprintf('hingeC(%d, 3)', ic), ...
        'RzSensePosition',           'on');

    gjPH = get_param(gjPath, 'PortHandles');
    assert(numel(gjPH.LConn) == 1 && numel(gjPH.RConn) == 6, ...
        'Unexpected Gimbal Joint ports in %s: LConn=%d, RConn=%d', conPath, numel(gjPH.LConn), numel(gjPH.RConn));

    add_line(conPath, remotePorts(1), gjPH.LConn(1), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(1),  remotePorts(2), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(5),  remotePorts(3), 'autorouting', 'on');
    add_line(conPath, gjPH.RConn(6),  remotePorts(4), 'autorouting', 'on');

    add_angle_to_workspace(conPath, wjPos, gjPH.RConn(2:4), ic);
end

function convert_fixed_to_revolute(conPath, ic)
    [wjPos, remotePorts] = detach_weld_joint(conPath);
    rjPath = [conPath '/CONSTRAINT (Revolute Joint)'];
    add_block('sm_lib/Joints/Revolute Joint', rjPath, 'Position', wjPos);

    dp = get_param(rjPath, 'DialogParameters');
    pfx = '';
    if isfield(dp, 'RzSpringStiffness')
        pfx = 'Rz';
    end

    set_param(rjPath, ...
        'JointMode',                        'Normal', ...
        'CompositeWrenchDir',               'BaseOnFollower', ...
        'CompositeWrenchFrame',             'BaseFrame', ...
        'SenseConstraintForce',             'on', ...
        'SenseConstraintTorque',            'off', ...
        'SenseTotalForce',                  'off', ...
        'SenseTotalTorque',                 'on', ...
        [pfx 'EquilibriumPosition'],        '0', ...
        [pfx 'SpringStiffnessUnits'],       'N*m/rad', ...
        [pfx 'SpringStiffness'],            sprintf('hingeK(%d, 2)', ic), ...
        [pfx 'DampingCoefficientUnits'],    'N*m/(rad/s)', ...
        [pfx 'DampingCoefficient'],         sprintf('hingeC(%d, 2)', ic), ...
        [pfx 'SensePosition'],              'on');

    rjPH = get_param(rjPath, 'PortHandles');
    % Revolute Joint RConn order: RConn(1)=F, RConn(2)=q, RConn(3)=fc, RConn(4)=tt
    assert(numel(rjPH.LConn) == 1 && numel(rjPH.RConn) == 4, ...
        'Unexpected Revolute Joint ports in %s: LConn=%d, RConn=%d', conPath, numel(rjPH.LConn), numel(rjPH.RConn));

    add_line(conPath, remotePorts(1), rjPH.LConn(1), 'autorouting', 'on');
    add_line(conPath, rjPH.RConn(1),  remotePorts(2), 'autorouting', 'on');
    add_line(conPath, rjPH.RConn(3),  remotePorts(3), 'autorouting', 'on');
    add_line(conPath, rjPH.RConn(4),  remotePorts(4), 'autorouting', 'on');

    add_angle_to_workspace(conPath, wjPos, rjPH.RConn(2), ic);
end

function add_angle_to_workspace(conPath, wjPos, qPorts, ic)
    psList  = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^PS-Simulink');
    twList  = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^To Workspace$');
    muxList = find_system(conPath, 'SearchDepth', 1, 'LookUnderMasks', 'all', 'RegExp', 'on', 'Name', '^Mux$');
    if isempty(psList) || isempty(twList) || isempty(muxList)
        return;
    end
    nAx = numel(qPorts);
    psRef = psList{1}; twRef = twList{1}; muxRef = muxList{1};
    twAngPath = [conPath '/To Workspace Angles'];
    baseY = wjPos(2) + 120;

    if nAx > 1
        muxPath = [conPath '/Mux_Angles'];
        add_block(muxRef, muxPath, ...
            'Inputs', num2str(nAx), ...
            'Position', [wjPos(1) + 190, baseY, wjPos(1) + 200, baseY + 30 * nAx]);
        add_block(twRef, twAngPath, ...
            'Position', [wjPos(1) + 240, baseY + 25, wjPos(1) + 330, baseY + 65], ...
            'VariableName', sprintf('flexAngle%d_out', ic));
        muxPH = get_param(muxPath, 'PortHandles');
        twPH  = get_param(twAngPath, 'PortHandles');
        add_line(conPath, muxPH.Outport(1), twPH.Inport(1), 'autorouting', 'on');
    else
        add_block(twRef, twAngPath, ...
            'Position', [wjPos(1) + 200, baseY, wjPos(1) + 290, baseY + 35], ...
            'VariableName', sprintf('flexAngle%d_out', ic));
        twPH = get_param(twAngPath, 'PortHandles');
    end

    for ax = 1:nAx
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
        add_line(conPath, qPorts(ax), psPH.LConn(1), 'autorouting', 'on');
        if nAx > 1
            add_line(conPath, psPH.Outport(1), muxPH.Inport(ax), 'autorouting', 'on');
        else
            add_line(conPath, psPH.Outport(1), twPH.Inport(1), 'autorouting', 'on');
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
    assert(numel(unplugged) == 1, 'Block %s has %d unplugged ports (expected 1)', ...
        strrep(get_param(blkH, 'Name'), newline, ' '), numel(unplugged));
    portH = unplugged(1);
end
