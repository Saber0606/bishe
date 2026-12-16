%% wecSimInputFile_float8.m
% Float8 Parameterized WEC-Sim Input File (Task Plan v3.1)
%
% Supports:
%   - Freshwater pure-plate baseline (v3.1): rho=1000 kg/m^3, g=9.80665 m/s^2,
%     M_tot=9000 t (1125 t/seg), homogeneous inertia [3.3788e8, 1.3221e8, 4.6934e8]
%   - Seawater sensitivity case: rho=1025 kg/m^3, g=9.81 m/s^2,
%     M_tot=9225 t (1153.125 t/seg), inertia [3.4632e8, 1.3552e8, 4.8107e8]
%   - Joint placement groups: A (interface), B1 (upstream CG), B2 (downstream CG), C (Revolute)
%   - Bending stiffness: EI = 4.835e11 N*m^2 -> Ky = EI / 37.5 = 1.289333e10 N*m/rad
%     (or Ky(1) = 0 for V6_Mech_Hinge0 mechanism test)
%
% Controlled via float8_case_cfg.mat when invoked by run_float8_matrix.m.

%% 1. Default configuration (overridden by float8_case_cfg.mat if present)
cfg = struct();
cfg.group         = 'A';               % 'A' | 'B1' | 'B2' | 'C'
cfg.fluidMode     = 'FW';              % 'FW' (1000 kg/m^3, 9.80665) | 'SW' (1025 kg/m^3, 9.81)
cfg.slxFile       = 'SModel_megafloat8_gimbal.slx';
cfg.h5File        = 'megafloat_8body.h5';
cfg.solver        = 'ode4';
cfg.simuMode      = 'normal';
cfg.endTime       = 150.0;
cfg.rampTime      = 20.0;
cfg.dt            = 0.0005;
cfg.dtOut         = 0.01;
cfg.cicDt         = 0.1;
cfg.cicEndTime    = 80.0;
cfg.waveType      = 'regularCIC';      % 'noWaveCIC' | 'regular' | 'regularCIC'
cfg.waveAmp       = 1.0;               % Wave amplitude A [m] -> waves.height = 2*A
cfg.wavePeriod    = 8.79;              % [s]
cfg.waveDir       = 0.0;               % [deg]
cfg.hinge1Ky      = 4.835e11 / 37.5;   % 1.289333e10 N*m/rad (0 for V6_Mech_Hinge0)
cfg.hingeRestKy   = 4.835e11 / 37.5;
cfg.hingeKxz      = 1.0e11;            % Lock roll/yaw [N*m/rad] (still ~8x Ky, avoids 1e12 penalty stiffness)
cfg.hingeCxz      = 5.0e7;             % Numerical damping on locked Rx/Rz ONLY [N*m*s/rad] (Ry stays strictly 0)
cfg.adjMassWeightFun = 1.0;            % Optimal for shallow-draft plate (A33/M~20, A11=0; default 2.0 causes 98.3% surge cancellation)
cfg.horizK        = [5.0e4, 5.0e4, 5.0e6]; % Soft horizontal restraint (Px, Py, Rz)
cfg.horizC        = [5.0e4, 5.0e4, 5.0e6]; % Weak horizontal damping

if isfile('float8_case_cfg.mat')
    loadedCfg = load('float8_case_cfg.mat');
    if isfield(loadedCfg, 'cfg')
        fn = fieldnames(loadedCfg.cfg);
        for k = 1:numel(fn)
            cfg.(fn{k}) = loadedCfg.cfg.(fn{k});
        end
    end
end

%% 2. Physical parameters & base-workspace joint variables
switch upper(cfg.fluidMode)
    case 'FW'
        rhoVal     = 1000.0;
        gVal       = 9.80665;
        mSeg       = 1.1250e6;
        IsegDiag   = [3.3788e8, 1.3221e8, 4.6934e8];
    case 'SW'
        rhoVal     = 1025.0;
        gVal       = 9.81;
        mSeg       = 1.153125e6;
        IsegDiag   = [3.4632e8, 1.3552e8, 4.8107e8];
    otherwise
        error('Unsupported fluidMode: %s', cfg.fluidMode);
end

