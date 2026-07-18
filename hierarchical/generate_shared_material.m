function shared = generate_shared_material(num_vertices, config)
required = ["L", "Delta", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "shared_seed"];
if ~(isstruct(config) && isscalar(config))
    error("hierarchical:InvalidSharedConfig", ...
        "Config must be a scalar struct.");
end
for name = required
    if ~isfield(config, name)
        error("hierarchical:MissingConfigField", ...
            "Missing config field: %s", name);
    end
end

integer_fields = ["L", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "shared_seed"];
for name = integer_fields
    if ~is_positive_integer_scalar(config.(name))
        error("hierarchical:InvalidSharedConfig", ...
            "Shared counts and seeds must be finite positive integers.");
    end
end
if config.shared_seed > 2^32 - 1
    error("hierarchical:InvalidSharedConfig", ...
        "shared_seed must be an integer from 1 through 2^32-1.");
end
if ~is_positive_integer_scalar(num_vertices) || ...
        ~is_positive_scalar(config.Delta)
    error("hierarchical:InvalidSharedConfig", ...
        "Vertex count must be an integer and Delta must be positive.");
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
if num_vertices < config.num_vertex_w
    error("hierarchical:MeshTooSmall", ...
        "Mesh must contain at least num_vertex_w vertices.");
end

previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
rng(config.shared_seed, "twister");

missing = 1;
index_G = zeros(config.T, 1);
while ~isempty(missing)
    G = zeros(config.T, config.L);
    for index = 1:config.T
        column = randi([1, config.L]);
        G(index, column) = 1;
        index_G(index) = column;
    end
    missing = find(sum(G, 1) < config.S, 1);
end

repeat_t = floor(num_vertices / config.num_vertex_w);
[SD_w, A, index_sd] = SD_gen( ...
    config.num_vertex_w, config.md, config.len_skm);
key_skm = randi([1, 1000000], repeat_t + 3, 1);
rng(key_skm(repeat_t + 3));
delta = config.Delta * rand(config.len_skm, repeat_t) ...
    - config.Delta / 2;
rng(key_skm(repeat_t + 2));
index_th = randperm(num_vertices);

shared = struct("G", G, "index_G", index_G, "SD_w", SD_w, ...
    "A", A, "index_sd", index_sd, "key_skm", key_skm, ...
    "delta", delta, "index_th", index_th, "repeat_t", repeat_t, ...
    "num_vertices", num_vertices);
clear cleanup
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end

function valid = is_positive_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0;
end
