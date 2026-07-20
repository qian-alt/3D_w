function layers = generate_layer_luts(T, sigma, key_material)
if ~is_positive_integer_scalar(T)
    error("hierarchical:InvalidIntegerParameter", ...
        "T must be a finite positive integer.");
end

names = ["master", "trans", "suff"];
if ~has_valid_sigma_order(sigma)
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end
layers = struct();
if is_key_ring_candidate(key_material)
    validate_key_ring(key_material);
    for name = names
        key_name = "K_" + name;
        layers.(name) = sigma.(name) .* ...
            Key_Stream_Gen(key_material.(key_name), name, T);
    end
else
    validate_layer_seeds(key_material);
    for name = names
        % Legacy seeds are non-cryptographic and retained temporarily for
        % baseline compatibility until the workflow moves to key rings.
        stream = RandStream("mt19937ar", "Seed", key_material.(name));
        layers.(name) = sigma.(name) .* randn(stream, T, 1);
    end
end

if any(~isfinite([layers.master; layers.trans; layers.suff]))
    error("hierarchical:InvalidLayerLut", ...
        "Generated ELUT contains NaN or Inf.");
end

function valid = is_key_ring_candidate(value)
key_names = ["K_master", "K_trans", "K_suff"];
seed_names = ["master", "trans", "suff"];
valid = isstruct(value) && isscalar(value) && ...
    (any(isfield(value, key_names)) || ~any(isfield(value, seed_names)));
end

function validate_key_ring(key_ring)
names = ["master", "trans", "suff"];
key_names = "K_" + names;
if ~(isstruct(key_ring) && isscalar(key_ring) && all(isfield(key_ring, key_names)))
    invalid_key_ring();
end

for index = 1:numel(key_names)
    key = key_ring.(key_names(index));
    valid = isa(key, "uint8") && isreal(key) && isvector(key) && ...
        numel(key) == 32 && (isequal(size(key), [32, 1]) || ...
        isequal(size(key), [1, 32]));
    if ~valid
        invalid_key_ring();
    end
end
end

function invalid_key_ring()
error("hierarchical:InvalidKeyRing", ...
    "Key ring must contain 32-byte uint8 K_master, K_trans, and K_suff fields.");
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
