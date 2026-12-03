%% wecSimInputFile_16body_s4.m
% 阶段 4 (Baseline 0) 参数化全系统输入文件 (Windows MATLAB R2025a / WEC-Sim v7.1.0)
%
% 核心配置 (相比 W7 关门基准):
%   1) 模型: 默认使用 SModel_16body_s4.slx (外柱 Body6/11/16 独立系泊 + 15x Gimbal Joint 柔性铰)
%      亦可通过 cfg.slxFile = 'SModel_16body_s4_fixed_ref.slx' 切换分拆系泊刚接参考版
%   2) 系泊: 将 3 线 MooringNLStatic 拆分为 3 个单线 (nLines=1) 分别挂回外柱:
%      - mooring(1) -> Body6  (180°, Fairlead [-58, 0, -14], Anchor [-837, 0, -depth])
%      - mooring(2) -> Body11 ( 60°, Fairlead [29, +50.2295, -14], Anchor [418.5, +724.8633, -depth])
%      - mooring(3) -> Body16 (300°, Fairlead [29, -50.2295, -14], Anchor [418.5, -724.8633, -depth])
%   3) 柔性铰刚度与结构阻尼 (局部轴 x'=外向扭转, y'=水平横向垂弯, z'=竖直向上水弯):
%      - 基准刚度 hingeK0 = [3.04e11, 3.54e11, 8.53e11] N*m/rad (routes §9.3)
%      - 结构阻尼比 zeta = 1.0% (对齐 IEA 15 MW / DNV-OS-J101 / API RP 2A / GB 50017)
%        按刚度比例 c_j = (2*zeta / omega_local) * k_j, omega_local = 221 rad/s
%      - k×scale 时阻尼按 sqrt(scale) 自动缩放以保持相同阻尼比 (或设 hingeDampingScale=0)
%   4) 步长: 柔性版默认 dt = 0.001 s (<= 0.001 s), cicDt = 0.1 s (对齐 .h5 原生 IRF 采样)
%   5) 严格保留 V2.7 红线: Body1=1,120.10 t 不扣减, b2b=1, gravity=9.81, rho=1025,
%      body(i).inertiaProducts 含 60/300 度链 Ixy, 默认锁定 quadDragK1

%% 0. 载入 W7 16 体装配数据 (质量/惯量/阻尼/界面位置)
s4_here = fileparts(mfilename('fullpath'));
w7_cand = { ...
    fullfile(pwd, 'w7.m'), ...
    fullfile(pwd, 'w7-assembly-data-16body.m'), ...
    fullfile(s4_here, 'w7.m'), ...
    fullfile(s4_here, 'w7-assembly-data-16body.m'), ...
    fullfile(fileparts(s4_here), '03-multibody-16body', 'w7-wecsim-assembly', 'w7-assembly-data-16body.m')};
w7_loaded = false;
for k = 1:numel(w7_cand)
    if isfile(w7_cand{k})
        if endsWith(w7_cand{k}, 'w7.m')
            run(w7_cand{k});
        else
            eval(fileread(w7_cand{k}));
        end
        w7_loaded = true;
        break;
    end
end
assert(w7_loaded, '未找到 w7.m 或 w7-assembly-data-16body.m');
clear s4_here w7_cand w7_loaded;

%% 1. 默认工况配置 (若当前目录存在 s4_case_cfg.mat 则覆盖)
cfg = struct();
cfg.slxFile             = 'SModel_16body_s4.slx';
cfg.solver              = 'ode4';
cfg.simuMode            = 'normal';      % 'normal' | 'accelerator'
cfg.endTime             = 120;
cfg.rampTime            = 20;
cfg.dt                  = 0.0005;        % 柔性铰步长 <= 0.001 s (实测 ode4+6.28rad/s 稳定且快)
cfg.dtOut               = 0.01;          % 100 Hz 输出采样 (覆盖 1 Hz 主弯曲与局部模态)
cfg.cicDt               = 0.1;           % 对齐 futi_16body.h5 原生 IRF 0.1 s 采样
cfg.cicEndTime          = 60;
cfg.saveWorkspace       = 0;
cfg.h5File              = 'futi_16body.h5';
cfg.mostDataDir         = 'mostData';

