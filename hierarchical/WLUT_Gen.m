function [w, WLUT] = WLUT_Gen(L, Delta, S, G, user_seed)
%WLUT_GEN Generate a deterministic user watermark and its LUT contribution.
%   Uses an independent user-seeded stream and WLUT = Delta/(4*S)*G*w.

if ~is_valid_positive_integer(L, flintmax("double")) || ...
        ~is_valid_positive_integer(S, flintmax("double")) || ...
        ~is_valid_positive_integer(user_seed, 2^32 - 1) || ...
        ~(isnumeric(Delta) && isreal(Delta) && isscalar(Delta) && ...
        isfinite(Delta) && Delta > 0)
    error("hierarchical:InvalidWatermarkInput", ...
        "L, Delta, S, and user_seed must be valid positive scalars.");
end

L = double(L);
Delta = double(Delta);
S = double(S);
user_seed = double(user_seed);
if ~(isnumeric(G) && isreal(G) && ismatrix(G) && ~isempty(G) && ...
        all(isfinite(G(:))) && size(G, 2) == L)
    error("hierarchical:InvalidWatermarkInput", ...
        "G must be a finite real numeric matrix with L columns.");
end
G = double(G);

stream = RandStream("mt19937ar", "Seed", user_seed);
w = 2 * randi(stream, [0, 1], L, 1) - 1;
WLUT = Delta / (4 * S) * G * w;
if any(~isfinite(WLUT))
    error("hierarchical:InvalidWatermarkInput", ...
        "Generated WLUT must contain only finite values.");
end
end

function valid = is_valid_positive_integer(value, maximum)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value);
if valid
    normalized = double(value);
    valid = normalized > 0 && normalized <= maximum && ...
        normalized == floor(normalized);
end
end
