%% run_float8_matrix.m
% Float8 Stage 3-4 Master Execution Script (Task Plan v3.1, Windows MATLAB R2025a)
%
% Runs:
%   0) Pre-check: verifies megafloat_8body.h5 excitation amplitudes vs .AH1 FORCERAO
%   1) Gate 1 (float8_run_still_gate = true): V0_Still (zero external force,
%      noWaveCIC, verifies |Heave(t>=40)| < 0.1 mm and |My| ~ 0)
%   2) Matrix (float8_run_full_matrix = true): all 16 regular-wave cases
%      across V1_WL02..V5_WL10, V6_Mech_Hinge0, Groups A / B1 / B2 / C, and A_SW
%   3) Automatically calls postprocess_float8('float8_results')
%
% USAGE (in Float8 MATLAB working dir containing .h5, .slx, .m):
%   >> build_SModel_megafloat8   % once to generate SModel_megafloat8_*.slx
%   >> run_float8_matrix
%
% Note: Executes `wecSim` directly in the top-level script (base workspace)
% so Simulink SrcWorkspace resolution matches WEC-Sim / Simscape rules.

%% ==================== 0. Execution Switches ====================
float8_run_h5_check    = true;
float8_run_still_gate  = true;
float8_run_full_matrix = false;   % Run V0_Still & H5 phase diagnostic first; set true for full matrix
float8_run_postprocess = true;
float8_skip_existing   = true;

float8_dt              = 0.0005;  % [s] fixed ode4 step (plan v3.1: 0.0005 or 0.001)
float8_dtOut           = 0.01;    % [s] 100 Hz output sampling

%% ==================== 1. Pre-flight Checks & Backup ====================
assert(isfile('megafloat_8body.h5'), 'Missing megafloat_8body.h5');
assert(isfile('megafloat_8body.AH1'), 'Missing megafloat_8body.AH1');
assert(isfile('SModel_megafloat8_gimbal.slx') && isfile('SModel_megafloat8_revolute.slx'), ...
    'Missing Simulink models. Run build_SModel_megafloat8 first.');
assert(isfile('wecSimInputFile_float8.m'), 'Missing wecSimInputFile_float8.m');

f8_resDir = 'float8_results';
if ~isfolder(f8_resDir)
    mkdir(f8_resDir);
end

if float8_run_h5_check
    f8_h5Chk = f8_verify_h5_vs_ah1('megafloat_8body.h5', 'megafloat_8body.AH1');
    fprintf('[H5 vs AH1] Max amp rel diff = %.4f%% | Phase diff (kFin / kInf) = %.3f / %.3f deg | Max K33 rel diff = %.4f%%\n', ...
        f8_h5Chk.maxAmpRelErrPct, f8_h5Chk.maxPhaseDegErrFin, f8_h5Chk.maxPhaseDegErrInf, f8_h5Chk.maxK33RelErrPct);
    fprintf('  Worst kFin point: Body %d, dof %d, w=%.4f rad/s (errFin=%.3f deg, errInf=%.3f deg)\n', ...
        f8_h5Chk.worstFinBody, f8_h5Chk.worstFinDof, f8_h5Chk.worstFinW, f8_h5Chk.maxPhaseDegErrFin, f8_h5Chk.worstFinInfErr);
    f8_print_readaqwa_phase_lines();
    assert(f8_h5Chk.maxAmpRelErrPct < 0.5 && f8_h5Chk.maxK33RelErrPct < 0.5, ...
        'H5 vs AH1 amplitude or K33 consistency check exceeded 0.5%%!');
    if min(f8_h5Chk.maxPhaseDegErrFin, f8_h5Chk.maxPhaseDegErrInf) >= 0.5
        warning('H5 vs AH1 phase diff (%.3f / %.3f deg) >= 0.5 deg; review diagnostic output above before full wave runs.', ...
            f8_h5Chk.maxPhaseDegErrFin, f8_h5Chk.maxPhaseDegErrInf);
    end
    clear f8_h5Chk;
end

f8_origInputBak = '';
if isfile('wecSimInputFile.m')
    f8_origInputBak = 'wecSimInputFile_backup_before_float8.m';
    copyfile('wecSimInputFile.m', f8_origInputBak);
