function summaryOut = postprocess_float8(resDir)
%% postprocess_float8.m — Float8 Stage 5 Extraction, QA & Dual-Scale Plots
%
% Extracts steady-state harmonic amplitudes over integer trailing cycles:
%   - 8 body-center vertical RAOs (|z_cg|/A)
%   - Full 9-station L/8 vertical RAOs (x = -150..+150 m, incl. bow/stern edges)
%     using exact kinematics z(x_c + dx) = z_c - dx * sin(theta_y), plus
%     7-hinge vertical displacement continuity residuals max|z_L - z_R|
%   - 7 hinge vertical bending moment RAOs |My|/A in MN*m/m and kgf*m/cm
%     (using col 5 for Gimbal A/B1/B2 and col 6 local Mz for Revolute C)
%   - Automated checks:
%       * Constitutive |My| vs Ky*|theta_y|
%       * Group C (Revolute) vs Group A (Gimbal) equivalence (< 0.5%)
%       * Seawater (SW 9225 t) vs Freshwater (FW 9000 t) RAO sensitivity (< 1%)
%       * A vs B1 vs B2 bending moment and hinge-kink bias quantification
%   - Generates 4 publication figures in float8_results/:
%       fig1_rao_wavelengths.png, fig2_bending_moment_dual_axis.png,
%       fig3_hinge_location_ab1b2.png, fig4_v6_pure_hinge_ab1b2.png

if nargin < 1 || isempty(resDir)
    resDir = 'float8_results';
end
assert(isfolder(resDir), 'Result folder not found: %s', resDir);

Ls = 37.5;
L  = 300.0;
scale3 = 30.77^3;
mConvFactor = 980.665 * scale3; % 28.5695 MN*m/m per (kgf*m/cm)
xCenters = -131.25 + Ls * (0:7);
xStations = -150.0 + Ls * (0:8); % 9 L/8 stations
xHinges = -112.5 + Ls * (0:6);

mats = dir(fullfile(resDir, '*.mat'));
assert(~isempty(mats), 'No case .mat files found in %s', resDir);

