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
    value = config.(name);
    if ~is_positive_integer_scalar(value) || ...
            (name ~= "shared_seed" && value > flintmax("double"))
        error("hierarchical:InvalidSharedConfig", ...
            "Shared counts and seeds must be supported positive integers.");
    end
end
if config.shared_seed > 2^32 - 1
    error("hierarchical:InvalidSharedConfig", ...
        "shared_seed must be an integer from 1 through 2^32-1.");
end
if ~is_positive_integer_scalar(num_vertices) || ...
        num_vertices > flintmax("double") || ...
        ~is_positive_scalar(config.Delta)
    error("hierarchical:InvalidSharedConfig", ...
        "Vertex count must be an integer and Delta must be positive.");
end

L = double(config.L);
T = double(config.T);
S = double(config.S);
md = double(config.md);
len_skm = double(config.len_skm);
num_vertex_w = double(config.num_vertex_w);
shared_seed = double(config.shared_seed);
num_vertices = double(num_vertices);
Delta = double(config.Delta);

if ~(L <= len_skm && len_skm <= md && md < num_vertex_w)
    error("hierarchical:InvalidDimensions", ...
        "Expected L <= len_skm <= md < num_vertex_w.");
end
if T < L * S
    error("hierarchical:InsufficientLutAssignments", ...
        "T must be at least L*S.");
end
if num_vertices < num_vertex_w
    error("hierarchical:MeshTooSmall", ...
        "Mesh must contain at least num_vertex_w vertices.");
end

previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
rng(shared_seed, "twister");

missing = 1;
index_G = zeros(T, 1);
while ~isempty(missing)
    G = zeros(T, L);
    for index = 1:T
        column = randi([1, L]);
        G(index, column) = 1;
        index_G(index) = column;
    end
    missing = find(sum(G, 1) < S, 1);
end

repeat_t = floor(num_vertices / num_vertex_w);
[SD_w, A, index_sd] = SD_gen(num_vertex_w, md, len_skm);
key_skm = randi([1, 1000000], repeat_t + 3, 1);
rng(key_skm(repeat_t + 3));
delta = Delta * rand(len_skm, repeat_t) - Delta / 2;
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
