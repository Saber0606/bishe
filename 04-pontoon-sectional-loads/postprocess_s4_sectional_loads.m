function summaryOut = postprocess_s4_sectional_loads(resDir)
%% postprocess_s4_sectional_loads.m
% 阶段 4 下浮筒 15 截面内力统计与 S355 Von Mises 应力校核脚本 (路线 V2.7 §6.2–§6.3)
%
% 用法:
%   >> postprocess_s4_sectional_loads('s4_results')
%
% 截面几何常数 (外形 B x H = 12.5 x 7.0 m):
%   1) 主用壁厚 t_eq = 37.6 mm: As=1.460 m^2, I_垂=13.46 m^4, I_水=32.43 m^4, J=29.12 m^4
%   2) 下界包络 t = 30.0 mm:   As=1.1664 m^2, I_垂=10.7775 m^4, I_水=25.9502 m^4, J=23.3156 m^4
%   3) S355 强度基准: sigma_y = 355 MPa, [sigma] = 355/1.5 = 236.67 MPa (工程许用),
%      DNV-OS-C101 材料系数 gamma_m = 1.15 -> 308.70 MPa

if nargin < 1 || isempty(resDir)
    resDir = 's4_results';
end
assert(isfolder(resDir), '结果目录不存在: %s', resDir);

B = 12.5; H = 7.0;
sec376 = struct('name', 't37_6mm', 't', 0.0376, 'As', 1.460,  'Iy', 13.46,    'Iz', 32.43,    'J', 29.12,   'Am', (B-0.0376)*(H-0.0376));
sec300 = struct('name', 't30_0mm', 't', 0.0300, 'As', 1.1664, 'Iy', 10.7775,  'Iz', 25.9502,  'J', 23.3156, 'Am', (B-0.0300)*(H-0.0300));
sigmaY = 355.0;       % [MPa]
sigmaAllow = 355.0 / 1.5;

chainLabels = {'180', '180', '180', '180', '180', ...
                '60',  '60',  '60',  '60',  '60', ...
               '300', '300', '300', '300', '300'};
ifaceLabels = {'I-0', 'I-1', 'I-2', 'I-3', 'I-4', ...
               'I-0', 'I-1', 'I-2', 'I-3', 'I-4', ...
               'I-0', 'I-1', 'I-2', 'I-3', 'I-4'};
radLocs = [7.4090, 16.9108, 26.4125, 35.9143, 45.4160];

mats = dir(fullfile(resDir, '*.mat'));
keep = false(numel(mats), 1);
for i = 1:numel(mats)
    if ~startsWith(mats(i).name, 'Aeroloads') && ~startsWith(mats(i).name, 's4_case')
        keep(i) = true;
    end
end
mats = mats(keep);
assert(~isempty(mats), '%s 中未找到工况 .mat 结果文件', resDir);

