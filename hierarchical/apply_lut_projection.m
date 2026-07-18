function r_out = apply_lut_projection(r_in, lut, SKm, SD_w, S)
if nargin ~= 5 || ~is_finite_real_vector(r_in) || ...
        ~is_finite_real_vector(lut) || ~is_finite_real_matrix(SD_w) || ...
        ~is_positive_integer_scalar(S) || ...
        ~(isnumeric(SKm) && isreal(SKm) && isvector(SKm) && ~isempty(SKm))
    error("hierarchical:InvalidProjectionInput", ...
        "Projection inputs must be finite real numeric vectors and matrices.");
end

r_in = double(r_in(:));
lut = double(lut(:));
SKm = SKm(:);
SD_w = double(SD_w);
md = size(SD_w, 2);

if size(SD_w, 1) ~= numel(r_in)
    error("hierarchical:ProjectionRowMismatch", ...
        "SD_w rows must equal the number of input radii.");
end
if numel(SKm) ~= md * S
    error("hierarchical:SkmLengthMismatch", ...
        "SKm length must equal md*S.");
end
if any(~isfinite(SKm)) || any(SKm ~= floor(SKm)) || ...
        any(SKm < 1) || any(SKm > numel(lut))
    error("hierarchical:InvalidSkmIndex", ...
        "SKm must contain finite integer indices into the LUT.");
end

selected = reshape(lut(SKm), S, md);
pad = sum(selected, 1)';
r_out = r_in + SD_w * pad;
if any(~isfinite(r_out))
    error("hierarchical:InvalidProjectionInput", ...
        "Projection output contains NaN or Inf.");
end
end

function valid = is_finite_real_vector(value)
valid = isnumeric(value) && isreal(value) && isvector(value) && ...
    ~isempty(value) && all(isfinite(value));
end

function valid = is_finite_real_matrix(value)
valid = isnumeric(value) && isreal(value) && ismatrix(value) && ...
    ~isempty(value) && all(isfinite(value), "all");
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end