hingeK = zeros(7, 3);
hingeC = zeros(7, 3);
hingeK(:, 1) = cfg.hingeKxz;
hingeK(:, 3) = cfg.hingeKxz;
hingeC(:, 1) = cfg.hingeCxz;
hingeC(:, 3) = cfg.hingeCxz;  % Ry (col 2) remains strictly 0 (undamped physical bending)
hingeK(1, 2) = cfg.hinge1Ky;
hingeK(2:7, 2) = cfg.hingeRestKy;
horizSpringK = cfg.horizK;
horizSpringC = cfg.horizC;

assignin('base', 'hingeK', hingeK);
assignin('base', 'hingeC', hingeC);
assignin('base', 'horizSpringK', horizSpringK);
assignin('base', 'horizSpringC', horizSpringC);

%% 3. Simulation class
simu = simulationClass();
simu.simMechanicsFile = cfg.slxFile;
simu.mode             = cfg.simuMode;
simu.explorer         = 'off';
simu.startTime        = 0.0;
simu.rampTime         = cfg.rampTime;
simu.endTime          = cfg.endTime;
simu.rho              = rhoVal;
simu.gravity          = gVal;
simu.solver           = cfg.solver;
simu.dt               = cfg.dt;
simu.dtOut            = cfg.dtOut;
simu.stateSpace       = 0;
simu.domainSize       = 400;
simu.cicDt            = cfg.cicDt;
simu.cicEndTime       = cfg.cicEndTime;
simu.b2b              = 1;
if isprop(simu, 'adjMassWeightFun')
    simu.adjMassWeightFun = cfg.adjMassWeightFun;
end
simu.saveWorkspace    = 0;

%% 4. Wave class (Note: WEC-Sim waves.height = wave height H = 2 * amplitude A)
waves = waveClass(cfg.waveType);
switch cfg.waveType
    case 'noWave'
        waves.period    = 8.79;
        waves.direction = cfg.waveDir;
    case 'noWaveCIC'
        % Still-water with radiation convolution enabled (V0_Still zero-drift check)
    case {'regular', 'regularCIC'}
        waves.height    = 2.0 * cfg.waveAmp;
        waves.period    = cfg.wavePeriod;
        waves.direction = cfg.waveDir;
    otherwise
        error('Unsupported waveType: %s', cfg.waveType);
end

%% 5. Body class (8 segments, Redline 3: uniform initial.displacement = [0 0 0])
for i = 1:8
    body(i) = bodyClass(cfg.h5File); %#ok<SAGROW>
    body(i).mass                 = mSeg;
    body(i).inertia              = IsegDiag;
    body(i).inertiaProducts      = [0, 0, 0];
    body(i).initial.displacement = [0, 0, 0];
    if isprop(body(i), 'adjMassFactor')
        body(i).adjMassFactor = cfg.adjMassWeightFun;
    end
end

%% 6. Constraint class (Constraint1..7 hinges + Constraint8 floating ground)
Ls = 37.5;
xInterfaces = -112.5 + Ls * (0:6); % [-112.5, -75, -37.5, 0, 37.5, 75, 112.5]

switch upper(cfg.group)
    case {'A', 'C'}
        xLoc = xInterfaces;
    case 'B1'
        xLoc = xInterfaces - 0.5 * Ls; % Upstream Body j CG
    case 'B2'
        xLoc = xInterfaces + 0.5 * Ls; % Downstream Body j+1 CG
    otherwise
        error('Unsupported group: %s', cfg.group);
end

for j = 1:7
    constraint(j) = constraintClass(sprintf('Constraint%d', j)); %#ok<SAGROW>
    constraint(j).location = [xLoc(j), 0.0, 0.0];
    if strcmpi(cfg.group, 'C')
        % Revolute Joint rotates only about local +Z -> align local Z with global +Y (pitch)
        % Right-handed check: y' x z' = [0 0 -1] x [0 1 0] = [1 0 0] (+X)
        constraint(j).orientation.z = [0, 1, 0];
        constraint(j).orientation.y = [0, 0, -1];
    else
        constraint(j).orientation.z = [0, 0, 1];
        constraint(j).orientation.y = [0, 1, 0];
    end
end

% Ground Floating (6DOF) attached at Body 1 CG with horizontal soft springs only
constraint(8) = constraintClass('Constraint8');
constraint(8).location = [-131.25, 0.0, 0.0];