cfg.waveType            = 'regular';     % 'noWave' | 'noWaveCIC' | 'regular' | 'irregular'
cfg.waveHeight          = 2.0;           % regular: H [m]; irregular: Hs [m]
cfg.wavePeriod          = 10.0;          % regular: T [s]; irregular: Tp [s]
cfg.waveDir             = 0.0;           % [deg]
cfg.waveSeed            = 1;             % irregular 随机相位种子

cfg.dampingVer          = 'K1';          % 'K1' | 'Z' | 'S3' | 'K1_noEndcap'
cfg.windMode            = 'constant';    % 'still' | 'constant' | 'turbulent'
cfg.windSpeed           = 10.59;         % [m/s]
cfg.aeroLoadsType       = 1;             % 0 = LUT (静风), 1 = BEM
cfg.aeroLoadsName       = fullfile('mostData', 'windTurbine', 'aeroloads', 'Aeroloads_IEA15MW.mat');

% 柔性铰参数 (仅 SModel_16body_s4.slx 编译时读取 workSpace hingeK / hingeC)
cfg.hingeK0             = [3.04e11, 3.54e11, 8.53e11]; % [Torsion, VerticalBend, HorizontalBend] N*m/rad
cfg.hingeStiffnessScale = 1.0;           % 1.0 = 柔性铰正版; 1000.0 = k×1000 刚接回归
cfg.hingeZeta           = 0.01;          % 1.0% 结构阻尼比 (Saber 拍板)
cfg.hingeOmegaRef       = 6.28;          % [rad/s] 实测一阶浮筒弯曲模态 1.00 Hz (取代原无外柱单铰估算 221)
cfg.hingeDampingScale   = 1.0;           % 1.0 = 启用 1.0% 阻尼; 0.0 = 无阻尼对照

if isfile('s4_case_cfg.mat')
    loadedCfg = load('s4_case_cfg.mat');
    if isfield(loadedCfg, 'cfg')
        fn = fieldnames(loadedCfg.cfg);
        for k = 1:numel(fn)
            cfg.(fn{k}) = loadedCfg.cfg.(fn{k});
        end
    end
end

% 计算并推送 Gimbal Joint 编译期刚度/阻尼向量至 base workspace
hingeK = cfg.hingeStiffnessScale .* cfg.hingeK0;
hingeC = cfg.hingeDampingScale * sqrt(cfg.hingeStiffnessScale) * ...
         (2.0 * cfg.hingeZeta / cfg.hingeOmegaRef) .* cfg.hingeK0;
assignin('base', 'hingeK', hingeK);
assignin('base', 'hingeC', hingeC);

%% 2. Simulation class
simu = simulationClass();
simu.simMechanicsFile = cfg.slxFile;
if ~isfield(cfg, 'simuMode') || isempty(cfg.simuMode)
    cfg.simuMode = 'normal';
end
simu.mode             = cfg.simuMode;
simu.explorer         = 'off';
simu.startTime        = 0;
simu.rampTime         = cfg.rampTime;
simu.endTime          = cfg.endTime;
simu.rho              = 1025;
simu.solver           = cfg.solver;
simu.dt               = cfg.dt;
simu.stateSpace       = 0;
simu.domainSize       = 300;
simu.cicDt            = cfg.cicDt;
simu.cicEndTime       = cfg.cicEndTime;
simu.gravity          = 9.81;
simu.b2b              = 1;
simu.dtOut            = cfg.dtOut;
simu.saveWorkspace    = cfg.saveWorkspace;

