%% diag_float8_v1_blowup.m
% Self-contained 1-pass MATLAB diagnostic for Float8 V1_WL02_A divergence
% (aborted at t = 0.21975 s, Constraint8 Bushing_Joint.Px.v non-finite derivative).
%
% Checks ALL 4 hypotheses in one ~30 s run and logs output to:
%   diag_float8_v1_blowup_log.txt
%
% USAGE (on Windows MATLAB in Float8 folder containing .h5 & .slx):
%   >> diag_float8_v1_blowup

clearvars -except ans; clc;

logFile = 'diag_float8_v1_blowup_log.txt';
if isfile(logFile)
    delete(logFile);
end
diary(logFile);

origInputBak = '';
if isfile('wecSimInputFile.m')
    origInputBak = 'wecSimInputFile_backup_before_diag.m';
    copyfile('wecSimInputFile.m', origInputBak);
end
tmpVarSlx = 'SModel_megafloat8_gimbal_diagvar_tmp.slx';
diagCleanup = onCleanup(@() f8_diag_cleanup(origInputBak, tmpVarSlx));

fprintf('========================================================================\n');
fprintf('Float8 V1_WL02_A Blowup Diagnostic | %s | MATLAB %s\n', ...
    datestr(now, 'yyyy-mm-dd HH:MM:SS'), version);
fprintf('Working dir: %s\n', pwd);
fprintf('========================================================================\n\n');

assert(isfile('megafloat_8body.h5'), 'Missing megafloat_8body.h5');
assert(isfile('SModel_megafloat8_gimbal.slx'), 'Missing SModel_megafloat8_gimbal.slx');
assert(isfile('wecSimInputFile_float8.m'), 'Missing wecSimInputFile_float8.m');

%% ==================== STEP A: Check megafloat_8body.h5 (M + A_inf, b2b, IRFs) ====================
fprintf('--- STEP A: H5 Mass + Infinite-Frequency Added Mass & b2b Spectral Analysis ---\n');
h5File = 'megafloat_8body.h5';
rhoH5 = double(h5read(h5File, '/simulation_parameters/rho'));
gH5   = double(h5read(h5File, '/simulation_parameters/g'));
wH5   = double(h5read(h5File, '/simulation_parameters/w'));
hH5   = double(h5read(h5File, '/simulation_parameters/water_depth'));
fprintf('H5 sim params: rho=%.2f, g=%.5f, water_depth=%.2f m, nFreq=%d [%.4f..%.4f rad/s]\n', ...
    rhoH5(1), gH5(1), hH5(1), numel(wH5), min(wH5), max(wH5));

AinfNorm = zeros(48, 48);
KhydNorm = zeros(48, 48);
hasNaNOrInfH5 = false;
maxExK = 0; maxRaK = 0;
for b = 1:8
    Ab = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/added_mass/inf_freq', b)));
    if size(Ab, 1) == 48 && size(Ab, 2) == 6
        Ab = Ab';
    end
    AinfNorm((b-1)*6 + (1:6), :) = Ab;

    Kb = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b)));
    KhydNorm((b-1)*6 + (1:6), (b-1)*6 + (1:6)) = Kb;

    try
        raK = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/radiation_damping/impulse_response_fun/K', b)));
        exK = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/excitation/impulse_response_fun/f', b)));
        if any(~isfinite(raK(:))) || any(~isfinite(exK(:)))
            hasNaNOrInfH5 = true;
        end
        maxRaK = max(maxRaK, max(abs(raK(:))));
        maxExK = max(maxExK, max(abs(exK(:))));
    catch
    end
end
if any(~isfinite(AinfNorm(:))) || any(~isfinite(KhydNorm(:)))
    hasNaNOrInfH5 = true;
end
fprintf('H5 finiteness check: hasNaNOrInf=%d | max|ra_K_norm|=%.3e | max|ex_K_norm|=%.3e\n', ...
    hasNaNOrInfH5, maxRaK, maxExK);

% Freshwater mass & added mass (rho = 1000 kg/m^3)
rhoFW = 1000.0;
mSeg  = 1.1250e6;
ISeg  = [3.3788e8, 1.3221e8, 4.6934e8];
Mseg  = diag([mSeg, mSeg, mSeg, ISeg]);
M_all = kron(eye(8), Mseg);

