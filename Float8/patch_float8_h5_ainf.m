function patch_float8_h5_ainf(h5Path, hydroMatPath)
%% patch_float8_h5_ainf.m
% Fix BEMIO radiationIRF truncation bias in `megafloat_8body.h5` A_inf (inf_freq).
%
% ROOT CAUSE (verified 2026-12-20 against Yago & Endo 1996 + AH1 FD_exact):
%   For the shallow-draft Mega-Float 8-body plate (B33(w_min=0.05)/rho = 6.44e4,
%   steep rolloff 1.80 -> 2.00 rad/s), BEMIO `radiationIRF` systematically
%   underestimates every entry of the 8x8 heave added-mass matrix `Ainf(3,3)`
%   by ~4.0e3 m^3 (total sum -2.553e5 m^3: 1.673e5 vs Ogilvie 4.226e5 m^3),
%   while `ra_K` itself is accurate to ~0.2-0.3% (check_float8_cic_vs_reg_log.txt).
%   That rank-1 shift alone produces the entire +/-0.05..0.07 W-shaped RAO
%   discrepancy between WEC-Sim `regularCIC` and exact frequency-domain AH1.
%
% WHAT THIS SCRIPT DOES:
%   1) Backs up original `megafloat_8body.h5` ONCE to
%      `megafloat_8body_orig_before_ainf_patch.h5` (never overwrites backup).
%   2) Reads original `hydro` from `megafloat_8body_hydro.mat` (read-only) and
%      recomputes the Ogilvie-consistent infinite-frequency added mass matrix:
%         Ainf_ref(i,j; wk) = A(i,j,wk) + (1/wk) * integral_0^tEnd K(t,i,j)*sin(wk*t) dt
%      taking the robust median over the mid-band 0.40 <= w <= 1.50 rad/s
%      (27 frequencies, avoiding edge rolloff), then symmetrizes 0.5*(M+M').
%   3) Leaves A(w), B(w), Fex(w), ra_K, K_hs, disp_vol, cg, cb untouched.
%      ONLY writes `/body%d/hydro_coeffs/added_mass/inf_freq` into `h5Path`,
%      preserving exact dataset shape ([6 48] vs [48 6]) and numeric class.
%   4) Prints before/after Ogilvie reconstruction errors, per-DOF-block diffs,
%      symmetry error, and positive-definiteness of (M_body + rho_fw * Ainf_new).
%
% IDEMPOTENT: Always computes from original `megafloat_8body_hydro.mat` and
% writes to `h5Path` (safe to re-run without double-patching).
%
% USAGE (Windows MATLAB R2025a in E:\S\科研\毕设\model\Float8):
%   >> patch_float8_h5_ainf

    logFile = 'patch_float8_h5_ainf_log.txt';
    if isfile(logFile), delete(logFile); end
    diary(logFile);
    cleanupDiary = onCleanup(@() diary('off')); %#ok<NASGU>

    fprintf('========================================================================\n');
    fprintf('Float8 H5 Ainf Ogilvie Patch | %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf('MATLAB %s | Dir: %s\n', version, pwd);
    fprintf('========================================================================\n\n');

    if nargin < 1 || isempty(h5Path)
        h5Path = 'megafloat_8body.h5';
    end
    if nargin < 2 || isempty(hydroMatPath)
        hydroMatPath = 'megafloat_8body_hydro.mat';
    end
    assert(isfile(h5Path), 'Missing H5 file: %s', h5Path);
    assert(isfile(hydroMatPath), 'Missing hydro MAT file: %s', hydroMatPath);

    %% 1. One-time backup of original H5 (never overwrite backup)
    [h5Dir, h5Name, h5Ext] = fileparts(h5Path);
    if isempty(h5Dir), h5Dir = '.'; end
    bakPath = fullfile(h5Dir, [h5Name '_orig_before_ainf_patch' h5Ext]);
    if ~isfile(bakPath)
        copyfile(h5Path, bakPath);
        fprintf('[Backup] Created one-time backup: %s (%d B)\n', bakPath, dir(bakPath).bytes);
    else
        fprintf('[Backup] Existing backup preserved (not overwritten): %s\n', bakPath);
    end

    %% 2. Load original hydro struct (source of truth for A, B, ra_K, ra_t, Ainf)
    S = load(hydroMatPath, 'hydro');
    hydro = S.hydro;
    assert(hydro.Nb == 8 && sum(hydro.dof) == 48, 'Expected 8 bodies / 48 DOFs.');
    if isfield(hydro, 'A_inf')
        Ainf_orig = double(hydro.A_inf);
    else
        Ainf_orig = double(hydro.Ainf);
    end
    assert(isequal(size(Ainf_orig), [48, 48]), 'Expected 48x48 Ainf matrix.');

    t = double(hydro.ra_t(:));
    w = double(hydro.w(:));
    Nt = numel(t);
    if size(hydro.ra_K, 3) == Nt && size(hydro.ra_K, 1) == 48 && size(hydro.ra_K, 2) == 48
        K_t = permute(double(hydro.ra_K), [3 1 2]); % [Nt, 48, 48]
    elseif size(hydro.ra_K, 1) == Nt && size(hydro.ra_K, 2) == 48 && size(hydro.ra_K, 3) == 48
        K_t = double(hydro.ra_K);
    else
        error('Unexpected hydro.ra_K size: [%s]', num2str(size(hydro.ra_K)));
    end

    %% 3. Compute Ogilvie-consistent Ainf_ref over clean mid-band [0.40, 1.50] rad/s
    bandMask = (w >= 0.40) & (w <= 1.50);
    bandIdx = find(bandMask);
    assert(numel(bandIdx) >= 10, 'Too few frequencies in [0.40, 1.50] rad/s band.');
    fprintf('[Band] Using %d frequencies in [%.4f .. %.4f] rad/s (median across band)\n', ...
        numel(bandIdx), w(bandIdx(1)), w(bandIdx(end)));

    Ainf_stack = zeros(48, 48, numel(bandIdx));
    for m = 1:numel(bandIdx)
        iw = bandIdx(m);
        wk = w(iw);
        sinW = sin(wk * t); % [Nt, 1]
        % trapz along time dim 1 -> [1, 48, 48]
        intSin = reshape(trapz(t, K_t .* sinW, 1), [48, 48]);
        Ainf_stack(:, :, m) = double(hydro.A(:, :, iw)) + intSin / wk;
    end
    Ainf_med = median(Ainf_stack, 3);
    Ainf_spread = max(Ainf_stack, [], 3) - min(Ainf_stack, [], 3);

    % Enforce exact reciprocity symmetry
    asymBefore = max(abs(Ainf_orig - Ainf_orig'), [], 'all') / max(abs(Ainf_orig), [], 'all');
    asymMed    = max(abs(Ainf_med - Ainf_med'), [], 'all') / max(abs(Ainf_med), [], 'all');
    Ainf_new   = 0.5 * (Ainf_med + Ainf_med');
    asymAfter  = max(abs(Ainf_new - Ainf_new'), [], 'all') / max(abs(Ainf_new), [], 'all');
    dA = Ainf_new - Ainf_orig;

    fprintf('[Sym] Ainf rel asymmetry: orig=%.3e | med_raw=%.3e | patched=%.3e\n', ...
        asymBefore, asymMed, asymAfter);

    %% 4. Per-DOF-block diagnostics (before vs after)
    fprintf('\n--- [Diagnostics] dA = Ainf_new - Ainf_orig (normalized by rho) ---\n');
    pairs = { ...
        '1-1 (Surge)', 1:6:48, 1:6:48; ...
        '2-2 (Sway) ', 2:6:48, 2:6:48; ...
        '3-3 (Heave)', 3:6:48, 3:6:48; ...
        '4-4 (Roll) ', 4:6:48, 4:6:48; ...
        '5-5 (Pitch)', 5:6:48, 5:6:48; ...
        '6-6 (Yaw)  ', 6:6:48, 6:6:48; ...
        '3-5 (H-P)  ', 3:6:48, 5:6:48; ...
        '1-3 (Su-H) ', 1:6:48, 3:6:48; ...
        '1-5 (Su-P) ', 1:6:48, 5:6:48; ...
        '2-4 (Sw-R) ', 2:6:48, 4:6:48; ...
        '2-6 (Sw-Y) ', 2:6:48, 6:6:48; ...
        '4-6 (R-Y)  ', 4:6:48, 6:6:48};
    for p = 1:size(pairs, 1)
        nm = pairs{p, 1}; ri = pairs{p, 2}; ci = pairs{p, 3};
        blkOld = Ainf_orig(ri, ci);
        blkNew = Ainf_new(ri, ci);
        blkD   = dA(ri, ci);
        blkSp  = Ainf_spread(ri, ci);
        fprintf('  %s | oldSum=%+.4e | newSum=%+.4e | dSum=%+.4e | max|dA|=%9.2f | medSpread=%.2f\n', ...
            nm, sum(blkOld, 'all'), sum(blkNew, 'all'), sum(blkD, 'all'), ...
            max(abs(blkD), [], 'all'), median(blkSp, 'all'));
    end

    %% 5. Verify Ogilvie reconstruction accuracy across all 5 validation frequencies
    hIdx = 3:6:48; pIdx = 5:6:48;
    fprintf('\n--- [Verification] Ogilvie A(w) & B(w) Reconstruction (orig vs patched) ---\n');
    for wt = [0.4533, 0.5067, 0.5851, 0.7148, 1.0134]
        [~, iw] = min(abs(w - wt));
        wk = w(iw);
        intS = reshape(trapz(t, K_t .* sin(wk * t), 1), [48, 48]);
        intC = reshape(trapz(t, K_t .* cos(wk * t), 1), [48, 48]);

        A33_h = sum(hydro.A(hIdx, hIdx, iw), 'all');
        A33_o = sum(Ainf_orig(hIdx, hIdx), 'all') - sum(intS(hIdx, hIdx), 'all') / wk;
        A33_n = sum(Ainf_new(hIdx, hIdx), 'all')  - sum(intS(hIdx, hIdx), 'all') / wk;

        A55_h = sum(hydro.A(pIdx, pIdx, iw), 'all');
        A55_o = sum(Ainf_orig(pIdx, pIdx), 'all') - sum(intS(pIdx, pIdx), 'all') / wk;
        A55_n = sum(Ainf_new(pIdx, pIdx), 'all')  - sum(intS(pIdx, pIdx), 'all') / wk;

        % Note: BEMIO stores hydro.B = B_true / (rho * w), while trapz(K*cos) = B_true / rho
        B33_true_norm = sum(hydro.B(hIdx, hIdx, iw), 'all') * wk;
        B33_rec       = sum(intC(hIdx, hIdx), 'all');

        fprintf('  w=%.4f: A33 err %+6.2f%% -> %+5.2f%% | A55 err %+5.2f%% -> %+5.2f%% | B33(true) err %+5.2f%%\n', ...
            wk, ...
            100*(A33_o - A33_h)/A33_h, 100*(A33_n - A33_h)/A33_h, ...
            100*(A55_o - A55_h)/A55_h, 100*(A55_n - A55_h)/A55_h, ...
            100*(B33_rec - B33_true_norm)/B33_true_norm);
        assert(abs((A33_n - A33_h)/A33_h) < 0.02, 'Patched A33 error >= 2%% at w=%.4f!', wk);
        assert(abs((A55_n - A55_h)/A55_h) < 0.02, 'Patched A55 error >= 2%% at w=%.4f!', wk);
    end

    %% 6. Positive-definiteness check for freshwater mass matrix (M_body + 1000 * Ainf_new)
    m_b = 1.125e6;
    I_b = [3.3788e8, 1.3221e8, 4.6934e8];
    M_body = diag(repmat([m_b, m_b, m_b, I_b(1), I_b(2), I_b(3)], 1, 8));
    eigOld = min(eig(0.5*(M_body + 1000*Ainf_orig + (M_body + 1000*Ainf_orig)')));
    eigNew = min(eig(M_body + 1000*Ainf_new));
    eigAinfNew = min(eig(Ainf_new));
    fprintf('\n[Stability] min eig(M + 1000*Ainf): orig=%.4e -> patched=%.4e kg (min eig(Ainf_new)=%.4e)\n', ...
        eigOld, eigNew, eigAinfNew);
    assert(eigNew > 0, 'Patched M + 1000*Ainf_new is NOT positive definite!');

    %% 7. Detect exact H5 dataset orientation per body & write patched inf_freq
    fprintf('\n--- [Write H5] Updating /body1..8/hydro_coeffs/added_mass/inf_freq ---\n');
    firstOrient = '';
    for b = 1:8
        ds = sprintf('/body%d/hydro_coeffs/added_mass/inf_freq', b);
        Ab_raw = h5read(h5Path, ds);
        Ab_d = double(Ab_raw);
        rows = (b-1)*6 + (1:6);
        refBlock = Ainf_orig(rows, :);

        if isequal(size(Ab_d), [6, 48])
            errDirect = max(abs(Ab_d - refBlock), [], 'all');
            if b == 1
                assert(errDirect < 1e-3 * max(abs(refBlock), [], 'all'), ...
                    'H5 body1 [6x48] mismatch vs hydro.Ainf (err=%.3e).', errDirect);
                firstOrient = '[6x48] direct';
            end
            Ab_out = cast(Ainf_new(rows, :), 'like', Ab_raw);
        elseif isequal(size(Ab_d), [48, 6])
            errTrans = max(abs(Ab_d' - refBlock), [], 'all');
            if b == 1
                assert(errTrans < 1e-3 * max(abs(refBlock), [], 'all'), ...
                    'H5 body1 [48x6] transposed mismatch vs hydro.Ainf (err=%.3e).', errTrans);
                firstOrient = '[48x6] transposed';
            end
            Ab_out = cast(Ainf_new(rows, :)', 'like', Ab_raw);
        else
            error('Unexpected dataset size for %s: [%s]', ds, num2str(size(Ab_d)));
        end

        h5write(h5Path, ds, Ab_out);
    end
    fprintf('[Write H5] All 8 bodies updated (layout: %s, class: %s).\n', firstOrient, class(Ab_raw));

    %% 8. Read-back verification from H5 file itself
    Ainf_rb = zeros(48, 48);
    for b = 1:8
        ds = sprintf('/body%d/hydro_coeffs/added_mass/inf_freq', b);
        Ab = double(h5read(h5Path, ds));
        if isequal(size(Ab), [48, 6]), Ab = Ab'; end
        Ainf_rb((b-1)*6+(1:6), :) = Ab;
    end
    rbErr = max(abs(Ainf_rb - Ainf_new), [], 'all');
    assert(rbErr < 1e-6 * max(abs(Ainf_new), [], 'all'), 'H5 read-back mismatch: %.3e', rbErr);
    fprintf('[Read-back] Max diff = %.3e | H5 total Ainf33/rho = %.4e m^3 (was %.4e m^3)\n', ...
        rbErr, sum(Ainf_rb(hIdx, hIdx), 'all'), sum(Ainf_orig(hIdx, hIdx), 'all'));

    %% 9. Save sidecar patched hydro struct (original hydro.mat untouched)
    hydro.Ainf = Ainf_new;
    if isfield(hydro, 'A_inf'), hydro.A_inf = Ainf_new; end
    save('megafloat_8body_hydro_ainf_patched.mat', 'hydro', 'Ainf_orig', 'Ainf_new', 'dA', '-v7.3');
    fprintf('[Sidecar] Saved megafloat_8body_hydro_ainf_patched.mat (original hydro.mat untouched).\n');

    fprintf('\n=== PATCH COMPLETE ===\n');
    fprintf('Next steps:\n');
    fprintf('  1. Move old float8_results/ aside (e.g. copyfile(''float8_results'',''float8_results_orig_ainf''))\n');
    fprintf('     or set float8_skip_existing = false in run_float8_matrix.m\n');
    fprintf('  2. Re-run >> run_float8_matrix (suggest V1_WL02_A .. V5_WL10_A)\n');
    fprintf('  3. Return patch_float8_h5_ainf_log.txt + updated output/ for final overlay check.\n');
end