txtLines = {};
txtLines{end+1} = sprintf('=== Stage 4 Pontoon 15-Section Internal Loads & Von Mises Stress Report (%s) ===', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
txtLines{end+1} = sprintf('Geometry: B=%.1f m, H=%.1f m | S355: sigma_y=%.1f MPa, [sigma]=%.2f MPa (SF=1.5)', B, H, sigmaY, sigmaAllow);

csvRows = {};
summaryOut = struct();
summaryOut.cases = struct();

for im = 1:numel(mats)
    fp = fullfile(resDir, mats(im).name);
    d = load(fp);
    if ~isfield(d, 'constraintForces') || ~isfield(d, 't')
        continue;
    end
    cname = erase(mats(im).name, '.mat');
    t = d.t(:);
    cfg = d.cfg;
    iWin = s4_steady_mask(t, cfg);
    tWin = t(iWin);

    txtLines{end+1} = '';
    txtLines{end+1} = sprintf('--- Case: %s (slx=%s, wave=%s, H=%.2f, T=%.2f, dir=%.0f, wind=%.2f, dt=%.1e, win=[%.1f, %.1f]s) ---', ...
        cname, cfg.slxFile, cfg.waveType, cfg.waveHeight, cfg.wavePeriod, cfg.waveDir, cfg.windSpeed, cfg.dt, tWin(1), tWin(end));
    txtLines{end+1} = sprintf('  %-4s %-4s %-7s | %8s %8s %8s | %8s %8s %8s | %8s %8s | %6s %6s', ...
        'Arm', 'Sec', 'r(m)', 'N_absMN', 'Vz_absMN', 'Vy_absMN', 'T_absMNm', 'My_absMNm', 'Mz_absMNm', 'VM37.6', 'VM30.0', 'SF37.6', 'SF30.0');

    caseSecs = [];
    maxVM376 = -inf; maxSecIdx = 1;
    maxVM300 = -inf;

    for ic = 1:15
        Fsec = d.constraintForces(iWin, :, ic); % [N, Vy, Vz, T, My, Mz]
        N  = Fsec(:, 1); Vy = Fsec(:, 2); Vz = Fsec(:, 3);
        T  = Fsec(:, 4); My = Fsec(:, 5); Mz = Fsec(:, 6);

        [sig376, tau376, vm376] = s4_calc_vm_stress(N, Vy, Vz, T, My, Mz, B, H, sec376);
        [sig300, tau300, vm300] = s4_calc_vm_stress(N, Vy, Vz, T, My, Mz, B, H, sec300);

        sMax376 = max(vm376);
        sMax300 = max(vm300);
        if sMax376 > maxVM376
            maxVM376 = sMax376; maxVM300 = sMax300; maxSecIdx = ic;
        end

        rPos = radLocs(mod(ic - 1, 5) + 1);
        sf376 = sigmaY / max(sMax376, 1e-9);
        sf300 = sigmaY / max(sMax300, 1e-9);

        txtLines{end+1} = sprintf('  %-4s %-4s %7.4f | %8.3f %8.3f %8.3f | %8.2f %8.2f %8.2f | %8.2f %8.2f | %6.2f %6.2f', ...
            chainLabels{ic}, ifaceLabels{ic}, rPos, ...
            max(abs(N))/1e6, max(abs(Vz))/1e6, max(abs(Vy))/1e6, ...
            max(abs(T))/1e6, max(abs(My))/1e6, max(abs(Mz))/1e6, ...
            sMax376, sMax300, sf376, sf300);

        secStruct = struct( ...
            'armDeg', chainLabels{ic}, 'iface', ifaceLabels{ic}, 'r_m', rPos, ...
            'mean', mean(Fsec, 1), 'std', std(Fsec, 0, 1), ...
            'max', max(Fsec, [], 1), 'min', min(Fsec, [], 1), 'absMax', max(abs(Fsec), [], 1), ...
            'sigmaMax_376_MPa', max(sig376), 'tauMax_376_MPa', max(tau376), ...
            'vmMax_376_MPa', sMax376, 'vmMean_376_MPa', mean(vm376), 'vmRms_376_MPa', sqrt(mean(vm376.^2)), ...
            'vmMax_300_MPa', sMax300, 'vmMean_300_MPa', mean(vm300), 'vmRms_300_MPa', sqrt(mean(vm300.^2)), ...
            'SFy_376', sf376, 'SFy_300', sf300);
        if ic == 1
            caseSecs = repmat(secStruct, 15, 1);
        else
            caseSecs(ic) = secStruct;
        end

        csvRows(end+1, :) = {cname, ic, chainLabels{ic}, ifaceLabels{ic}, rPos, ...
            mean(N)/1e6, max(abs(N))/1e6, max(abs(Vy))/1e6, max(abs(Vz))/1e6, ...
            max(abs(T))/1e6, mean(My)/1e6, max(abs(My))/1e6, max(abs(Mz))/1e6, ...
            sMax376, sMax300, sf376, sf300}; %#ok<AGROW>
    end

    txtLines{end+1} = sprintf('  => Controlling Section: %s deg %s (r=%.4f m) | VM_37.6=%.2f MPa (SFy=%.2f) | VM_30.0=%.2f MPa (SFy=%.2f)', ...
        chainLabels{maxSecIdx}, ifaceLabels{maxSecIdx}, radLocs(mod(maxSecIdx-1,5)+1), ...
        maxVM376, sigmaY/maxVM376, maxVM300, sigmaY/maxVM300);

    summaryOut.cases.(matlab.lang.makeValidName(cname)) = struct( ...
        'caseName', cname, 'winStart', tWin(1), 'winEnd', tWin(end), ...
        'controllingArm', chainLabels{maxSecIdx}, 'controllingIface', ifaceLabels{maxSecIdx}, ...
        'maxVM_376_MPa', maxVM376, 'maxVM_300_MPa', maxVM300, 'sections', caseSecs);
end

% 写入 TXT / CSV / JSON
txtFile  = fullfile(resDir, 's4_sectional_loads_report.txt');
csvFile  = fullfile(resDir, 's4_sectional_loads_summary.csv');
jsonFile = fullfile(resDir, 's4_sectional_loads_summary.json');

fid = fopen(txtFile, 'w');
if fid ~= -1
    for i = 1:numel(txtLines)
        fprintf(fid, '%s\n', txtLines{i});
    end
    fclose(fid);
end

if ~isempty(csvRows)
    Tcsv = cell2table(csvRows, 'VariableNames', { ...
        'Case', 'ConstraintIdx', 'ArmDeg', 'Interface', 'r_m', ...
        'N_mean_MN', 'N_absMax_MN', 'Vy_absMax_MN', 'Vz_absMax_MN', ...
        'T_absMax_MNm', 'My_mean_MNm', 'My_absMax_MNm', 'Mz_absMax_MNm', ...
        'VM_max_37_6mm_MPa', 'VM_max_30_0mm_MPa', 'SFy_37_6mm', 'SFy_30_0mm'});
    writetable(Tcsv, csvFile);
end

fidJ = fopen(jsonFile, 'w');
if fidJ ~= -1
    fprintf(fidJ, '%s\n', jsonencode(summaryOut, 'PrettyPrint', true));
    fclose(fidJ);
end

fprintf('[Postprocess DONE] 已生成:\n  %s\n  %s\n  %s\n', txtFile, csvFile, jsonFile);
end

function iWin = s4_steady_mask(t, cfg)
    tEnd = t(end);
    switch lower(cfg.waveType)
        case {'nowave', 'nowavecic'}
            t0 = max(0.5 * tEnd, tEnd - 20.0);
        case 'regular'
            T = max(cfg.wavePeriod, 1.0);
            tSkip = max(cfg.rampTime + 2.0 * T, 0.65 * tEnd);
            if tEnd - tSkip < T
                tSkip = max(cfg.rampTime, tEnd - 2.0 * T);
            end
            nCyc = max(1, floor((tEnd - tSkip) / T));
            t0 = tEnd - nCyc * T;
        case 'irregular'
            t0 = min(max(cfg.rampTime, 100.0), 0.4 * tEnd);
        otherwise
            t0 = 0.5 * tEnd;
    end
    iWin = t >= t0;
end

function [sigmaMaxMPa, tauMaxMPa, vmMPa] = s4_calc_vm_stress(N, Vy, Vz, T, My, Mz, B, H, sec)
    sigmaMaxMPa = (abs(N) ./ sec.As + abs(My) .* (H / 2.0) ./ sec.Iy + abs(Mz) .* (B / 2.0) ./ sec.Iz) / 1e6;
    tauMaxMPa   = (abs(T) ./ (2.0 * sec.Am * sec.t) + abs(Vz) ./ (2.0 * H * sec.t) + abs(Vy) ./ (2.0 * B * sec.t)) / 1e6;
    vmMPa       = sqrt(sigmaMaxMPa.^2 + 3.0 .* tauMaxMPa.^2);
end