%% 3. Wave class
waves = waveClass(cfg.waveType);
switch cfg.waveType
    case 'noWave'
        waves.period    = 2*pi;
        waves.direction = cfg.waveDir;
    case 'noWaveCIC'
        % 无波但启用辐射卷积积分
    case 'regular'
        waves.height    = cfg.waveHeight;
        waves.period    = cfg.wavePeriod;
        waves.direction = cfg.waveDir;
    case 'irregular'
        waves.spectrumType = 'JS';
        waves.height       = cfg.waveHeight;
        waves.period       = cfg.wavePeriod;
        waves.direction    = cfg.waveDir;
        waves.phaseSeed    = cfg.waveSeed;
    otherwise
        error('Unsupported waveType: %s', cfg.waveType);
end

%% 4. 阻尼矩阵选择 (K1 主版 + Z / S3 / K1_noEndcap 灵敏度对照)
switch upper(cfg.dampingVer)
    case 'K1'
        dragTable = quadDragK1;
    case 'Z'
        dragTable = quadDragZ;
    case 'S3'
        dragTable = quadDragS3;
    case 'K1_NOENDCAP'
        % 扣除干切端面 87.5 m^2 纵向投影后的纯侧壁+立柱水平面积份额 (垂向保持 K1)
        dragTable = quadDragK1;
        L_seg = 9.50175; H_seg = 7.0; A_col_h = 250.0;
        phis_deg = [180, 60, 300];
        A_sx = zeros(16, 1); A_sy = zeros(16, 1);
        A_sx(1) = A_col_h; A_sy(1) = A_col_h;
        for c_idx = 1:3
            p_deg = phis_deg(c_idx);
            i0 = 1 + (c_idx - 1) * 5;
            for s_idx = 1:4
                A_sx(i0 + s_idx) = abs(sind(p_deg)) * (L_seg * H_seg);
                A_sy(i0 + s_idx) = abs(cosd(p_deg)) * (L_seg * H_seg);
            end
            A_sx(i0 + 5) = A_col_h;
            A_sy(i0 + 5) = A_col_h;
        end
        dragTable(:, 1) = A_sx ./ sum(A_sx) * 922500.0;
        dragTable(:, 2) = A_sy ./ sum(A_sy) * 922500.0;
        clear L_seg H_seg A_col_h phis_deg A_sx A_sy c_idx p_deg i0 s_idx;
    otherwise
        error('Unsupported dampingVer: %s', cfg.dampingVer);
end

%% 5. Body class (16 bodies, 保持 Body1 = 1,120.10 t 不扣减)
if ~isfield(cfg, 'h5File') || isempty(cfg.h5File)
    cfg.h5File = 'futi_16body.h5';
end
if ~isfield(cfg, 'mostDataDir') || isempty(cfg.mostDataDir)
    cfg.mostDataDir = 'mostData';
end
for i = 1:16
    body(i) = bodyClass(cfg.h5File); %#ok<SAGROW>
    body(i).mass            = bodyMass(i);
    body(i).inertia         = bodyInertiaDiag(i,:);
    body(i).inertiaProducts = bodyInertiaProducts(i,:);
    body(i).quadDrag.drag   = diag(dragTable(i,:));
end

%% 6. Wind & Windturbine class (MOST IEA 15 MW)
wind = windClass();
switch lower(cfg.windMode)
    case 'still'
        wind.constantWindFlag = 1;
        wind.modules          = [0 0];
        wind.directions       = [1 0 0; 1 0 0];
    case 'constant'
        wind.constantWindFlag = 1;
        wind.modules          = [cfg.windSpeed cfg.windSpeed];
        wind.directions       = [1 0 0; 1 0 0];
    case 'turbulent'
        wind.constantWindFlag = 0;
        wind.windDataFile     = fullfile(cfg.mostDataDir, 'turbSim', sprintf('WIND_%gmps.mat', cfg.windSpeed));
    otherwise
        error('Unsupported windMode: %s', cfg.windMode);
end

