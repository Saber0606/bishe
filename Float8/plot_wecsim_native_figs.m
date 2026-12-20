%% plot_wecsim_native_figs.m
% Generate classic MATLAB / WEC-Sim native time-series response figures
% directly from saved `float8_results/*.mat` (NO re-simulation needed!).
%
% Produces visible MATLAB figure windows matching WEC-Sim's default
% `output.plotResponse` / `output.plotForces` style and saves both
% editable `.fig` and high-res `.png` files to `float8_native_figs/`.
%
% USAGE (Windows MATLAB R2025a in E:\S\科研\毕设\model\Float8):
%   >> plot_wecsim_native_figs

clear; clc;

resDir = 'float8_results';
outDir = 'float8_native_figs';
if ~isfolder(outDir), mkdir(outDir); end

% Show V2_WL04_A (primary mid-wavelength case, lam/L=0.4, T=8.79 s) in full detail
% plus V1_WL02_A..V5_WL10_A summary time histories.
targetCases = {'V1_WL02_A', 'V2_WL04_A', 'V3_WL06_A', 'V4_WL08_A', 'V5_WL10_A'};

for k = 1:numel(targetCases)
    cname = targetCases{k};
    fp = fullfile(resDir, [cname '.mat']);
    if ~isfile(fp)
        fprintf('[Skip] Missing %s\n', fp);
        continue;
    end
    d = load(fp);
    t = d.t(:);

    % 1) Body Response: Heave & Pitch (classic WEC-Sim plotResponse style)
    fResp = figure('Name', [cname ' - Body Response (Heave & Pitch)'], ...
        'NumberTitle', 'off', 'Color', 'w', 'Position', [80 + 25*k, 80 + 20*k, 960, 620]);

    subplot(2, 1, 1); hold on; grid on; box on;
    for b = [1, 2, 4, 8]
        z = d.pos(:, 3, b) - d.cg0(b, 3);
        plot(t, z, 'LineWidth', 1.1, 'DisplayName', sprintf('Body %d (x=%.2f m)', b, d.cg0(b, 1)));
    end
    ylabel('Heave Response (m)');
    title(sprintf('%s (T = %.2f s): Body Heave Time Series', strrep(cname, '_', '\_'), d.cfg.wavePeriod));
    legend('Location', 'northeast', 'NumColumns', 2);
    xlim([0, t(end)]);

    subplot(2, 1, 2); hold on; grid on; box on;
    for b = [1, 2, 4, 8]
        ryDeg = d.pos(:, 5, b) * 180 / pi;
        plot(t, ryDeg, 'LineWidth', 1.1, 'DisplayName', sprintf('Body %d (x=%.2f m)', b, d.cg0(b, 1)));
    end
    xlabel('Time (s)');
    ylabel('Pitch Response (deg)');
    title(sprintf('%s (T = %.2f s): Body Pitch Time Series', strrep(cname, '_', '\_'), d.cfg.wavePeriod));
    legend('Location', 'northeast', 'NumColumns', 2);
    xlim([0, t(end)]);

    saveas(fResp, fullfile(outDir, [cname '_body_response.png']));
    savefig(fResp, fullfile(outDir, [cname '_body_response.fig']));

    % 2) Joint Loads: Bending Moment My & Vertical Shear Fz (classic constraint wrench plot)
    fForce = figure('Name', [cname ' - Constraint Forces & Moments'], ...
        'NumberTitle', 'off', 'Color', 'w', 'Position', [140 + 25*k, 60 + 20*k, 960, 620]);

    subplot(2, 1, 1); hold on; grid on; box on;
    for ic = [1, 2, 4, 6]
        MyMNm = d.conForces(:, 5, ic) / 1e6;
        plot(t, MyMNm, 'LineWidth', 1.1, 'DisplayName', sprintf('Constraint %d (H%d)', ic, ic));
    end
    ylabel('Bending Moment M_y (MN\cdotm)');
    title(sprintf('%s (T = %.2f s): Interface Bending Moment M_y(t)', strrep(cname, '_', '\_'), d.cfg.wavePeriod));
    legend('Location', 'northeast', 'NumColumns', 2);
    xlim([0, t(end)]);

    subplot(2, 1, 2); hold on; grid on; box on;
    for ic = [1, 2, 4, 6]
        FzMN = d.conForces(:, 3, ic) / 1e6;
        plot(t, FzMN, 'LineWidth', 1.1, 'DisplayName', sprintf('Constraint %d (H%d)', ic, ic));
    end
    xlabel('Time (s)');
    ylabel('Shear Force F_z (MN)');
    title(sprintf('%s (T = %.2f s): Interface Vertical Shear Force F_z(t)', strrep(cname, '_', '\_'), d.cfg.wavePeriod));
    legend('Location', 'northeast', 'NumColumns', 2);
    xlim([0, t(end)]);

    saveas(fForce, fullfile(outDir, [cname '_joint_loads.png']));
    savefig(fForce, fullfile(outDir, [cname '_joint_loads.fig']));

    % 3) Extra zoomed steady-state view for primary V2_WL04_A (all 8 bodies + 7 hinges)
    if strcmp(cname, 'V2_WL04_A')
        tZoom = [max(0, t(end) - 4*d.cfg.wavePeriod), t(end)];
        fZoom = figure('Name', 'V2_WL04_A - All 8 Bodies & 7 Hinges (Steady Zoom)', ...
            'NumberTitle', 'off', 'Color', 'w', 'Position', [220, 100, 1000, 650]);
        subplot(2, 1, 1); hold on; grid on; box on;
        for b = 1:8
            plot(t, d.pos(:, 3, b) - d.cg0(b, 3), 'LineWidth', 1.1, ...
                'DisplayName', sprintf('Body %d', b));
        end
        xlim(tZoom); ylabel('Heave (m)');
        title('V2\_WL04\_A (T = 8.79 s): All 8 Bodies Heave (Last 4 Cycles)');
        legend('Location', 'eastoutside');

        subplot(2, 1, 2); hold on; grid on; box on;
        for ic = 1:7
            plot(t, d.conForces(:, 5, ic) / 1e6, 'LineWidth', 1.1, ...
                'DisplayName', sprintf('Hinge %d', ic));
        end
        xlim(tZoom); xlabel('Time (s)'); ylabel('M_y (MN\cdotm)');
        title('V2\_WL04\_A (T = 8.79 s): All 7 Hinges Bending Moment (Last 4 Cycles)');
        legend('Location', 'eastoutside');

        saveas(fZoom, fullfile(outDir, 'V2_WL04_A_steady_all_bodies_hinges.png'));
        savefig(fZoom, fullfile(outDir, 'V2_WL04_A_steady_all_bodies_hinges.fig'));
    end
end

fprintf('[DONE] Native MATLAB figures popped up and saved (.png + .fig) in: %s\\\n', outDir);
