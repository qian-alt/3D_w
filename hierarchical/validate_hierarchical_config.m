function validate_hierarchical_config(config)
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

integer_names = ["L", "Delta_num", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "shared_seed", "user_seed"];
for name = integer_names
    if ~is_positive_integer_scalar(config.(name))
        error("hierarchical:InvalidIntegerParameter", ...
            "Counts and seeds must be finite positive integers.");
    end
end

seed_names = ["master", "trans", "suff"];
has_layer_seeds = isstruct(config.layer_seeds) && isscalar(config.layer_seeds) && ...
    all(isfield(config.layer_seeds, seed_names));
if ~has_layer_seeds
    error("hierarchical:InvalidIntegerParameter", ...
        "Counts and seeds must be finite positive integers.");
end
for name = seed_names
    if ~is_positive_integer_scalar(config.layer_seeds.(name))
        error("hierarchical:InvalidIntegerParameter", ...
            "Counts and seeds must be finite positive integers.");
    end
end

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

function valid = has_valid_sigma_order(sigma)
names = ["master", "trans", "suff"];
valid = isstruct(sigma) && isscalar(sigma) && all(isfield(sigma, names));
if ~valid
    return;
end

values = [sigma.master, sigma.trans, sigma.suff];
valid = isnumeric(values) && isreal(values) && numel(values) == 3 && ...
    all(isfinite(values)) && values(1) > 0 && ...
    values(1) <= values(2) && values(2) <= values(3);
end
