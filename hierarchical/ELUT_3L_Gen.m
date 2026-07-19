function [ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
        sigma_master, sigma_trans, sigma_suff, T, ...
        seed_master, seed_trans, seed_suff)
%ELUT_3L_GEN Generate three validated hierarchical ELUT layers.
%   Independent delegated streams preserve the caller's global RNG state.

sigma_master = normalize_finite_numeric_scalar(sigma_master);
sigma_trans = normalize_finite_numeric_scalar(sigma_trans);
sigma_suff = normalize_finite_numeric_scalar(sigma_suff);
T = normalize_finite_numeric_scalar(T);
seed_master = normalize_finite_numeric_scalar(seed_master);
seed_trans = normalize_finite_numeric_scalar(seed_trans);
seed_suff = normalize_finite_numeric_scalar(seed_suff);

sigma = struct("master", sigma_master, "trans", sigma_trans, ...
    "suff", sigma_suff);
seeds = struct("master", seed_master, "trans", seed_trans, ...
    "suff", seed_suff);

layers = generate_layer_luts(T, sigma, seeds);
ELUT_master = layers.master;
ELUT_trans = layers.trans;
ELUT_suff = layers.suff;
end

function value = normalize_finite_numeric_scalar(value)
if isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value)
    value = double(value);
end
end