end
f8_cleanup = onCleanup(@() f8_restore_env(f8_origInputBak));
copyfile('wecSimInputFile_float8.m', 'wecSimInputFile.m');

%% ==================== 2. Build Case Queue ====================
f8_queue = f8_build_case_queue(float8_dt, float8_dtOut, float8_run_still_gate, float8_run_full_matrix);
fprintf('[Queue] Prepared %d simulation cases.\n', numel(f8_queue));

%% ==================== 3. Run Cases in Base Workspace ====================
for f8_iq = 1:numel(f8_queue)
    f8_item = f8_queue(f8_iq);
    f8_matPath = fullfile(f8_resDir, [f8_item.name '.mat']);
    if float8_skip_existing && isfile(f8_matPath)
        f8_cached = load(f8_matPath);
        if isfield(f8_cached, 'cfg') && f8_cfg_matches(f8_cached.cfg, f8_item.cfg)
            fprintf('[Skip %d/%d] %s matches existing config (%s)\n', ...
                f8_iq, numel(f8_queue), f8_item.name, f8_matPath);
            if strcmp(f8_item.name, 'V0_Still_A')
                f8_check_still_gate(f8_cached);
            end
            clear f8_cached f8_matPath;
            continue;
        end
        clear f8_cached;
    end
    clear f8_matPath;

    cfg = f8_item.cfg;
    save('float8_case_cfg.mat', 'cfg');
    clear simOut flexAngle1_out flexAngle2_out flexAngle3_out flexAngle4_out ...
          flexAngle5_out flexAngle6_out flexAngle7_out;

    fprintf('\n[Run %d/%d] %s | group=%s | fluid=%s | slx=%s | wave=%s (A=%.2fm, T=%.2fs) | Ky1=%.3e | dt=%.1e | end=%.0fs\n', ...
        f8_iq, numel(f8_queue), f8_item.name, cfg.group, cfg.fluidMode, cfg.slxFile, ...
        cfg.waveType, cfg.waveAmp, cfg.wavePeriod, cfg.hinge1Ky, cfg.dt, cfg.endTime);

    f8_t0 = tic;
    wecSim;
    f8_elapsed = toc(f8_t0);

    f8_res = f8_save_case_result(f8_item.name, cfg, f8_elapsed, output, f8_resDir);
    if strcmp(f8_item.name, 'V0_Still_A')
        f8_check_still_gate(f8_res);
    end
end

%% ==================== 4. Post-process ====================
if float8_run_postprocess
    postprocess_float8(f8_resDir);
end
fprintf('\n[DONE] Float8 Stage 3-4 batch execution finished.\n');

