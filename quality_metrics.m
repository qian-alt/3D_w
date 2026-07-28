function result = quality_metrics(reference, test)
% QUALITY_METRICS  Compute objective quality metrics between reference and test signals.
%
%   result = quality_metrics(reference, test) returns a struct with fields:
%       MSE   – Mean Squared Error
%       RMSE  – Root Mean Squared Error
%       MAE   – Mean Absolute Error
%       SNR   – Signal-to-Noise Ratio (dB)
%       PSNR  – Peak Signal-to-Noise Ratio (dB)
%       N     – number of samples
%
%   Formulas:
%       error = test - reference
%       MSE   = mean(error.^2)
%       RMSE  = sqrt(MSE)
%       MAE   = mean(abs(error))
%       SNR   = 10 * log10( sum(reference.^2) / sum(error.^2) )
%       peak  = max(reference) - min(reference)
%       PSNR  = 20 * log10( peak / RMSE )
%
%   Edge cases:
%       - Zero error  → MSE=0, RMSE=0, MAE=0, SNR=Inf, PSNR=Inf
%       - Inputs are automatically converted to column vectors.
%
%   Input validation:
%       - Both inputs must be numeric vectors (not matrices).
%       - Both inputs must have the same length.
%       - Inputs must not contain NaN or Inf.

    % ---------- input validation ------------------------------------
    assert(isvector(reference), 'quality_metrics:NotVector', ...
        'reference must be a vector.');
    assert(isvector(test), 'quality_metrics:NotVector', ...
        'test must be a vector.');
    assert(isnumeric(reference) && isnumeric(test), ...
        'quality_metrics:NotNumeric', ...
        'Both inputs must be numeric.');

    % flatten to column vectors
    ref = double(reference(:));
    tst = double(test(:));

    assert(length(ref) == length(tst), 'quality_metrics:LengthMismatch', ...
        'reference and test must have the same length (got %d vs %d).', ...
        length(ref), length(tst));

    assert(~any(isnan(ref)) && ~any(isinf(ref)), ...
        'quality_metrics:NonFiniteRef', ...
        'reference must not contain NaN or Inf.');
    assert(~any(isnan(tst)) && ~any(isinf(tst)), ...
        'quality_metrics:NonFiniteTest', ...
        'test must not contain NaN or Inf.');

    % ---------- compute metrics -------------------------------------
    error_vec = tst - ref;
    n = length(ref);

    mse_val  = mean(error_vec.^2);
    rmse_val = sqrt(mse_val);
    mae_val  = mean(abs(error_vec));

    sum_ref2 = sum(ref.^2);
    sum_err2 = sum(error_vec.^2);

    if sum_err2 == 0
        snr_val  = Inf;
        psnr_val = Inf;
    else
        snr_val = 10 * log10(sum_ref2 / sum_err2);

        peak_val = max(ref) - min(ref);
        if peak_val == 0
            psnr_val = -Inf;
        else
            psnr_val = 20 * log10(peak_val / rmse_val);
        end
    end

    % ---------- output struct ---------------------------------------
    result = struct( ...
        'MSE',  mse_val, ...
        'RMSE', rmse_val, ...
        'MAE',  mae_val, ...
        'SNR',  snr_val, ...
        'PSNR', psnr_val, ...
        'N',    n);
end
