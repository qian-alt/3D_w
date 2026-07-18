function layers = generate_layer_luts(T, sigma, seeds)
if ~is_positive_integer_scalar(T)
    error("hierarchical:InvalidIntegerParameter", ...
        "T must be a finite positive integer.");
end

names = ["master", "trans", "suff"];
if ~has_valid_sigma_order(sigma)
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end
validate_layer_seeds(seeds);

layers = struct();
for name = names
    stream = RandStream("mt19937ar", "Seed", seeds.(name));
    layers.(name) = sigma.(name) .* randn(stream, T, 1);
end

if any(~isfinite([layers.master; layers.trans; layers.suff]))
    error("hierarchical:InvalidLayerLut", ...
        "Generated ELUT contains NaN or Inf.");
end
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end

function valid = has_valid_sigma_order(sigma)
names = ["master", "trans", "suff"];
valid = isstruct(sigma) && isscalar(sigma) && all(isfield(sigma, names));
if ~valid
    return;
end

values = zeros(1, numel(names));
for index = 1:numel(names)
    value = sigma.(names(index));
    if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
            isfinite(value))
        valid = false;
        return;
    end
    values(index) = value;
end

valid = values(1) > 0 && ...
    values(1) <= values(2) && values(2) <= values(3);
end

function validate_layer_seeds(seeds)
names = ["master", "trans", "suff"];
valid_structure = isstruct(seeds) && isscalar(seeds) && ...
    all(isfield(seeds, names));
if ~valid_structure
    error("hierarchical:InvalidIntegerParameter", ...
        "Layer seeds must be integers from 1 through 2^32-1.");
end

values = zeros(1, numel(names));
for index = 1:numel(names)
    value = seeds.(names(index));
    if ~is_positive_integer_scalar(value) || value > 2^32 - 1
        error("hierarchical:InvalidIntegerParameter", ...
            "Layer seeds must be integers from 1 through 2^32-1.");
    end
    values(index) = value;
end

if numel(unique(values)) ~= numel(values)
    error("hierarchical:DuplicateLayerSeeds", ...
        "Layer seeds must be distinct.");
end
end
