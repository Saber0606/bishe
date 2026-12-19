%% check_float8_cic_vs_reg.m
% Fast zero-AQWA-rerun diagnostic for Float8:
% Isolates whether the ~0.05-0.07 W-shaped RAO difference between WEC-Sim
% `regularCIC` and exact frequency-domain `AH1` (which closely matches
% Yago & Endo 1996 Cal.) comes from:
%   1) `regularCIC` convolution/A_inf truncation (comparing `waveType='regular'`
%      exact single-frequency A(w), B(w) vs `regularCIC`), OR
%   2) `cicEndTime` / `cicDt` settings (80 s / 0.1 s -> 100 s / 0.05 s).
%
% Also reads `megafloat_8body_hydro.mat` (if present) to directly print the
% exact Ogilvie reconstruction error of `A33(w)` and `B33(w)` in WEC-Sim's H5!
%
% USAGE (Windows MATLAB R2025a in E:\S\科研\毕设\model\Float8):
%   >> check_float8_cic_vs_reg
%
% Outputs:
%   - check_float8_cic_vs_reg_log.txt
%   - check_float8_cic_vs_reg_results.mat
% Does NOT overwrite float8_results/*.mat.

f8c_logFile = 'check_float8_cic_vs_reg_log.txt';
if isfile(f8c_logFile), delete(f8c_logFile); end
diary(f8c_logFile);

f8c_origBak = '';
if isfile('wecSimInputFile.m')
    f8c_origBak = 'wecSimInputFile_backup_before_chk.m';
    copyfile('wecSimInputFile.m', f8c_origBak);
end
f8c_cleanup = onCleanup(@() f8c_restore(f8c_origBak));

fprintf('========================================================================\n');
fprintf('Float8 regular vs regularCIC Error-Source Check | %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
fprintf('MATLAB %s | Dir: %s\n', version, pwd);
fprintf('========================================================================\n\n');

assert(isfile('megafloat_8body.h5'), 'Missing megafloat_8body.h5');
assert(isfile('SModel_megafloat8_gimbal.slx'), 'Missing SModel_megafloat8_gimbal.slx');
assert(isfile('wecSimInputFile_float8.m'), 'Missing wecSimInputFile_float8.m');

copyfile('wecSimInputFile_float8.m', 'wecSimInputFile.m');
if ~isfile('userDefinedFunctions.m')
    f8c_fid = fopen('userDefinedFunctions.m', 'w');
    fprintf(f8c_fid, '%% Silent placeholder to suppress default WEC-Sim pop-up figures.\n');
    fclose(f8c_fid);
end

%% 1. Quick H5 / hydro.mat Ogilvie Reconstruction Audit (0.5 s)
fprintf('--- [Step 1] BEMIO IRF Ogilvie Reconstruction Check ---\n');
if isfile('megafloat_8body_hydro.mat')
    try
        f8c_h = load('megafloat_8body_hydro.mat', 'hydro');
        f8c_hy = f8c_h.hydro;
        f8c_hIdx = 3:6:48;
        f8c_pIdx = 5:6:48;
        f8c_t = f8c_hy.ra_t(:);
        fprintf('hydro.ra_t: [%.2f .. %.2f] s (%d pts, dt=%.3f s)\n', ...
            min(f8c_t), max(f8c_t), numel(f8c_t), f8c_t(2) - f8c_t(1));
        if isfield(f8c_hy, 'A_inf')
            f8c_AinfMat = f8c_hy.A_inf;
        else
            f8c_AinfMat = f8c_hy.Ainf;
        end
        f8c_Ainf33 = sum(f8c_AinfMat(f8c_hIdx, f8c_hIdx), 'all');
        f8c_Ainf55 = sum(f8c_AinfMat(f8c_pIdx, f8c_pIdx), 'all');
        fprintf('Ainf33_tot/rho = %.4e m^3 (vs A33(w=2.00)/rho = %.4e m^3)\n', ...
            f8c_Ainf33, sum(f8c_hy.A(f8c_hIdx, f8c_hIdx, end), 'all'));
        fprintf('Ainf55_tot/rho = %.4e m^5 (vs A55(w=2.00)/rho = %.4e m^5)\n', ...
            f8c_Ainf55, sum(f8c_hy.A(f8c_pIdx, f8c_pIdx, end), 'all'));

        if size(f8c_hy.ra_K, 3) == numel(f8c_t)
            f8c_K33 = squeeze(sum(sum(f8c_hy.ra_K(f8c_hIdx, f8c_hIdx, :), 1), 2));
            f8c_K55 = squeeze(sum(sum(f8c_hy.ra_K(f8c_pIdx, f8c_pIdx, :), 1), 2));
        else
            f8c_K33 = squeeze(sum(sum(f8c_hy.ra_K(:, f8c_hIdx, f8c_hIdx), 2), 3));
            f8c_K55 = squeeze(sum(sum(f8c_hy.ra_K(:, f8c_pIdx, f8c_pIdx), 2), 3));
        end
        for f8c_wt = [0.5851, 0.7148, 1.0134]
            [~, f8c_iw] = min(abs(f8c_hy.w - f8c_wt));
            f8c_wk = f8c_hy.w(f8c_iw);
            f8c_A33_h = sum(f8c_hy.A(f8c_hIdx, f8c_hIdx, f8c_iw), 'all');
            f8c_B33_h = sum(f8c_hy.B(f8c_hIdx, f8c_hIdx, f8c_iw), 'all');
            f8c_A33_r = f8c_Ainf33 - trapz(f8c_t, f8c_K33(:) .* sin(f8c_wk * f8c_t)) / f8c_wk;
            f8c_B33_r = trapz(f8c_t, f8c_K33(:) .* cos(f8c_wk * f8c_t));
            f8c_A55_h = sum(f8c_hy.A(f8c_pIdx, f8c_pIdx, f8c_iw), 'all');
            f8c_A55_r = f8c_Ainf55 - trapz(f8c_t, f8c_K55(:) .* sin(f8c_wk * f8c_t)) / f8c_wk;
            fprintf('  w=%.4f: A33 err=%+.2f%% | B33 err=%+.2f%% | A55 err=%+.2f%%\n', ...
                f8c_wk, (f8c_A33_r-f8c_A33_h)/f8c_A33_h*100, ...
                (f8c_B33_r-f8c_B33_h)/f8c_B33_h*100, ...
                (f8c_A55_r-f8c_A55_h)/f8c_A55_h*100);
        end
        clear f8c_h f8c_hy;
    catch ME
        fprintf('  (hydro.mat check skipped: %s)\n', ME.message);
    end
else
    fprintf('  (megafloat_8body_hydro.mat not found; skipping Step 1)\n');
end

%% 2. Embedded Exact Frequency-Domain AH1 Reference (10-DOF, bow +1 -> stern -1)
f8c_fdRef = struct();
f8c_fdRef.V2_WL04_A.z = [0.8366, 0.4559, 0.2989, 0.2340, 0.1663, 0.1256, 0.0826, 0.0954, 0.2016];
f8c_fdRef.V2_WL04_A.m = [3.5350, 5.1406, 3.7943, 2.3739, 1.4289, 0.6076, 0.4580];
f8c_fdRef.V3_WL06_A.z = [1.0591, 0.6164, 0.4841, 0.4368, 0.3539, 0.3469, 0.2809, 0.2795, 0.5855];
f8c_fdRef.V3_WL06_A.m = [3.4976, 6.2262, 5.9882, 4.9979, 5.1701, 4.6292, 2.3145];

%% 3. Build Diagnostic Case List (V2_WL04_A & V3_WL06_A)
f8c_ky = 4.835e11 / 37.5;
f8c_base = struct();
f8c_base.group            = 'A';
f8c_base.fluidMode        = 'FW';
f8c_base.slxFile          = 'SModel_megafloat8_gimbal.slx';
f8c_base.h5File           = 'megafloat_8body.h5';
f8c_base.solver           = 'ode4';
f8c_base.simuMode         = 'normal';
f8c_base.endTime          = 150.0;
f8c_base.rampTime         = 20.0;
f8c_base.dt               = 0.0005;
f8c_base.dtOut            = 0.01;
f8c_base.cicDt            = 0.1;
f8c_base.cicEndTime       = 80.0;
f8c_base.waveType         = 'regularCIC';
f8c_base.waveAmp          = 1.0;
f8c_base.wavePeriod       = 8.79;
f8c_base.waveDir          = 0.0;
f8c_base.hinge1Ky         = f8c_ky;
f8c_base.hingeRestKy      = f8c_ky;
f8c_base.hingeKxz         = 1.0e11;
f8c_base.hingeCxz         = 5.0e7;
f8c_base.adjMassWeightFun = 5.0;
f8c_base.horizK           = [5.0e4, 5.0e4, 5.0e6];
f8c_base.horizC           = [5.0e4, 5.0e4, 5.0e6];

f8c_specs = {
    'V2_WL04_A', 8.79, 6;
    'V3_WL06_A', 10.74, 5;
};

f8c_out = struct();
for f8c_is = 1:size(f8c_specs, 1)
    f8c_case = f8c_specs{f8c_is, 1};
    f8c_T    = f8c_specs{f8c_is, 2};
    f8c_nCyc = f8c_specs{f8c_is, 3};
    f8c_fdZ  = f8c_fdRef.(f8c_case).z;
    f8c_fdM  = f8c_fdRef.(f8c_case).m;

    fprintf('\n========================================================================\n');
    fprintf('Case: %s (T=%.2f s, %d-cycle fit window)\n', f8c_case, f8c_T, f8c_nCyc);
    fprintf('========================================================================\n');
    f8c_tbl = struct();

    % Load existing baseline CIC (80s, 0.1s) if available
    f8c_oldMat = fullfile('float8_results', [f8c_case '.mat']);
    if isfile(f8c_oldMat)
        f8c_d = load(f8c_oldMat);
        if isfield(f8c_d, 'pos') && isfield(f8c_d, 'conForces')
            [f8c_z, f8c_m] = f8c_extract_rao_bm(f8c_d.t, f8c_d.pos, f8c_d.cg0, f8c_d.conForces, f8c_T, f8c_nCyc, 20.0, 1.0);
            f8c_tbl.CIC_80_0p1 = struct('z', f8c_z, 'm', f8c_m, 'ok', true, 'note', 'cached');
            fprintf('[Cached] CIC_80_0p1: max|dz-FD|=%.4f | max|dM-FD|=%.3f kgf*m/cm\n', ...
                max(abs(f8c_z - f8c_fdZ)), max(abs(f8c_m - f8c_fdM)));
        end
        clear f8c_d;
    end

    % Mode 1: regular (exact single-freq A(w), B(w), no CIC truncation)
    f8c_runList = {
        'REG_adj5',       'regular',    80.0,  0.10, 5.0;
        'CIC_100_0p05',   'regularCIC', 100.0, 0.05, 5.0;
    };

    for f8c_ir = 1:size(f8c_runList, 1)
        f8c_tag    = f8c_runList{f8c_ir, 1};
        f8c_wType  = f8c_runList{f8c_ir, 2};
        f8c_cEnd   = f8c_runList{f8c_ir, 3};
        f8c_cDt    = f8c_runList{f8c_ir, 4};
        f8c_adj    = f8c_runList{f8c_ir, 5};

        cfg = f8c_base;
        cfg.waveType         = f8c_wType;
        cfg.wavePeriod       = f8c_T;
        cfg.cicEndTime       = f8c_cEnd;
        cfg.cicDt            = f8c_cDt;
        cfg.adjMassWeightFun = f8c_adj;
        save('float8_case_cfg.mat', 'cfg');

        clear simOut output body waves simu constraint flexAngle1_out flexAngle2_out ...
              flexAngle3_out flexAngle4_out flexAngle5_out flexAngle6_out flexAngle7_out;
        fprintf('\n[Run] %s | %s (wave=%s, cicEnd=%.0f, cicDt=%.2f, adj=%.1f) ...\n', ...
            f8c_case, f8c_tag, f8c_wType, f8c_cEnd, f8c_cDt, f8c_adj);
        f8c_t0 = tic;
        try
            wecSim;
            close all;
            f8c_el = toc(f8c_t0);
            f8c_tVec = output.bodies(1).time(:);
            f8c_pos  = zeros(numel(f8c_tVec), 6, 8);
            f8c_cg0  = zeros(8, 3);
            for f8c_b = 1:8
                f8c_pos(:, :, f8c_b) = output.bodies(f8c_b).position;
                f8c_cg0(f8c_b, :)    = body(f8c_b).centerGravity;
            end
            f8c_cf = zeros(numel(f8c_tVec), 6, 8);
            for f8c_c = 1:8
                f8c_cf(:, :, f8c_c) = output.constraints(f8c_c).forceConstraint;
            end
            % Read total torque from output.constraints if present (for Gimbal spring My)
            if isprop(output.constraints(1), 'forceTotal') || isfield(output.constraints(1), 'forceTotal')
                for f8c_c = 1:7
                    f8c_cf(:, 4:6, f8c_c) = output.constraints(f8c_c).forceTotal(:, 4:6);
                end
            end
            % Also verify My directly from flexAngle if available (exact: My = Ky * theta_y)
            f8c_mFromAng = [];
            if exist('flexAngle1_out', 'var')
                f8c_mFromAng = zeros(numel(f8c_tVec), 7);
                for f8c_c = 1:7
                    f8c_v = eval(sprintf('flexAngle%d_out', f8c_c));
                    if isstruct(f8c_v) && isfield(f8c_v, 'signals')
                        f8c_ang = f8c_v.signals.values(:, 2);
                    elseif isa(f8c_v, 'timeseries')
                        f8c_ang = f8c_v.Data(:, 2);
                    else
                        f8c_ang = f8c_v(:, 2);
                    end
                    f8c_cf(:, 5, f8c_c) = f8c_ky * f8c_ang;
                end
            end
            [f8c_z, f8c_m] = f8c_extract_rao_bm(f8c_tVec, f8c_pos, f8c_cg0, f8c_cf, f8c_T, f8c_nCyc, 20.0, 1.0);
            f8c_tbl.(f8c_tag) = struct('z', f8c_z, 'm', f8c_m, 'ok', true, 'elapsed', f8c_el);
            fprintf('  [PASS %.1fs] max|dz-FD|=%.4f | max|dM-FD|=%.3f kgf*m/cm\n', ...
                f8c_el, max(abs(f8c_z - f8c_fdZ)), max(abs(f8c_m - f8c_fdM)));
        catch ME
            f8c_el = toc(f8c_t0);
            f8c_msg = strrep(strrep(ME.message, newline, ' | '), sprintf('\r'), '');
            f8c_tbl.(f8c_tag) = struct('ok', false, 'err', f8c_msg, 'elapsed', f8c_el);
            fprintf('  [FAIL %.1fs] %s\n', f8c_el, f8c_msg);
        end
    end

    % Print side-by-side station table
    fprintf('\n--- Summary Table: %s (x_plot: +1.00 .. -1.00) ---\n', f8c_case);
    fprintf('%-14s  %6s %6s %6s %6s %6s %6s %6s %6s %6s  | max|d|\n', ...
        'Mode (RAO)', '+1.00', '+0.75', '+0.50', '+0.25', '0.00', '-0.25', '-0.50', '-0.75', '-1.00');
    fprintf('%-14s  %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f  | ref\n', ...
        'FD_exact(AH1)', f8c_fdZ);
    f8c_fn = fieldnames(f8c_tbl);
    for f8c_k = 1:numel(f8c_fn)
        f8c_nm = f8c_fn{f8c_k};
        if f8c_tbl.(f8c_nm).ok
            f8c_zv = f8c_tbl.(f8c_nm).z;
            fprintf('%-14s  %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f %6.3f  | %.4f\n', ...
                f8c_nm, f8c_zv, max(abs(f8c_zv - f8c_fdZ)));
        end
    end

    fprintf('\n%-14s  %6s %6s %6s %6s %6s %6s %6s  | max|dM|\n', ...
        'Mode (My kgf)', '+0.75', '+0.50', '+0.25', '0.00', '-0.25', '-0.50', '-0.75');
    fprintf('%-14s  %6.2f %6.2f %6.2f %6.2f %6.2f %6.2f %6.2f  | ref\n', ...
        'FD_exact(AH1)', f8c_fdM);
    for f8c_k = 1:numel(f8c_fn)
        f8c_nm = f8c_fn{f8c_k};
        if f8c_tbl.(f8c_nm).ok
            f8c_mv = f8c_tbl.(f8c_nm).m;
            fprintf('%-14s  %6.2f %6.2f %6.2f %6.2f %6.2f %6.2f %6.2f  | %.3f\n', ...
                f8c_nm, f8c_mv, max(abs(f8c_mv - f8c_fdM)));
        end
    end

    f8c_out.(f8c_case) = f8c_tbl;
end

save('check_float8_cic_vs_reg_results.mat', 'f8c_out', 'f8c_fdRef');
fprintf('\n=== DONE. Share check_float8_cic_vs_reg_log.txt to conclude root cause. ===\n');

%% ==================== Local Helpers ====================
function [zRAO, myKg] = f8c_extract_rao_bm(t, pos, cg0, conForces, T, nCyc, rampTime, amp)
    Ls = 37.5;
    mConv = 980.665 * (30.77^3);
    omega = 2.0 * pi / T;
    tStart = max(rampTime + 5.0, t(end) - nCyc * T);
    mask = (t >= tStart) & (t <= t(end));
    tw = t(mask);
    zC = zeros(numel(tw), 8);
    ry = zeros(numel(tw), 8);
    for b = 1:8
        zC(:, b) = pos(mask, 3, b) - cg0(b, 3);
        ry(:, b) = pos(mask, 5, b);
    end
    zSt = zeros(numel(tw), 9);
    zSt(:, 1) = zC(:, 1) - (-0.5*Ls) * sin(ry(:, 1));
    for j = 1:7
        zSt(:, j+1) = zC(:, j) - (+0.5*Ls) * sin(ry(:, j));
    end
    zSt(:, 9) = zC(:, 8) - (+0.5*Ls) * sin(ry(:, 8));
    zRAO = zeros(1, 9);
    for s = 1:9
        X = [ones(size(tw)), cos(omega * tw), sin(omega * tw)];
        beta = X \ zSt(:, s);
        zRAO(s) = hypot(beta(2), beta(3)) / amp;
    end
    myKg = zeros(1, 7);
    for j = 1:7
        X = [ones(size(tw)), cos(omega * tw), sin(omega * tw)];
        beta = X \ conForces(mask, 5, j);
        myKg(j) = hypot(beta(2), beta(3)) / amp / mConv;
    end
end

function f8c_restore(bakFile)
    try diary('off'); catch, end
    if isfile('float8_case_cfg.mat')
        delete('float8_case_cfg.mat');
    end
    if ~isempty(bakFile) && isfile(bakFile)
        copyfile(bakFile, 'wecSimInputFile.m');
        delete(bakFile);
    end
end