%% ==================== Local Helpers ====================
function q = f8_build_case_queue(dtVal, dtOutVal, runStill, runMatrix)
    q = struct('name', {}, 'cfg', {});
    kyRef = 4.835e11 / 37.5; % 1.289333e10 N*m/rad

    base = struct();
    base.group       = 'A';
    base.fluidMode   = 'FW';
    base.slxFile     = 'SModel_megafloat8_gimbal.slx';
    base.h5File      = 'megafloat_8body.h5';
    base.solver      = 'ode4';
    base.simuMode    = 'normal';
    base.endTime     = 150.0;
    base.rampTime    = 20.0;
    base.dt          = dtVal;
    base.dtOut       = dtOutVal;
    base.cicDt       = 0.1;
    base.cicEndTime  = 80.0;
    base.waveType    = 'regular';
    base.waveAmp     = 1.0;
    base.wavePeriod  = 8.79;
    base.waveDir     = 0.0;
    base.hinge1Ky    = kyRef;
    base.hingeRestKy = kyRef;
    base.hingeKxz    = 1.0e12;
    base.horizK      = [5.0e4, 5.0e4, 5.0e6];
    base.horizC      = [5.0e4, 5.0e4, 5.0e6];

    if runStill
        c0 = base;
        c0.waveType = 'noWaveCIC';
        c0.waveAmp  = 0.0;
        c0.rampTime = 0.0;
        c0.endTime  = 80.0;
        q(end+1) = struct('name', 'V0_Still_A', 'cfg', c0);
    end

    if ~runMatrix
        return;
    end

    % V1_WL02 (lam_inf/L=0.2, T=6.20s): A, B1, B2
    for grp = {'A', 'B1', 'B2'}
        c = base; c.group = grp{1}; c.wavePeriod = 6.20; c.endTime = 150.0;
        q(end+1) = struct('name', ['V1_WL02_' grp{1}], 'cfg', c); %#ok<AGROW>
    end

    % V2_WL04 (lam_inf/L=0.4, T=8.79s): A, B1, B2, C (Revolute), A_SW (9225t)
    for grp = {'A', 'B1', 'B2'}
        c = base; c.group = grp{1}; c.wavePeriod = 8.79; c.endTime = 150.0;
        q(end+1) = struct('name', ['V2_WL04_' grp{1}], 'cfg', c); %#ok<AGROW>
    end
    cC = base; cC.group = 'C'; cC.slxFile = 'SModel_megafloat8_revolute.slx'; cC.wavePeriod = 8.79; cC.endTime = 150.0;
    q(end+1) = struct('name', 'V2_WL04_C', 'cfg', cC);

    cSW = base; cSW.group = 'A'; cSW.fluidMode = 'SW'; cSW.wavePeriod = 8.79; cSW.endTime = 150.0;
    q(end+1) = struct('name', 'V2_WL04_A_SW', 'cfg', cSW);

    % V3_WL06 (lam_inf/L=0.6, T=10.74s): A, B1, B2
    for grp = {'A', 'B1', 'B2'}
        c = base; c.group = grp{1}; c.wavePeriod = 10.74; c.endTime = 150.0;
        q(end+1) = struct('name', ['V3_WL06_' grp{1}], 'cfg', c); %#ok<AGROW>
    end

    % V4_WL08 (lam_inf/L=0.8, T=12.40s) & V5_WL10 (1.0, T=13.86s): A
    c4 = base; c4.group = 'A'; c4.wavePeriod = 12.40; c4.endTime = 160.0;
    q(end+1) = struct('name', 'V4_WL08_A', 'cfg', c4);

    c5 = base; c5.group = 'A'; c5.wavePeriod = 13.86; c5.endTime = 160.0;
    q(end+1) = struct('name', 'V5_WL10_A', 'cfg', c5);

    % V6_Mech_Hinge0 (Ky1 = 0, T=8.79s): A, B1, B2
    for grp = {'A', 'B1', 'B2'}
        c = base; c.group = grp{1}; c.wavePeriod = 8.79; c.hinge1Ky = 0.0; c.endTime = 150.0;
        q(end+1) = struct('name', ['V6_Mech_Hinge0_' grp{1}], 'cfg', c); %#ok<AGROW>
    end
end

function res = f8_save_case_result(caseName, cfg, elapsed, output, resDir)
    t = output.bodies(1).time(:);
    nt = numel(t);
    pos = zeros(nt, 6, 8);
    cg0 = zeros(8, 3);
    for b = 1:8
        pos(:, :, b) = output.bodies(b).position;
        if (isstruct(output.bodies(b)) && isfield(output.bodies(b), 'centerGravity')) || ...
           (~isstruct(output.bodies(b)) && isprop(output.bodies(b), 'centerGravity'))
            cg0(b, :) = reshape(output.bodies(b).centerGravity(1:3), 1, 3);
        else
            cg0(b, :) = [-131.25 + 37.5 * (b - 1), 0.0, 0.0];
        end
    end

    conForces = zeros(nt, 6, 8);
    for ic = 1:8
        conForces(:, :, ic) = output.constraints(ic).forceConstraint;
    end

    flexAngles = f8_collect_flex_angles(nt, strcmpi(cfg.group, 'C'));

    res = struct();
    res.caseName   = caseName;
    res.cfg        = cfg;
    res.elapsedSec = elapsed;
    res.t          = t;
    res.pos        = pos;
    res.cg0        = cg0;
    res.conForces  = conForces;
    res.flexAngles = flexAngles;

    outFile = fullfile(resDir, [caseName '.mat']);
    save(outFile, '-struct', 'res');
    c8Max = max(abs(conForces(:, [3, 4, 5], 8)), [], 'all');
    fprintf('[Saved %s] elapsed=%.1fs | C8(Fz/Mx/My)Max=%.2e\n', outFile, elapsed, c8Max);
end