summaryOut = struct();
cases = struct();
raoRows = {};
bmRows = {};
txtLines = {};
txtLines{end+1} = sprintf('=== Float8 Post-Processing Summary (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));

for im = 1:numel(mats)
    fp = fullfile(resDir, mats(im).name);
    d = load(fp);
    if ~isfield(d, 'pos') || ~isfield(d, 'conForces')
        continue;
    end
    cname = erase(mats(im).name, '.mat');
    cfg = d.cfg;
    t = d.t(:);

    if strcmpi(cfg.waveType, 'noWaveCIC') || cfg.waveAmp <= 0
        mask = t >= max(30.0, t(end) - 20.0);
        heave = squeeze(d.pos(mask, 3, :)) - reshape(d.cg0(:, 3), 1, 8);
        myMax = max(abs(d.conForces(mask, 5, 1:7)), [], 'all');
        txtLines{end+1} = sprintf('[%s] Max|Heave|=%.4f mm | Max|My|=%.4f N*m | C8_vert=%.2e', ...
            cname, max(abs(heave(:)))*1e3, myMax, max(abs(d.conForces(mask, [3,4,5], 8)), [], 'all'));
        cases.(cname) = struct('maxHeaveMm', max(abs(heave(:)))*1e3, 'maxMyNm', myMax);
        continue;
    end

    T = cfg.wavePeriod;
    omega = 2.0 * pi / T;
    nCyc = f8_select_cycles(T);
    winLen = nCyc * T;
    tStart = max(cfg.rampTime + 5.0, t(end) - winLen);
    mask = (t >= tStart) & (t <= t(end));
    tw = t(mask);
    amp = cfg.waveAmp;

    % 1) 8 body centers vertical RAO
    zCentersAmp = zeros(1, 8);
    zCentersTs  = zeros(numel(tw), 8);
    ryTs        = zeros(numel(tw), 8);
    for b = 1:8
        zc = d.pos(mask, 3, b) - d.cg0(b, 3);
        ry = d.pos(mask, 5, b);
        zCentersTs(:, b) = zc;
        ryTs(:, b)       = ry;
        zCentersAmp(b)   = f8_harmonic_amp(tw, zc, omega) / amp;
    end

    % 2) Full 9 L/8 stations vertical RAO & hinge continuity residual
    zLeftTs  = zeros(numel(tw), 9);
    zRightTs = zeros(numel(tw), 9);
    % Station 1 (-150): Body 1 left edge (dx = -Ls/2)
    zRightTs(:, 1) = zCentersTs(:, 1) - (-0.5*Ls) * sin(ryTs(:, 1));
    zLeftTs(:, 1)  = zRightTs(:, 1);
    % Stations 2..8 (7 interfaces)
    contErr = zeros(1, 7);
    for j = 1:7
        zL = zCentersTs(:, j)   - (+0.5*Ls) * sin(ryTs(:, j));
        zR = zCentersTs(:, j+1) - (-0.5*Ls) * sin(ryTs(:, j+1));
        zLeftTs(:, j+1)  = zL;
        zRightTs(:, j+1) = zR;
        contErr(j) = max(abs(zL - zR));
    end
    % Station 9 (+150): Body 8 right edge (dx = +Ls/2)
    zLeftTs(:, 9)  = zCentersTs(:, 8) - (+0.5*Ls) * sin(ryTs(:, 8));
    zRightTs(:, 9) = zLeftTs(:, 9);

    zStationsAmp = zeros(1, 9);
    for s = 1:9
        zAvg = 0.5 * (zLeftTs(:, s) + zRightTs(:, s));
        zStationsAmp(s) = f8_harmonic_amp(tw, zAvg, omega) / amp;
    end

    % 3) 7 hinge bending moments |My|/A (col 5 for Gimbal, col 6 local Mz for Group C)
    mCol = 5;
    if strcmpi(cfg.group, 'C')
        mCol = 6;
    end
    myProtoAmp = zeros(1, 7);
    myModelAmp = zeros(1, 7);
    constRelErr = NaN(1, 7);
    for j = 1:7
        myTs = d.conForces(mask, mCol, j);
        mA = f8_harmonic_amp(tw, myTs, omega) / amp;
        myProtoAmp(j) = mA / 1e6;          % [MN*m/m]
        myModelAmp(j) = mA / mConvFactor;  % [kgf*m/cm]

        if ~isempty(d.flexAngles)
            if strcmpi(cfg.group, 'C')
                qy = d.flexAngles(mask, 1, j);
            else
                qy = d.flexAngles(mask, 2, j);
            end
            kyJ = cfg.hingeRestKy;
            if j == 1
                kyJ = cfg.hinge1Ky;
            end
            qA = f8_harmonic_amp(tw, qy, omega) / amp;
            if kyJ > 0 && mA > 1e3
                constRelErr(j) = abs(mA - kyJ * qA) / mA * 100;
            end
        end
    end

    c8Max = max(abs(d.conForces(mask, [3, 4, 5], 8)), [], 'all');
    txtLines{end+1} = sprintf('[%s] T=%.2fs (%dT) | BowEdge RAO=%.4f | Mid RAO=%.4f | MaxMy=%.2f MNm/m (%.2f kgm/cm) | ContMax=%.2e m | ConstErr=%.3f%% | C8=%.2e', ...
        cname, T, nCyc, zStationsAmp(1), zStationsAmp(5), max(myProtoAmp), max(myModelAmp), max(contErr), max(constRelErr), c8Max);

    cases.(cname) = struct( ...
        'T', T, 'group', cfg.group, 'fluidMode', cfg.fluidMode, ...
        'xCenters', xCenters, 'xStations', xStations, 'xHinges', xHinges, ...
        'xPlotCenters', -xCenters / (L/2), 'xPlotStations', -xStations / (L/2), 'xPlotHinges', -xHinges / (L/2), ...
        'zCentersRAO', zCentersAmp, 'zStationsRAO', zStationsAmp, ...
        'myMNmPerM', myProtoAmp, 'myKgfMCm', myModelAmp, ...
        'maxContErrM', max(contErr), 'maxConstErrPct', max(constRelErr));

    for s = 1:9
        raoRows(end+1, :) = {cname, cfg.group, T, s, xStations(s), -xStations(s)/(L/2), zStationsAmp(s)}; %#ok<AGROW>
    end
    for j = 1:7
        bmRows(end+1, :) = {cname, cfg.group, T, j, xHinges(j), -xHinges(j)/(L/2), myProtoAmp(j), myModelAmp(j)}; %#ok<AGROW>
    end
