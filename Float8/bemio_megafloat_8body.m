% bemio_megafloat_8body.m — Float8 Stage 2: Generate megafloat_8body.h5 via BEMIO
%
% PURPOSE:
%   Convert verified AQWA-Line 2022 R1 8-body HYDI outputs (1.50 m uniform
%   grid, 40 frequencies 0.0500..2.0000 rad/s) into WEC-Sim HDF5 database
%   `megafloat_8body.h5` for the Mega-Float Task Plan v3.1 (Yago & Endo 1996
%   pure-plate validation + A/B1/B2/C hinge-location ablation).
%
% EXECUTION ENVIRONMENT:
%   Run on Windows MATLAB (R2025a + WEC-Sim v7.1.0 on MATLAB path) inside
%   the folder containing both the .AH1 and .LIS files from the 2026-12-14
%   AQWA run (`megafloat_8body.dat`, SHA-256 f6126a59...).
%
% INPUTS (same folder as this script):
%   - megafloat_8body.AH1   (2,899,252 B, SHA-256 4b25e2d7..., 40 freqs 0.05..2.00)
%   - MEGAFLOAT_8BODY.LIS   (or megafloat_8body.LIS from the same AQWA run)
%
% OUTPUTS:
%   - megafloat_8body_hydro_after_read.mat  (post-readAQWA checkpoint)
%   - megafloat_8body_hydro.mat             (full hydro struct with IRFs)
%   - megafloat_8body.h5                    (WEC-Sim HDF5 hydrodynamic file)
%   - bemio_megafloat_8body_log.txt         (console verification log)
%
% NOTES ON v3.1 REUSE OF THE 1025 kg/m^3 AH1:
%   * All 40 frequencies (0.0500..2.0000 rad/s) have positive total heave
%     radiation damping (B33_tot > 0), so NO high-frequency truncation is needed.
%   * readAQWA normalizes A, B, Fex, and C by the AH1's rho (1025) and g (9.81).
%     Therefore the resulting `megafloat_8body.h5` can be used directly in
%     WEC-Sim for BOTH:
%       - Freshwater main baseline (v3.1): simu.rho = 1000, simu.gravity = 9.80665,
%         body(i).mass = 1.125e6 kg, inertia = [3.3788e8, 1.3221e8, 4.6934e8]
%       - Seawater sensitivity case:      simu.rho = 1025, simu.gravity = 9.81,
%         body(i).mass = 1.153125e6 kg, inertia = [3.4632e8, 1.3552e8, 4.8107e8]

clear; clc;

%% 0. Locate inputs & verify BEMIO path
assert(exist('readAQWA', 'file') > 0 && exist('writeBEMIOH5', 'file') > 0, ...
    'WEC-Sim BEMIO functions not found on MATLAB path. Add WEC-Sim source folder first.');

scriptDir = fileparts(mfilename('fullpath'));
if ~isempty(scriptDir)
    cd(scriptDir);
end

if exist('megafloat_8body.AH1', 'file') == 2
    ah1File = 'megafloat_8body.AH1';
elseif exist('MEGAFLOAT_8BODY.AH1', 'file') == 2
    ah1File = 'MEGAFLOAT_8BODY.AH1';
else
    error('Missing AH1 file (megafloat_8body.AH1) in %s', pwd);
end

if exist('MEGAFLOAT_8BODY.LIS', 'file') == 2
    lisFile = 'MEGAFLOAT_8BODY.LIS';
elseif exist('megafloat_8body.LIS', 'file') == 2
    lisFile = 'megafloat_8body.LIS';
else
    error(['Missing LIS file (MEGAFLOAT_8BODY.LIS or megafloat_8body.LIS) in %s. ' ...
           'readAQWA requires both .AH1 and .LIS from the same AQWA run.'], pwd);
end

h5Base = 'megafloat_8body';
h5File = [h5Base '.h5'];
logFile = 'bemio_megafloat_8body_log.txt';
if exist(logFile, 'file') == 2
    delete(logFile);
