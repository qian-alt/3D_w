function validate_hierarchical_config(config)
if ~isstruct(config) || ~isscalar(config)
    error("hierarchical:InvalidConfig", ...
        "Config must be a scalar struct.");
end

required = ["mesh_path", "L", "Delta_num", "Delta", "T", "S", ...
    "md", "len_skm", "num_vertex_w", "sigma", "layer_seeds", ...
    "shared_seed", "user_seed", "output_dir"];
for name = required
    if ~isfield(config, name)
        error("hierarchical:MissingConfigField", ...
            "Missing config field: %s", name);
    end
end

if ~(ischar(config.mesh_path) || ...
        (isstring(config.mesh_path) && isscalar(config.mesh_path))) || ...
        ~isfile(config.mesh_path)
    error("hierarchical:MissingMesh", ...
        "Mesh does not exist: %s", string(config.mesh_path));
end

valid_output_dir = (isstring(config.output_dir) && ...
    isscalar(config.output_dir)) || ...
    (ischar(config.output_dir) && isrow(config.output_dir));
if ~valid_output_dir
    error("hierarchical:InvalidOutputDir", ...
        "Output directory must be a scalar string or row char vector.");
end

integer_names = ["L", "Delta_num", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "shared_seed", "user_seed"];
for name = integer_names
    if ~is_positive_integer_scalar(config.(name))
        error("hierarchical:InvalidIntegerParameter", ...
            "Counts and seeds must be finite positive integers.");
    end
end

rng_seed_names = ["shared_seed", "user_seed"];
for name = rng_seed_names
    if config.(name) > 2^32 - 1
        error("hierarchical:InvalidIntegerParameter", ...
            "RNG seeds must be integers from 1 through 2^32-1.");
    end
end

validate_layer_seeds(config.layer_seeds);

if ~(config.L <= config.len_skm && config.len_skm <= config.md && ...
        config.md < config.num_vertex_w)
    error("hierarchical:InvalidDimensions", ...
        "Expected L <= len_skm <= md < num_vertex_w.");
end

if config.T < config.L * config.S
    error("hierarchical:InsufficientLutAssignments", ...
        "T must be at least L*S.");
end

if ~has_valid_sigma_order(config.sigma)
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end

expected_delta = 10 / config.Delta_num;
if ~isnumeric(config.Delta) || ~isscalar(config.Delta) || ...
        ~isreal(config.Delta) || ~isfinite(config.Delta) || ...
        abs(config.Delta - expected_delta) > ...
        max(eps(config.Delta), eps(expected_delta))
    error("hierarchical:InvalidDelta", ...
        "Delta must equal 10/Delta_num.");
end
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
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