end

%% Quantitative Equivalence & Sensitivity Checks
if isfield(cases, 'V2_WL04_A') && isfield(cases, 'V2_WL04_C')
    rDiff = max(abs(cases.V2_WL04_C.zStationsRAO - cases.V2_WL04_A.zStationsRAO)) / max(cases.V2_WL04_A.zStationsRAO) * 100;
    mDiff = max(abs(cases.V2_WL04_C.myMNmPerM - cases.V2_WL04_A.myMNmPerM)) / max(cases.V2_WL04_A.myMNmPerM) * 100;
    txtLines{end+1} = sprintf('[Check Group C vs A @ V2_WL04] RAO MaxDiff = %.4f%% | My MaxDiff = %.4f%% (<0.5%%)', rDiff, mDiff);
    summaryOut.checkCvsA = struct('raoMaxDiffPct', rDiff, 'myMaxDiffPct', mDiff);
end

if isfield(cases, 'V2_WL04_A') && isfield(cases, 'V2_WL04_A_SW')
    rSw = max(abs(cases.V2_WL04_A_SW.zStationsRAO - cases.V2_WL04_A.zStationsRAO)) / max(cases.V2_WL04_A.zStationsRAO) * 100;
    mSw = max(abs(cases.V2_WL04_A_SW.myMNmPerM - cases.V2_WL04_A.myMNmPerM)) / max(cases.V2_WL04_A.myMNmPerM) * 100;
    txtLines{end+1} = sprintf('[Check Seawater vs Freshwater @ V2_WL04] RAO MaxDiff = %.4f%% (<1%%) | My MaxDiff = %.4f%%', rSw, mSw);
    summaryOut.checkSWvsFW = struct('raoMaxDiffPct', rSw, 'myMaxDiffPct', mSw);
end

if isfield(cases, 'V2_WL04_A') && isfield(cases, 'V2_WL04_B1') && isfield(cases, 'V2_WL04_B2')
    eB1 = max(abs(cases.V2_WL04_B1.myMNmPerM - cases.V2_WL04_A.myMNmPerM)) / max(cases.V2_WL04_A.myMNmPerM) * 100;
    eB2 = max(abs(cases.V2_WL04_B2.myMNmPerM - cases.V2_WL04_A.myMNmPerM)) / max(cases.V2_WL04_A.myMNmPerM) * 100;
    txtLines{end+1} = sprintf('[Check Location Sensitivity @ V2_WL04] B1 My MaxDev = %.2f%% | B2 My MaxDev = %.2f%%', eB1, eB2);
    summaryOut.checkLocV2 = struct('b1MyDevPct', eB1, 'b2MyDevPct', eB2);
end

summaryOut.cases = cases;

%% Save Text, JSON, and CSV Reports
fidT = fopen(fullfile(resDir, 'float8_summary.txt'), 'w');
for k = 1:numel(txtLines)
    fprintf('%s\n', txtLines{k});
    if fidT ~= -1, fprintf(fidT, '%s\n', txtLines{k}); end
end
if fidT ~= -1, fclose(fidT); end

fidJ = fopen(fullfile(resDir, 'float8_summary.json'), 'w');
if fidJ ~= -1
    fprintf(fidJ, '%s\n', jsonencode(summaryOut, 'PrettyPrint', true));
    fclose(fidJ);
end

if ~isempty(raoRows)
    T_rao = cell2table(raoRows, 'VariableNames', {'Case','Group','Period_s','StationIdx','x_m','x_plot','RAO'});
    writetable(T_rao, fullfile(resDir, 'float8_rao_stations.csv'));
