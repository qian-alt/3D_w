function [T, file_path] = save_metrics(model_name, n_vertices, seed_val, params, ...
    ber_master, ber_trans, ber_suff, ...
    q_encrypted, q_suff, q_trans, q_master)
% SAVE_METRICS  Build results table, save CSV, print formatted table.
%
%   T = save_metrics(model, n_vertices, seed, params, ...
%        ber_master, ber_trans, ber_suff, ...
%        q_encrypted, q_suff, q_trans, q_master)
%
%   params is a struct with fields:
%       sigma_master, sigma_trans, sigma_suff, Delta_num, Delta, T, S, n
%
%   q_* are structs returned by quality_metrics(), each containing
%       MSE, RMSE, MAE, SNR, PSNR, N
%
%   CSV saved to: results/quality_metrics/<model>_quality_metrics.csv
%   If file exists, a unique suffix (_001, _002, ...) is appended.

    % ---------- build table ----------------------------------------
    stages = {'encrypted'; 'suff'; 'trans'; 'master'};
    ber_vals = [NaN; ber_suff; ber_trans; ber_master];
    metrics  = {q_encrypted; q_suff; q_trans; q_master};

    n_rows = numel(stages);
    T = table();

    T.model         = repmat({model_name},     n_rows, 1);
    T.vertices      = repmat(n_vertices,       n_rows, 1);
    T.seed          = repmat(seed_val,         n_rows, 1);
    T.stage         = stages;

    T.sigma_master  = repmat(params.sigma_master,  n_rows, 1);
    T.sigma_trans   = repmat(params.sigma_trans,   n_rows, 1);
    T.sigma_suff    = repmat(params.sigma_suff,    n_rows, 1);
    T.Delta_num     = repmat(params.Delta_num,     n_rows, 1);
    T.Delta         = repmat(params.Delta,         n_rows, 1);
    T.T             = repmat(params.T,             n_rows, 1);
    T.S             = repmat(params.S,             n_rows, 1);
    T.n             = repmat(params.n,             n_rows, 1);

    T.MSE   = cellfun(@(s) s.MSE,  metrics);
    T.RMSE  = cellfun(@(s) s.RMSE, metrics);
    T.MAE   = cellfun(@(s) s.MAE,  metrics);
    T.SNR   = cellfun(@(s) s.SNR,  metrics);
    T.PSNR  = cellfun(@(s) s.PSNR, metrics);
    T.BER   = ber_vals;

    % ---------- print formatted table ------------------------------
    fprintf('\n========== 质量指标汇总 ==========\n');
    fprintf('模型: %s  顶点数: %d  种子: %d\n\n', model_name, n_vertices, seed_val);

    header = sprintf('%-10s %12s %12s %12s %10s %10s %8s', ...
        '阶段', 'MSE', 'RMSE', 'MAE', 'SNR(dB)', 'PSNR(dB)', 'BER');
    sep = repmat('-', 1, length(header));
    fprintf('%s\n%s\n', header, sep);

    for i = 1:n_rows
        stage_label = stages{i};
        snr_str  = format_dB(T.SNR(i));
        psnr_str = format_dB(T.PSNR(i));
        ber_str  = sprintf('%.4f', T.BER(i));
        if isnan(T.BER(i)), ber_str = '--'; end

        fprintf('%-10s %12.4f %12.4f %12.4f %10s %10s %8s\n', ...
            stage_label, T.MSE(i), T.RMSE(i), T.MAE(i), ...
            snr_str, psnr_str, ber_str);
    end
    fprintf('\n');

    % ---------- quality ordering check -----------------------------
    check_ordering(T);

    % ---------- save CSV -------------------------------------------
    if isfield(params, 'output_dir')
        out_dir = params.output_dir;
    else
        project_dir = fileparts(mfilename('fullpath'));
        out_dir = fullfile(project_dir, 'results', 'quality_metrics');
    end
    if ~exist(out_dir, 'dir')
        mkdir(out_dir);
    end

    safe_name = matlab.lang.makeValidName(model_name);
    base_name = fullfile(out_dir, [safe_name '_quality_metrics.csv']);

    % avoid silent overwrite
    file_path = unique_filename(base_name);
    writetable(T, file_path);
    fprintf('结果已保存至: %s\n', file_path);
end

%% ------ helper: format dB value (Inf → "Inf") -------------------------
function s = format_dB(val)
    if isinf(val)
        s = 'Inf';
    else
        s = sprintf('%.2f', val);
    end
end

%% ------ helper: unique filename with counter ---------------------------
function path = unique_filename(base)
    if ~isfile(base)
        path = base;
        return;
    end
    [p, f, e] = fileparts(base);
    for k = 1:999
        cand = fullfile(p, sprintf('%s_%03d%s', f, k, e));
        if ~isfile(cand)
            path = cand;
            return;
        end
    end
    % fallback: timestamp
    ts = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
    path = fullfile(p, sprintf('%s_%s%s', f, ts, e));
end

%% ------ helper: quality ordering check ---------------------------------
function check_ordering(T)
    % Expected: RMSE drops, SNR/PSNR rise across encrypted→suff→trans→master
    ok = true;
    % RMSE should decrease
    if ~(T.RMSE(1) >= T.RMSE(2) && T.RMSE(2) >= T.RMSE(3) && T.RMSE(3) >= T.RMSE(4))
        ok = false;
    end
    % SNR should increase
    if ~(T.SNR(1) <= T.SNR(2) && T.SNR(2) <= T.SNR(3) && T.SNR(3) <= T.SNR(4))
        ok = false;
    end

    if ~ok
        fprintf('[警告] 质量指标顺序不符合预期（RMSE应递减、SNR/PSNR应递增）。\n');
        fprintf('       这可能由噪声参数设置或随机种子导致，结果未修改。\n');
    else
        fprintf('[OK] 质量指标顺序符合预期。\n');
    end
end
