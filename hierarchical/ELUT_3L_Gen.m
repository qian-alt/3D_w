function [ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen(varargin)
%ELUT_3L_GEN Generate three validated hierarchical ELUT layers.
%   Accepts either keyed five-argument or legacy seven-argument input.

if ~(nargin == 5 || nargin == 7)
    error("hierarchical:InvalidElutInput", ...
        "ELUT_3L_Gen accepts keyed five-argument or legacy seven-argument input.");
end

sigma_master = normalize_finite_numeric_scalar(varargin{1});
sigma_trans = normalize_finite_numeric_scalar(varargin{2});
sigma_suff = normalize_finite_numeric_scalar(varargin{3});
T = normalize_finite_numeric_scalar(varargin{4});

sigma = struct("master", sigma_master, "trans", sigma_trans, ...
    "suff", sigma_suff);
if nargin == 5
    key_material = varargin{5};
else
    key_material = struct( ...
        "master", normalize_finite_numeric_scalar(varargin{5}), ...
        "trans", normalize_finite_numeric_scalar(varargin{6}), ...
        "suff", normalize_finite_numeric_scalar(varargin{7}));
end

layers = generate_layer_luts(T, sigma, key_material);
ELUT_master = layers.master;
ELUT_trans = layers.trans;
ELUT_suff = layers.suff;
end

function value = normalize_finite_numeric_scalar(value)
if isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value)
    value = double(value);
end
end