end
if ~isempty(bmRows)
    T_bm = cell2table(bmRows, 'VariableNames', {'Case','Group','Period_s','HingeIdx','x_m','x_plot','My_MNm_per_m','My_kgfm_per_cm'});
    writetable(T_bm, fullfile(resDir, 'float8_bending_moments.csv'));
end

%% Generate 4 Core Verification Figures
f8_plot_deliverables(cases, resDir);
end

%% ==================== Helpers ====================
function nCyc = f8_select_cycles(T)
    if T <= 6.5
        nCyc = 8;
    elseif T <= 9.5
        nCyc = 6;
    else
        nCyc = 5;
    end
end

function amp = f8_harmonic_amp(t, y, omega)
    y = y(:); t = t(:);
    X = [ones(size(t)), cos(omega * t), sin(omega * t)];
    beta = X \ y;
    amp = hypot(beta(2), beta(3));
end

function f8_plot_deliverables(cases, resDir)
    % Fig 1: Vertical displacement RAO across wavelengths (Group A, mirrored x_plot matching Yago Fig. 12)
    wlList = {{'V1_WL02_A','\lambda_\infty/L=0.2 (6.20 s)'}, {'V2_WL04_A','\lambda_\infty/L=0.4 (8.79 s)'}, ...
              {'V3_WL06_A','\lambda_\infty/L=0.6 (10.74 s)'}, {'V4_WL08_A','\lambda_\infty/L=0.8 (12.40 s)'}, ...
              {'V5_WL10_A','\lambda_\infty/L=1.0 (13.86 s)'}};
    f1 = figure('Visible', 'off', 'Position', [100, 100, 1100, 620]);
    for k = 1:numel(wlList)
        cname = wlList{k}{1}; lbl = wlList{k}{2};
        if isfield(cases, cname)
            subplot(2, 3, k);
            c = cases.(cname);
            plot(c.xPlotStations, c.zStationsRAO, '-o', 'LineWidth', 1.6, 'MarkerSize', 5); grid on;
            xlim([-1.05, 1.05]); ylim([0, 1.25]);
            xlabel('x / (L/2)  [+1 = Wave-facing]'); ylabel('|z| / \zeta_a');
            title(lbl);
        end
    end
    sgtitle('Float8 Group A: 9-Station Vertical Displacement RAO (vs Yago & Endo 1996 Fig. 12)');
    saveas(f1, fullfile(resDir, 'fig1_rao_wavelengths.png'));
    close(f1);

    % Fig 2: Bending moment amplitude dual axis (MN*m/m & kgf*m/cm, matching Fig. 14)
    f2 = figure('Visible', 'off', 'Position', [100, 100, 1100, 620]);
    for k = 1:numel(wlList)
        cname = wlList{k}{1}; lbl = wlList{k}{2};
        if isfield(cases, cname)
            subplot(2, 3, k);
            c = cases.(cname);
            yyaxis left;
            plot(c.xPlotHinges, c.myMNmPerM, '-s', 'LineWidth', 1.6, 'MarkerSize', 5);
            ylabel('M_y / \zeta_a (MN\cdotm/m)');
            yyaxis right;
            plot(c.xPlotHinges, c.myKgfMCm, '--', 'LineWidth', 1.0);
            ylabel('Model (kgf\cdotm/cm)');
            grid on; xlim([-1.05, 1.05]);
            xlabel('x / (L/2)  [+1 = Wave-facing]');
            title(lbl);
        end
    end
    sgtitle('Float8 Group A: Longitudinal Bending Moment Amplitude (vs Yago & Endo 1996 Fig. 14)');
    saveas(f2, fullfile(resDir, 'fig2_bending_moment_dual_axis.png'));
    close(f2);

    % Fig 3: A vs B1 vs B2 at V2_WL04 (RAO + Bending Moment)
    if isfield(cases, 'V2_WL04_A') && isfield(cases, 'V2_WL04_B1') && isfield(cases, 'V2_WL04_B2')
        f3 = figure('Visible', 'off', 'Position', [100, 100, 1000, 440]);
        subplot(1, 2, 1); hold on; grid on;
        plot(cases.V2_WL04_A.xPlotStations,  cases.V2_WL04_A.zStationsRAO,  '-ok', 'LineWidth', 1.8);
        plot(cases.V2_WL04_B1.xPlotStations, cases.V2_WL04_B1.zStationsRAO, '--^b', 'LineWidth', 1.4);
        plot(cases.V2_WL04_B2.xPlotStations, cases.V2_WL04_B2.zStationsRAO, ':vr', 'LineWidth', 1.4);
        xlabel('x / (L/2)'); ylabel('|z| / \zeta_a'); title('V2\_WL04: Displacement RAO');
        legend('A (Interface)', 'B1 (Upstream CG)', 'B2 (Downstream CG)', 'Location', 'best');
        subplot(1, 2, 2); hold on; grid on;
        plot(cases.V2_WL04_A.xPlotHinges,  cases.V2_WL04_A.myMNmPerM,  '-ok', 'LineWidth', 1.8);
        plot(cases.V2_WL04_B1.xPlotHinges, cases.V2_WL04_B1.myMNmPerM, '--^b', 'LineWidth', 1.4);
        plot(cases.V2_WL04_B2.xPlotHinges, cases.V2_WL04_B2.myMNmPerM, ':vr', 'LineWidth', 1.4);
        xlabel('x / (L/2)'); ylabel('M_y / \zeta_a (MN\cdotm/m)'); title('V2\_WL04: Joint Bending Moment');
        legend('A (Interface)', 'B1 (Upstream CG)', 'B2 (Downstream CG)', 'Location', 'best');
        saveas(f3, fullfile(resDir, 'fig3_hinge_location_ab1b2.png'));
        close(f3);
    end

    % Fig 4: V6 pure hinge A vs B1 vs B2
    if isfield(cases, 'V6_Mech_Hinge0_A') && isfield(cases, 'V6_Mech_Hinge0_B1') && isfield(cases, 'V6_Mech_Hinge0_B2')
        f4 = figure('Visible', 'off', 'Position', [100, 100, 1000, 440]);
        subplot(1, 2, 1); hold on; grid on;
        plot(cases.V6_Mech_Hinge0_A.xStations/300,  cases.V6_Mech_Hinge0_A.zStationsRAO,  '-ok', 'LineWidth', 1.8);
        plot(cases.V6_Mech_Hinge0_B1.xStations/300, cases.V6_Mech_Hinge0_B1.zStationsRAO, '--^b', 'LineWidth', 1.4);
        plot(cases.V6_Mech_Hinge0_B2.xStations/300, cases.V6_Mech_Hinge0_B2.zStationsRAO, ':vr', 'LineWidth', 1.4);
        xline(-0.375, '--k', 'x/L=-0.375');
        xlabel('x / L  [-0.5 = Wave-facing]'); ylabel('|z| / \zeta_a'); title('V6 Pure Hinge: Kink Shift');
        legend('A (Interface)', 'B1 (Upstream CG)', 'B2 (Downstream CG)', 'Location', 'best');
        subplot(1, 2, 2); hold on; grid on;
        plot(cases.V6_Mech_Hinge0_A.xHinges/300,  cases.V6_Mech_Hinge0_A.myMNmPerM,  '-ok', 'LineWidth', 1.8);
        plot(cases.V6_Mech_Hinge0_B1.xHinges/300, cases.V6_Mech_Hinge0_B1.myMNmPerM, '--^b', 'LineWidth', 1.4);
        plot(cases.V6_Mech_Hinge0_B2.xHinges/300, cases.V6_Mech_Hinge0_B2.myMNmPerM, ':vr', 'LineWidth', 1.4);
        xline(-0.375, '--k', 'x/L=-0.375');
        xlabel('x / L'); ylabel('M_y / \zeta_a (MN\cdotm/m)'); title('V6 Pure Hinge: Zero-Moment Point');
        legend('A (Interface)', 'B1 (Upstream CG)', 'B2 (Downstream CG)', 'Location', 'best');
        saveas(f4, fullfile(resDir, 'fig4_v6_pure_hinge_ab1b2.png'));
        close(f4);
    end
end