function f8_check_still_gate(res)
    mask = res.t >= max(30.0, res.t(end) - 20.0);
    heave = squeeze(res.pos(mask, 3, :)) - reshape(res.cg0(:, 3), 1, 8);
    pitch = squeeze(res.pos(mask, 5, :));
    maxHeaveMm = max(abs(heave(:))) * 1e3;
    maxPitchDeg = max(abs(pitch(:))) * 180 / pi;
    maxMy = max(abs(res.conForces(mask, 5, 1:7)), [], 'all');
    maxC8Vert = max(abs(res.conForces(mask, [3, 4, 5], 8)), [], 'all');
    fprintf('[GATE V0_Still] Max|Heave(t>=%.0fs)| = %.4f mm (<0.1mm) | Max|Pitch| = %.5f deg | Max|My| = %.3f N*m | C8_vert = %.3e\n', ...
        res.t(find(mask, 1)), maxHeaveMm, maxPitchDeg, maxMy, maxC8Vert);
    assert(maxHeaveMm < 0.1, 'V0_Still Redline 1 failed: max|Heave| = %.4f mm >= 0.1 mm!', maxHeaveMm);
    assert(maxC8Vert < 1.0, 'Constraint8 vertical/pitch restraint non-zero (%.3e)!', maxC8Vert);
end

function angs = f8_collect_flex_angles(nt, isRevolute)
    nCol = 3;
    if isRevolute
        nCol = 1;
    end
    tmp = zeros(nt, nCol, 7);
    foundAny = false;
    hasSimOut = evalin('base', 'exist(''simOut'', ''var'')');
    for ic = 1:7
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
        if size(data, 1) == nt
            if isRevolute
                tmp(:, 1, ic) = data(:, 1);
            elseif size(data, 2) >= 3
                tmp(:, :, ic) = data(:, 1:3);
            end
        end
    end
    if foundAny
        angs = tmp;
    else
        angs = [];
    end
end