load(fullfile(cfg.mostDataDir, 'windTurbine', 'control', 'SteadyStates_IEA15MW.mat'));
windTurbine(1) = windTurbineClass('IEA15MW');
windTurbine(1).aeroLoadsType = cfg.aeroLoadsType;
windTurbine(1).control       = 0;
if strcmpi(cfg.windMode, 'still') || cfg.windSpeed <= 0
    windTurbine(1).omega0     = 0;
    windTurbine(1).bladepitch0 = 0;
    windTurbine(1).GenTorque0 = 0;
else
    windTurbine(1).omega0     = interp1(SteadyStates.ROSCO.SS.WINDSPEED, SteadyStates.ROSCO.SS.ROTSPD, cfg.windSpeed);
    windTurbine(1).bladepitch0 = interp1(SteadyStates.ROSCO.SS.WINDSPEED, SteadyStates.ROSCO.SS.BLADEPITCH, cfg.windSpeed);
    windTurbine(1).GenTorque0 = interp1(SteadyStates.ROSCO.SS.WINDSPEED, SteadyStates.ROSCO.SS.TORQUE, cfg.windSpeed);
end
windTurbine(1).aeroLoadsName = cfg.aeroLoadsName;
windTurbine(1).turbineName   = fullfile(cfg.mostDataDir, 'windTurbine', 'turbine_properties', 'Properties_IEA15MW.mat');
windTurbine(1).bladeDataName = fullfile(cfg.mostDataDir, 'windTurbine', 'turbine_properties', 'Bladedata_IEA15MW.mat');
windTurbine(1).controlName   = fullfile(cfg.mostDataDir, 'windTurbine', 'control', 'Control_IEA15MW.mat');
windTurbine(1).offset_plane  = [0 0];
windTurbine(1).YawControlFlag = 0;

%% 7. Constraint class (15 道局部界面 + 接地 Constraint16)
% 各链方位角: 180° (C1..5), 60° (C6..10), 300° (C11..15)
% 局部坐标系: x' 沿链径向向外, y' 水平横向, z' 竖直向上
chainAzimuthDeg = [repmat(180, 1, 5), repmat(60, 1, 5), repmat(300, 1, 5)];
for i = 1:15
    phi = chainAzimuthDeg(i);
    constraint(i) = constraintClass(['Constraint' num2str(i)]); %#ok<SAGROW>
    constraint(i).location      = constraintPair(i, 3:5);
    constraint(i).orientation.z = [0 0 1];
    constraint(i).orientation.y = [-sind(phi) cosd(phi) 0];
end
constraint(16) = constraintClass('Constraint16');
constraint(16).location = [0 0 0];

%% 8. Mooring class (3 个单线 MooringNLStatic 分别挂回 Body6 / Body11 / Body16)
% 导缆孔半径 r = 58.0 m, z = -14.0 m; 锚泊半径 r = 837.0 m, 海床 z = -depth (-inf 自动替换)
moorAzDeg = [180, 60, 300];
rFair     = 58.0;
zFair     = -14.0;
rAnchor   = 837.0;
for m = 1:3
    phi = moorAzDeg(m);
    pFair   = [rFair   * cosd(phi), rFair   * sind(phi), zFair];
    pAnchor = [rAnchor * cosd(phi), rAnchor * sind(phi), -inf];
    mooring(m) = mooringClass(sprintf('mooring%d', m)); %#ok<SAGROW>
    mooring(m).location = [0 0 0];
    mooring(m).nonlinearStaticData = struct(...
        'flag',          1, ...
        'd',             0.333, ...
        'L',             850, ...
        'linearMassAir', 685, ...
        'nLines',        1, ...
        'nodes',         [pFair; pAnchor]', ...
        'EA',            3.27e9, ...
        'CB',            1, ...
        'MaxIter',       150, ...
        'TolFun',        1e-5, ...
        'TolX',          1e-5, ...
        'HV0_try',       [1e6 2e6]);
end