end
diary(logFile);

fprintf('=== Float8 Stage 2 BEMIO: %s ===\n', h5File);
fprintf('Run started: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
fprintf('MATLAB: %s\n', version);
fprintf('Working dir: %s\n', pwd);
fprintf('Inputs: %s (%d B) / %s (%d B)\n', ...
    ah1File, dir(ah1File).bytes, lisFile, dir(lisFile).bytes);

%% 1. Read AQWA outputs (readAQWA performs rho & g normalization internally)
tRead = tic;
hydro = struct();
hydro = readAQWA(hydro, ah1File, lisFile);
fprintf('readAQWA done in %.1f s.\n', toc(tRead));

assert(isfield(hydro, 'Nb') && hydro.Nb == 8, 'Expected hydro.Nb == 8.');
assert(isfield(hydro, 'dof') && sum(hydro.dof) == 48, 'Expected total DOF == 48 (8 x 6).');
assert(isfield(hydro, 'w') && numel(hydro.w) == 40, 'Expected 40 frequencies.');
assert(abs(min(hydro.w) - 0.05) < 1e-4 && abs(max(hydro.w) - 2.00) < 1e-4, ...
    'Unexpected frequency range [%.4f, %.4f].', min(hydro.w), max(hydro.w));
assert(isfield(hydro, 'theta') && numel(hydro.theta) == 5, 'Expected 5 headings.');

fprintf('Nb = %d, Total DOF = %d, Freqs = %d [%.4f .. %.4f rad/s], Headings = %d\n', ...
    hydro.Nb, sum(hydro.dof), numel(hydro.w), min(hydro.w), max(hydro.w), numel(hydro.theta));
if isfield(hydro, 'rho') && isfield(hydro, 'g') && isfield(hydro, 'h')
    fprintf('BEM source metadata: rho = %.3f kg/m^3, g = %.5f m/s^2, h = %.2f m\n', ...
        hydro.rho, hydro.g, hydro.h);
end

% Verify exact validation frequencies exist in hydro.w
for targetW = [0.5851, 0.7148, 1.0134, 1.4334]
    assert(min(abs(hydro.w - targetW)) < 5e-4, ...
        'Missing expected validation frequency %.4f rad/s.', targetW);
end

% Set deterministic base filename before IRF & save
if ~isfield(hydro, 'file') || isempty(hydro.file)
    hydro.file = h5Base;
end
assert(strcmpi(hydro.file, h5Base), 'Unexpected hydro.file: %s', hydro.file);
hydro.file = h5Base;

save('megafloat_8body_hydro_after_read.mat', 'hydro', '-v7.3');
fprintf('Checkpoint saved: megafloat_8body_hydro_after_read.mat\n');

%% 2. Calculate Radiation & Excitation IRFs (BEMIO defaults: tEnd=100s, 1001 pts)
tRad = tic;
hydro = radiationIRF(hydro, [], [], [], [], []);
fprintf('radiationIRF done in %.1f s.\n', toc(tRad));

tExc = tic;
hydro = excitationIRF(hydro, [], [], [], [], []);
fprintf('excitationIRF done in %.1f s.\n', toc(tExc));

%% 3. Save .mat and write HDF5
save('megafloat_8body_hydro.mat', 'hydro', '-v7.3');
fprintf('Saved hydro struct: megafloat_8body_hydro.mat\n');

if exist(h5File, 'file') == 2
    delete(h5File);
end
tWrite = tic;
writeBEMIOH5(hydro);
fprintf('writeBEMIOH5 done in %.1f s.\n', toc(tWrite));

assert(exist(h5File, 'file') == 2, 'HDF5 output not created: %s', h5File);
fprintf('Created %s (%d bytes).\n', h5File, dir(h5File).bytes);

%% 4. Post-write HDF5 Verification (reads exact standardized H5 datasets)
rhoH5 = double(h5read(h5File, '/simulation_parameters/rho'));
gH5   = double(h5read(h5File, '/simulation_parameters/g'));
fprintf('H5 /simulation_parameters: rho = %.3f, g = %.5f\n', rhoH5(1), gH5(1));

volSum = 0.0;
K33SumFw = 0.0;
for b = 1:8
    volB = double(h5read(h5File, sprintf('/body%d/properties/disp_vol', b)));
    cgB  = double(h5read(h5File, sprintf('/body%d/properties/cg', b)));
    cbB  = double(h5read(h5File, sprintf('/body%d/properties/cb', b)));
    KB   = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/linear_restoring_stiffness', b)));
    volSum = volSum + volB(1);
    K33Fw = KB(3, 3) * 1000.0 * 9.80665;
    K33SumFw = K33SumFw + K33Fw;
    if b == 1 || b == 8
        fprintf('Body %d: Vo=%.2f m^3, cg=[%.3f %.3f %.3f], cb=[%.3f %.3f %.3f], K33_FW=%.4e N/m\n', ...
            b, volB(1), cgB(1), cgB(2), cgB(3), cbB(1), cbB(2), cbB(3), K33Fw);
        fprintf('  Body %d FW K44=%.4e, K55=%.4e N*m/rad (SW K33=%.4e N/m)\n', ...
            b, KB(4,4)*1000*9.80665, KB(5,5)*1000*9.80665, KB(3,3)*1025*9.81);
    end
    assert(abs(volB(1) - 1125.0) < 0.1, 'Body %d disp_vol mismatch!', b);
    assert(abs(K33Fw - 2.2065e7) / 2.2065e7 < 5e-4, 'Body %d FW K33 mismatch!', b);
end
fprintf('Total disp_vol = %.2f m^3 (expected 9000.00), Total FW K33 = %.4e N/m\n', volSum, K33SumFw);

% Assemble 48x48 Ainf from H5 and check symmetry + total heave A33_inf
AinfAll = zeros(48, 48);
for b = 1:8
    Ab = double(h5read(h5File, sprintf('/body%d/hydro_coeffs/added_mass/inf_freq', b)));
    if size(Ab, 1) == 48 && size(Ab, 2) == 6
        Ab = Ab';
    end
    AinfAll((b-1)*6+(1:6), :) = Ab;
end
asymAinf = max(abs(AinfAll - AinfAll'), [], 'all') / max(abs(AinfAll), [], 'all');
hIdx = 3:6:48;
Ainf33TotNorm = sum(AinfAll(hIdx, hIdx), 'all');
fprintf('H5 Ainf 48x48 sym error = %.3e, total heave A33_inf/rho = %.4e m^3 (FW: %.4e kg)\n', ...
    asymAinf, Ainf33TotNorm, Ainf33TotNorm * 1000.0);

% IRF tail convergence check from hydro struct (t >= 80 s vs peak)
if isfield(hydro, 'ra_t') && isfield(hydro, 'ra_K')
    tailMask = hydro.ra_t >= 80.0;
    peakKr = max(abs(hydro.ra_K(:)));
    if ndims(hydro.ra_K) == 3 && size(hydro.ra_K, 3) == numel(hydro.ra_t)
        tailKr = max(abs(hydro.ra_K(:, :, tailMask)), [], 'all');
    elseif ndims(hydro.ra_K) == 3 && size(hydro.ra_K, 1) == numel(hydro.ra_t)
        tailKr = max(abs(hydro.ra_K(tailMask, :, :)), [], 'all');
    else
        tailKr = NaN;
    end
    fprintf('Radiation IRF tail (t >= 80 s) / peak = %.4e / %.4e = %.3f%%\n', ...
        tailKr, peakKr, 100 * tailKr / max(peakKr, eps));
end

fprintf('=== DONE. Return megafloat_8body.h5 + bemio_megafloat_8body_log.txt to Float8/ for Stage 2 verification. ===\n');
diary off;