function chk = f8_verify_h5_vs_ah1(h5File, ah1File)
    rhoH5 = double(h5read(h5File, '/simulation_parameters/rho')); rho = rhoH5(1);
    gH5   = double(h5read(h5File, '/simulation_parameters/g'));   g   = gH5(1);
    hH5   = double(h5read(h5File, '/simulation_parameters/water_depth')); h = hH5(1);
    wH5   = double(h5read(h5File, '/simulation_parameters/w'));   w = wH5(:);
    thH5  = double(h5read(h5File, '/simulation_parameters/wave_dir')); th = thH5(:);
    nf = numel(w); nd = numel(th);
    rg = rho * g;

    % Parse COG, HYDSTIFFNESS, and FORCERAO from AH1
    lines = splitlines(fileread(ah1File));
    idxCog  = find(strcmp(strtrim(lines), 'COG'), 1);
    idxHs   = find(strcmp(strtrim(lines), 'HYDSTIFFNESS'), 1);
    idxFrc  = find(strcmp(strtrim(lines), 'FORCERAO'), 1);
    cogAh1 = zeros(8, 3);
    for b = 1:8
        toks = str2double(strsplit(strtrim(lines{idxCog + b})));
        cogAh1(b, :) = toks(2:4);
    end
    k33Ah1 = zeros(8, 1);
    for b = 1:8
        r3 = str2double(strsplit(strtrim(lines{idxHs + (b - 1)*6 + 3})));
        k33Ah1(b) = r3(3);
    end

    fAh1 = zeros(8, nd, nf, 6);
    cur = idxFrc + 1;
    while cur < numel(lines)
        s = strtrim(lines{cur});
        if isempty(s)
            cur = cur + 1; continue;
        end
        v1 = str2double(strsplit(s));
        if numel(v1) < 9 || any(isnan(v1(1:3)))
            break;
        end
        v2 = str2double(strsplit(strtrim(lines{cur + 1})));
        b = v1(1); d = v1(2); wf = v1(3);
        amps = v1(4:9); ph = deg2rad(v2(1:6));
        fAh1(b, d, wf, :) = amps .* exp(1i * ph);
        cur = cur + 2;
    end

    % Finite-depth & infinite-depth wavenumbers
    kFin = zeros(nf, 1);
    kInf = w.^2 / g;
    for kf = 1:nf
        kk = kInf(kf);
        for it = 1:30
            fk = g * kk * tanh(kk * h) - w(kf)^2;
            dfk = g * (tanh(kk * h) + kk * h / cosh(kk * h)^2);
            kk = kk - fk / dfk;
        end
        kFin(kf) = kk;
    end

    i0 = find(abs(th - 0.0) < 1e-6, 1);
    maxAmpErr = 0.0;
    maxPhFin  = 0.0;
    maxPhInf  = 0.0;
    maxK33Err = 0.0;
    worstFinBody = 0; worstFinDof = 0; worstFinW = 0.0; worstFinInfErr = 0.0;

    for b = 1:8
        re = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/excitation/re', b)));
        im = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/excitation/im', b)));
        Kh5 = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b)));
        maxK33Err = max(maxK33Err, abs(Kh5(3,3)*rg - k33Ah1(b)) / k33Ah1(b) * 100);

        if size(re, 1) == 6
            Fh5_c = (re + 1i * im) * rg; % [6, nd, nf]
            Fh5_0 = squeeze(Fh5_c(:, i0, :)).'; % [nf, 6]
        else
            Fh5_c = permute(re + 1i * im, [3, 2, 1]) * rg; % [nf, nd, 6] -> [6, nd, nf]
            Fh5_0 = squeeze(Fh5_c(:, i0, :)).';
        end

        Fref_0 = squeeze(fAh1(b, i0, :, :)); % [nf, 6]
        for dof = [3, 5]
            mask = abs(Fref_0(:, dof)) > 0.05 * max(abs(Fref_0(:, dof)));
            ampErr = abs(abs(Fh5_0(mask, dof)) - abs(Fref_0(mask, dof))) ./ abs(Fref_0(mask, dof)) * 100;
            maxAmpErr = max(maxAmpErr, max(ampErr));

            FrecFin = conj(Fh5_0(:, dof)) .* exp(-1i * (kFin .* cogAh1(b, 1)));
            FrecInf = conj(Fh5_0(:, dof)) .* exp(-1i * (kInf .* cogAh1(b, 1)));
            phFinVec = abs(angle(FrecFin(mask) ./ Fref_0(mask, dof))) * 180 / pi;
            phInfVec = abs(angle(FrecInf(mask) ./ Fref_0(mask, dof))) * 180 / pi;
            [mFin, iM] = max(phFinVec);
            if mFin > maxPhFin
                maxPhFin = mFin;
                wMasked = w(mask);
                worstFinBody = b;
                worstFinDof = dof;
                worstFinW = wMasked(iM);
                worstFinInfErr = phInfVec(iM);
            end
            maxPhInf = max(maxPhInf, max(phInfVec));
        end
    end

    chk = struct('maxAmpRelErrPct', maxAmpErr, 'maxPhaseDegErrFin', maxPhFin, ...
                 'maxPhaseDegErrInf', maxPhInf, 'maxK33RelErrPct', maxK33Err, ...
                 'worstFinBody', worstFinBody, 'worstFinDof', worstFinDof, ...
                 'worstFinW', worstFinW, 'worstFinInfErr', worstFinInfErr);
end

function f8_print_readaqwa_phase_lines()
    p = which('readAQWA');
    if isempty(p) || ~isfile(p)
        fprintf('  [diag] readAQWA.m path not readable.\n');
        return;
    end
    fprintf('  [diag] Inspecting %s (wave number / excitation phase lines):\n', p);
    txt = splitlines(fileread(p));
    for i = 1:numel(txt)
        l = txt{i};
        if ~isempty(regexp(l, '(ex_re|ex_im|ex_ph|tanh|waveNumber|calcWave|\.k\b|cg\(|FORCERAO)', 'once'))
            fprintf('    L%4d: %s\n', i, strtrim(l));
        end
    end
end

function ok = f8_cfg_matches(a, b)
    keys = {'group','fluidMode','slxFile','solver','endTime','rampTime','dt','dtOut', ...
            'waveType','waveAmp','wavePeriod','waveDir','hinge1Ky','hingeRestKy','hingeKxz'};
    ok = true;
    for i = 1:numel(keys)
        k = keys{i};
        if ~isfield(a, k) || ~isfield(b, k) || ~isequal(a.(k), b.(k))
            ok = false; return;
        end
    end
end

function f8_restore_env(bakFile)
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    end
    if isfile('float8_case_cfg.mat')
        delete('float8_case_cfg.mat');
    end
end