Ainf_FW  = AinfNorm * rhoFW;
asymRel  = max(abs(Ainf_FW - Ainf_FW'), [], 'all') / max(abs(Ainf_FW), [], 'all');
Ainf_sym = 0.5 * (Ainf_FW + Ainf_FW');
Mtot     = M_all + Ainf_sym;
evMtot   = sort(real(eig(Mtot)));

fprintf('48x48 M+Ainf (FW): symRelErr=%.3e | min(eig)=%.4e | max(eig)=%.4e | nEig<=0=%d\n', ...
    asymRel, min(evMtot), max(evMtot), sum(evMtot <= 0));
if any(evMtot <= 0)
    fprintf('  Non-positive eigenvalues of M+Ainf: ');
    fprintf('%.3e ', evMtot(evMtot <= 0));
    fprintf('\n');
end

% Check b2b acceleration feedback spectral radius:
%   Block-diagonal split (self 6x6 per body in Simscape, off-diagonal 6x6 blocks in b2b force)
D_blk   = zeros(48, 48);
Off_blk = Ainf_FW;
for b = 1:8
    idx = (b-1)*6 + (1:6);
    D_blk(idx, idx)   = Mseg + Ainf_FW(idx, idx);
    Off_blk(idx, idx) = 0;
end
rho_b2b_blk = max(abs(eig(D_blk \ Off_blk)));

% Pure diagonal split (6 DOFs uncoupled in diagonal vs all off-diagonal A_inf)
D_diag   = diag(diag(M_all + Ainf_FW));
Off_diag = Ainf_FW - diag(diag(Ainf_FW));
rho_b2b_diag = max(abs(eig(D_diag \ Off_diag)));

fprintf('b2b iteration spectral radius: blkdiag rho((M+A_ii)^-1 A_ij)=%.4f | scalar-diag rho=%.4f\n', ...
    rho_b2b_blk, rho_b2b_diag);

dofNames = {'Surge', 'Sway', 'Heave', 'Roll', 'Pitch', 'Yaw'};
for d = 1:6
    idx = d:6:48;
    Md  = M_all(idx, idx);
    Ad  = Ainf_sym(idx, idx);
    AdRaw = Ainf_FW(idx, idx);
    evD = eig(Md + Ad);
    D1  = Md + diag(diag(AdRaw));
    Off1 = AdRaw - diag(diag(AdRaw));
    rho1 = max(abs(eig(D1 \ Off1)));
    fprintf('  DOF %d (%-5s): min(M+A)=%.3e, max(M+A)=%.3e, min(eig)=%.3e, b2b_rho=%.4f, |A_ii|/|M|=%.2f\n', ...
        d, dofNames{d}, min(diag(Md + AdRaw)), max(diag(Md + AdRaw)), min(evD), rho1, mean(abs(diag(AdRaw))) / Md(1,1));
end

%% ==================== STEP B: Inspect Simulink & Simscape Solver Config ====================
fprintf('\n--- STEP B: Inspect SModel_megafloat8_gimbal.slx Solver & Joint Settings ---\n');
sys = 'SModel_megafloat8_gimbal';
if bdIsLoaded(sys), close_system(sys, 0); end
load_system(sys);
fprintf('Simulink: SolverType=%s, Solver=%s, FixedStep=%s, SimscapeLogType=%s\n', ...
    get_param(sys, 'SolverType'), get_param(sys, 'Solver'), ...
    get_param(sys, 'FixedStep'), get_param(sys, 'SimscapeLogType'));

% Inspect Solver Configuration inside Global Reference Frame / model
scBlks = find_system(sys, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
    'RegExp', 'on', 'ReferenceBlock', 'nesl_utility/Solver Configuration');
if isempty(scBlks)
    scBlks = find_system(sys, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
        'RegExp', 'on', 'Name', 'Solver Configuration');
end
fprintf('Found %d Simscape Solver Configuration block(s):\n', numel(scBlks));
for k = 1:numel(scBlks)
    sc = scBlks{k};
    try
        fprintf('  [%d] %s\n', k, sc);
        fprintf('      UseLocalSolver=%s, LocalSolverChoice=%s, LocalSolverSampleTime=%s, DoFixedCost=%s\n', ...
            get_param(sc, 'UseLocalSolver'), get_param(sc, 'LocalSolverChoice'), ...
            get_param(sc, 'LocalSolverSampleTime'), get_param(sc, 'DoFixedCost'));
        fprintf('      ResidualTolerance=%s, MaxNonlinIter=%s, ConsistencyTolerance=%s\n', ...
            get_param(sc, 'ResidualTolerance'), get_param(sc, 'MaxNonlinIter'), ...
            get_param(sc, 'ConsistencyTolerance'));
    catch ME
        fprintf('      (Param read note: %s)\n', ME.message);
    end
end

try
    bj = [sys '/Constraint8/CONSTRAINT (Bushing Joint)'];
    fprintf('Constraint8 Bushing Joint: JointMode=%s, PxK=%s, PxC=%s, PzK=%s, RxK=%s\n', ...
        get_param(bj, 'JointMode'), get_param(bj, 'PxSpringStiffness'), ...
        get_param(bj, 'PxDampingCoefficient'), get_param(bj, 'PzSpringStiffness'), ...
        get_param(bj, 'RxSpringStiffness'));
catch ME
    fprintf('Constraint8 inspect error: %s\n', ME.message);
end
close_system(sys, 0);

%% ==================== STEP C: Write wrapper wecSimInputFile.m & Run 6 Fast Ablations ====================
fprintf('\n--- STEP C: Fast 2.5 s Ablations of V1_WL02_A (regular A=1.0m, T=6.20s) ---\n');
wrapperCode = {
    '% Auto-generated diagnostic wrapper by diag_float8_v1_blowup.m'
    'wecSimInputFile_float8;'
    'if isfile(''float8_diag_override.mat'')'
    '    dOv_ = load(''float8_diag_override.mat'');'
    '    if isfield(dOv_, ''b2b''), simu.b2b = dOv_.b2b; end'
    '    if isfield(dOv_, ''hingeC'')'
    '        hingeC = dOv_.hingeC;'
    '        assignin(''base'', ''hingeC'', hingeC);'
    '    end'
    '    clear dOv_;'
    'end'
    };
fid = fopen('wecSimInputFile.m', 'w');
for ii = 1:numel(wrapperCode)
    fprintf(fid, '%s\n', wrapperCode{ii});
end
fclose(fid);

% Build temp Variable-step model for T1 (ode23t) without touching original .slx
copyfile('SModel_megafloat8_gimbal.slx', tmpVarSlx, 'f');
varSys = 'SModel_megafloat8_gimbal_diagvar_tmp';
if bdIsLoaded(varSys), close_system(varSys, 0); end
load_system(varSys);
set_param(varSys, 'SolverType', 'Variable-step', 'Solver', 'ode23t', ...
    'MaxStep', '0.005', 'RelTol', '1e-4', 'AbsTol', '1e-6');
save_system(varSys);
close_system(varSys, 0);

kyRef = 4.835e11 / 37.5;
baseCfg = struct();
baseCfg.group       = 'A';
baseCfg.fluidMode   = 'FW';
baseCfg.slxFile     = 'SModel_megafloat8_gimbal.slx';
baseCfg.h5File      = 'megafloat_8body.h5';
baseCfg.solver      = 'ode4';
baseCfg.simuMode    = 'normal';
baseCfg.endTime     = 2.5;
baseCfg.rampTime    = 20.0;
baseCfg.dt          = 0.0005;
baseCfg.dtOut       = 0.01;
baseCfg.cicDt       = 0.1;
baseCfg.cicEndTime  = 80.0;
baseCfg.waveType    = 'regular';
baseCfg.waveAmp     = 1.0;
baseCfg.wavePeriod  = 6.20;
baseCfg.waveDir     = 0.0;
baseCfg.hinge1Ky    = kyRef;
baseCfg.hingeRestKy = kyRef;
baseCfg.hingeKxz    = 1.0e12;
baseCfg.horizK      = [5.0e4, 5.0e4, 5.0e6];
baseCfg.horizC      = [5.0e4, 5.0e4, 5.0e6];

tests = {};

% T0: Exact baseline reproduction (expected fail ~0.22 s)
c = baseCfg;
tests{end+1} = struct('name', 'T0_Baseline_ode4_5e4_b2b1_K1e12', 'cfg', c, 'b2b', 1, 'hingeC', zeros(7,3));

% T1: Variable-step stiff solver ode23t (distinguishes fixed-step limit vs true singularity / M+Ainf)
c = baseCfg; c.slxFile = tmpVarSlx; c.solver = 'ode23t'; c.dt = 0.005;
tests{end+1} = struct('name', 'T1_VarStep_ode23t_b2b1_K1e12', 'cfg', c, 'b2b', 1, 'hingeC', zeros(7,3));

% T2: Fixed-step ode4 with 10x smaller step (dt = 5e-5 s)
c = baseCfg; c.dt = 5.0e-5;
tests{end+1} = struct('name', 'T2_SmallDt_ode4_5e5_b2b1_K1e12', 'cfg', c, 'b2b', 1, 'hingeC', zeros(7,3));

% T3: Disable body-to-body radiation/added-mass coupling (b2b = 0) at dt = 5e-4 s
c = baseCfg;
tests{end+1} = struct('name', 'T3_NoB2B_ode4_5e4_b2b0_K1e12', 'cfg', c, 'b2b', 0, 'hingeC', zeros(7,3));

% T4: Keep b2b=1 & Kxz=1e12, add ~1% rotational joint damping
c = baseCfg;
hC4 = repmat([2.0e8, 2.0e7, 2.0e8], 7, 1);
tests{end+1} = struct('name', 'T4_AddHingeDamp_ode4_5e4_b2b1_K1e12', 'cfg', c, 'b2b', 1, 'hingeC', hC4);

% T5: Reduce lock stiffness Kxz from 1e12 -> 1e10 (still ~1000x/order-1 wrt wave period) + ~1% damping
c = baseCfg; c.hingeKxz = 1.0e10;
hC5 = repmat([2.0e7, 2.0e7, 2.0e7], 7, 1);
tests{end+1} = struct('name', 'T5_Kxz1e10_Damp_ode4_5e4_b2b1', 'cfg', c, 'b2b', 1, 'hingeC', hC5);

for it = 1:numel(tests)
    tst = tests{it};
    cfg = tst.cfg;
    save('float8_case_cfg.mat', 'cfg');
    b2b = tst.b2b;
    hingeC = tst.hingeC; %#ok<NASGU>
    save('float8_diag_override.mat', 'b2b', 'hingeC');

    clear simOut output body waves simu constraint flexAngle1_out flexAngle2_out ...
          flexAngle3_out flexAngle4_out flexAngle5_out flexAngle6_out flexAngle7_out;
    fprintf('\n[Test %d/%d] %s ...\n', it, numel(tests), tst.name);
    tStart = tic;
    try
        wecSim;
        elapsed = toc(tStart);
        p1 = output.bodies(1).position;
        tVec = output.bodies(1).time;
        maxPx = max(abs(p1(:, 1)));
        maxPz = max(abs(p1(:, 3)));
        maxRy = max(abs(rad2deg(p1(:, 5))));
        fprintf('  [PASS] elapsed=%.1fs | tEnd=%.3fs | max|Px1|=%.3e m | max|Pz1|=%.3e m | max|Pitch1|=%.4f deg\n', ...
            elapsed, tVec(end), maxPx, maxPz, maxRy);
    catch ME
        elapsed = toc(tStart);
        msgOneLine = strrep(strrep(ME.message, newline, ' | '), sprintf('\r'), '');
        fprintf('  [FAIL] elapsed=%.1fs | err=%s\n', elapsed, msgOneLine);
    end
end

fprintf('\n=== Diagnostic Finished. Please copy diag_float8_v1_blowup_log.txt or screenshot output. ===\n');

%% ==================== Cleanup Helper ====================
function f8_diag_cleanup(bakFile, tmpVarSlx)
    try diary('off'); catch, end
    for fn = {'float8_case_cfg.mat', 'float8_diag_override.mat'}
        if isfile(fn{1}), delete(fn{1}); end
    end
    if isfile(tmpVarSlx)
        [~, nm] = fileparts(tmpVarSlx);
        if bdIsLoaded(nm), close_system(nm, 0); end
        delete(tmpVarSlx);
    end
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    elseif isfile('wecSimInputFile.m')
        txt = fileread('wecSimInputFile.m');
        if contains(txt, 'diag_float8_v1_blowup')
            copyfile('wecSimInputFile_float8.m', 'wecSimInputFile.m');
        end
    end
end
