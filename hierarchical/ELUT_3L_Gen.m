function [ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
        sigma_master, sigma_trans, sigma_suff, T, key_ring)
%ELUT_3L_GEN Generate three key-derived hierarchical ELUT layers.

if nargin ~= 5
    error("hierarchical:InvalidElutInput", ...
        "ELUT_3L_Gen requires three sigma values, T, and a key ring.");
end

sigma_master = normalize_finite_numeric_scalar(sigma_master);
sigma_trans = normalize_finite_numeric_scalar(sigma_trans);
sigma_suff = normalize_finite_numeric_scalar(sigma_suff);
T = normalize_finite_numeric_scalar(T);

sigma = struct("master", sigma_master, "trans", sigma_trans, ...
    "suff", sigma_suff);
layers = generate_layer_luts(T, sigma, key_ring);
ELUT_master = layers.master;
ELUT_trans = layers.trans;
ELUT_suff = layers.suff;
end

function value = normalize_finite_numeric_scalar(value)
if isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value)
    value = double(value);
end
end
