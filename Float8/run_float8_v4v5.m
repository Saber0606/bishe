%% run_float8_v4v5.m
% Float8 Closure Script (Patched H5):
%   Runs ONLY the two remaining Group A wavelengths on the Ainf-patched
%   `megafloat_8body.h5`:
%     - V4_WL08_A (lambda_inf/L = 0.8, T = 12.40 s)
%     - V5_WL10_A (lambda_inf/L = 1.0, T = 13.86 s)
%   Matches V1_WL02_A..V3_WL06_A configuration identically, saves results into
%   `float8_results/`, and refreshes `postprocess_float8('float8_results')`.
%
% USAGE (Windows MATLAB R2025a in E:\S\科研\毕设\model\Float8):
%   >> run_float8_v4v5
%
% Outputs to return:
%   - run_float8_v4v5_log.txt
%   - float8_results/float8_rao_stations.csv
%   - float8_results/float8_bending_moments.csv
%   - float8_results/float8_summary.txt (optional)

f8v_logFile = 'run_float8_v4v5_log.txt';
if isfile(f8v_logFile), delete(f8v_logFile); end
diary(f8v_logFile);

f8v_origBak = '';
if isfile('wecSimInputFile.m')
    f8v_origBak = 'wecSimInputFile_backup_before_v4v5.m';
    copyfile('wecSimInputFile.m', f8v_origBak);
end
f8v_cleanup = onCleanup(@() f8v_restore_env(f8v_origBak));

fprintf('========================================================================\n');
fprintf('Float8 V4_WL08_A & V5_WL10_A (Patched H5) | %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
fprintf('MATLAB %s | Dir: %s\n', version, pwd);
fprintf('========================================================================\n\n');

assert(isfile('megafloat_8body.h5'), 'Missing megafloat_8body.h5');
assert(isfile('SModel_megafloat8_gimbal.slx'), 'Missing SModel_megafloat8_gimbal.slx');
assert(isfile('wecSimInputFile_float8.m'), 'Missing wecSimInputFile_float8.m');

% Verify H5 is Ainf-patched (~4.22e5 m^3, NOT old ~1.67e5 m^3)
f8v_Ainf33 = 0.0;
for f8v_b = 1:8
    f8v_Ab = double(h5read('megafloat_8body.h5', sprintf('/body%d/hydro_coeffs/added_mass/inf_freq', f8v_b)));
    if size(f8v_Ab, 1) == 48 && size(f8v_Ab, 2) == 6, f8v_Ab = f8v_Ab'; end
    f8v_Ainf33 = f8v_Ainf33 + sum(f8v_Ab(3, 3:6:48));
end
fprintf('[Sanity] H5 total Ainf33/rho = %.4e m^3 (expected ~4.22e5 m^3)\n', f8v_Ainf33);
assert(f8v_Ainf33 > 3.5e5, 'megafloat_8body.h5 does NOT appear to be Ainf-patched! Run patch_float8_h5_ainf first.');

copyfile('wecSimInputFile_float8.m', 'wecSimInputFile.m');
if ~isfile('userDefinedFunctions.m')
    f8v_fid = fopen('userDefinedFunctions.m', 'w');
    fprintf(f8v_fid, '%% Silent placeholder.\n');
    fclose(f8v_fid);
end
if ~isfolder('float8_results'), mkdir('float8_results'); end

f8v_ky = 4.835e11 / 37.5; % 1.289333e10 N*m/rad
f8v_base = struct();
f8v_base.group            = 'A';
f8v_base.fluidMode        = 'FW';
f8v_base.slxFile          = 'SModel_megafloat8_gimbal.slx';
f8v_base.h5File           = 'megafloat_8body.h5';
f8v_base.solver           = 'ode4';
f8v_base.simuMode         = 'normal';
f8v_base.endTime          = 150.0;
f8v_base.rampTime         = 20.0;
f8v_base.dt               = 0.0005;
f8v_base.dtOut            = 0.01;
f8v_base.cicDt            = 0.1;
f8v_base.cicEndTime       = 80.0;
f8v_base.waveType         = 'regularCIC';
f8v_base.waveAmp          = 1.0;
f8v_base.wavePeriod       = 12.40;
f8v_base.waveDir          = 0.0;
f8v_base.hinge1Ky         = f8v_ky;
f8v_base.hingeRestKy      = f8v_ky;
f8v_base.hingeKxz         = 1.0e11;
f8v_base.hingeCxz         = 5.0e7;
f8v_base.adjMassWeightFun = 5.0;
f8v_base.horizK           = [5.0e4, 5.0e4, 5.0e6];
f8v_base.horizC           = [5.0e4, 5.0e4, 5.0e6];

f8v_cases = { ...
    'V4_WL08_A', 12.40; ...
    'V5_WL10_A', 13.86};

for f8v_i = 1:size(f8v_cases, 1)
    f8v_name = f8v_cases{f8v_i, 1};
    cfg = f8v_base;
    cfg.wavePeriod = f8v_cases{f8v_i, 2};
    save('float8_case_cfg.mat', 'cfg');
    clear simOut flexAngle1_out flexAngle2_out flexAngle3_out flexAngle4_out ...
          flexAngle5_out flexAngle6_out flexAngle7_out;

    fprintf('\n[Run %d/2] %s | T=%.2f s | wave=%s | dt=%.1e | end=%.0f s\n', ...
        f8v_i, f8v_name, cfg.wavePeriod, cfg.waveType, cfg.dt, cfg.endTime);
    f8v_t0 = tic;
    wecSim;
    close all;
    f8v_el = toc(f8v_t0);

    f8v_save_case(f8v_name, cfg, f8v_el, output, 'float8_results');
end

fprintf('\n[Postprocess] Refreshing postprocess_float8(''float8_results'') ...\n');
postprocess_float8('float8_results');

fprintf('\n=== DONE ===\n');
fprintf('Return: run_float8_v4v5_log.txt, float8_results/float8_rao_stations.csv, float8_results/float8_bending_moments.csv\n');

%% ==================== Local Helpers ====================
function f8v_restore_env(origBak)
    try
        if ~isempty(origBak) && isfile(origBak)
            movefile(origBak, 'wecSimInputFile.m', 'f');
        elseif isfile('wecSimInputFile.m')
            delete('wecSimInputFile.m');
        end
    catch
    end
    diary off;
end

function f8v_save_case(caseName, cfg, elapsed, output, resDir)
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

    flexAngles = zeros(nt, 3, 7);
    hasSimOut = evalin('base', 'exist(''simOut'', ''var'')');
    for ic = 1:7
        vname = sprintf('flexAngle%d_out', ic);
        val = [];
        if hasSimOut
            try, val = evalin('base', sprintf('simOut.get(''%s'')', vname)); catch, val = []; end
        end
        if isempty(val) && evalin('base', sprintf('exist(''%s'', ''var'')', vname))
            val = evalin('base', vname);
        end
        if ~isempty(val)
            if isstruct(val) && isfield(val, 'signals')
                d = val.signals.values;
            elseif isa(val, 'timeseries')
                d = val.Data;
            else
                d = val;
            end
            if size(d, 1) == nt && size(d, 2) >= 3
                flexAngles(:, :, ic) = d(:, 1:3);
            end
        end
    end

    res = struct('caseName', caseName, 'cfg', cfg, 'elapsedSec', elapsed, ...
        't', t, 'pos', pos, 'cg0', cg0, 'conForces', conForces, 'flexAngles', flexAngles);
    outFile = fullfile(resDir, [caseName '.mat']);
    save(outFile, '-struct', 'res');
    fprintf('[Saved %s] elapsed=%.1fs | C8(Fz/Mx/My)Max=%.2e\n', ...
        outFile, elapsed, max(abs(conForces(:, [3, 4, 5], 8)), [], 'all'));
end
