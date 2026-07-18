function r_out = apply_grouped_lut( ...
        r_in, lut, shared, config, add_zero_quantization)
if nargin ~= 5 || ...
        ~(islogical(add_zero_quantization) && ...
        isscalar(add_zero_quantization))
    invalid_grouped_material( ...
        "add_zero_quantization must be a scalar logical.");
end

validate_config(config);
validate_projection_material(shared, config);
if ~is_finite_real_vector(r_in)
    invalid_grouped_material( ...
        "Input radii must be a finite real numeric vector.");
end
if numel(r_in) ~= shared.num_vertices
    error("hierarchical:RadiusLengthMismatch", ...
        "Radius length must match shared.num_vertices.");
end
if ~is_finite_real_vector(lut) || numel(lut) ~= config.T
    invalid_grouped_material( ...
        "LUT must be a finite real vector with T entries.");
end
if add_zero_quantization
    validate_owner_material(shared, config);
end

r_in = double(r_in(:));
lut = double(lut(:));
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
r_out = r_in;

for group = 1:shared.repeat_t
    first = (group - 1) * config.num_vertex_w + 1;
    last = group * config.num_vertex_w;
    vertex_index = shared.index_th(first:last);
    r_group = r_in(vertex_index);
    SKm = SKm_Gen(shared.index_G, config.md, config.len_skm, ...
        config.S, config.T, config.L, shared.key_skm(group));
    projected = apply_lut_projection( ...
        r_group, lut, SKm, shared.SD_w, config.S);
    if add_zero_quantization
        correction = water_embed_c(r_group, shared.A, ...
            config.Delta, shared.delta(:, group));
        projected = projected + correction;
    end
    r_out(vertex_index) = projected;
end

remainder_first = shared.repeat_t * config.num_vertex_w + 1;
if remainder_first <= shared.num_vertices
    vertex_index = shared.index_th(remainder_first:end);
    r_group = r_in(vertex_index);
    SKm = SKm_Gen(shared.index_G, config.md, config.len_skm, ...
        config.S, config.T, config.L, ...
        shared.key_skm(shared.repeat_t + 1));
    r_out(vertex_index) = apply_lut_projection( ...
        r_group, lut, SKm, ...
        shared.SD_w(1:numel(r_group), :), config.S);
end

if any(~isfinite(r_out))
    invalid_grouped_material( ...
        "Grouped projection produced NaN or Inf.");
end
clear cleanup
end

function validate_config(config)
required = ["L", "Delta", "T", "S", "md", "len_skm", ...
    "num_vertex_w"];
if ~(isstruct(config) && isscalar(config))
    invalid_grouped_material("Config must be a scalar struct.");
end
for name = required
    if ~isfield(config, name)
        invalid_grouped_material("Config is missing a required field.");
    end
end

integer_fields = ["L", "T", "S", "md", "len_skm", "num_vertex_w"];
for name = integer_fields
    if ~is_positive_integer_scalar(config.(name))
        invalid_grouped_material( ...
            "Config dimensions must be finite positive integers.");
    end
end
if ~is_positive_scalar(config.Delta) || ...
        ~(config.L <= config.len_skm && ...
        config.len_skm <= config.md && ...
        config.md < config.num_vertex_w) || ...
        config.T < config.L * config.S
    invalid_grouped_material("Config dimensions are inconsistent.");
end
end

function validate_projection_material(shared, config)
required = ["key_skm", "index_G", "SD_w", "index_th", ...
    "repeat_t", "num_vertices"];
if ~(isstruct(shared) && isscalar(shared))
    invalid_grouped_material("Shared material must be a scalar struct.");
end
for name = required
    if ~isfield(shared, name)
        invalid_grouped_material( ...
            "Shared material is missing a required field.");
    end
end

if ~is_nonnegative_integer_scalar(shared.repeat_t) || ...
        ~is_positive_integer_scalar(shared.num_vertices) || ...
        shared.num_vertices < config.num_vertex_w || ...
        shared.repeat_t ~= floor( ...
        shared.num_vertices / config.num_vertex_w)
    invalid_grouped_material("Shared grouping counts are inconsistent.");
end
if ~is_finite_real_vector(shared.index_G) || ...
        numel(shared.index_G) ~= config.T || ...
        any(shared.index_G ~= floor(shared.index_G)) || ...
        any(shared.index_G < 1) || any(shared.index_G > config.L)
    invalid_grouped_material("index_G is malformed.");
end
assignment_counts = accumarray( ...
    double(shared.index_G(:)), 1, [config.L, 1]);
if any(assignment_counts < config.S)
    invalid_grouped_material( ...
        "index_G has insufficient assignments for SKm generation.");
end
if ~is_finite_real_matrix(shared.SD_w) || ...
        ~isequal(size(shared.SD_w), ...
        [config.num_vertex_w, config.md])
    invalid_grouped_material("SD_w dimensions do not match config.");
end
if ~is_positive_integer_vector(shared.index_th) || ...
        numel(shared.index_th) ~= shared.num_vertices || ...
        ~isequal(sort(double(shared.index_th(:))), ...
        (1:shared.num_vertices)')
    invalid_grouped_material( ...
        "index_th must be a permutation of all vertex indices.");
end
if ~is_positive_integer_vector(shared.key_skm) || ...
        any(shared.key_skm > 2^32 - 1) || ...
        numel(shared.key_skm) < shared.repeat_t + 1
    invalid_grouped_material("Insufficient valid group keys.");
end
end

function validate_owner_material(shared, config)
if ~isfield(shared, "A") || ~isfield(shared, "delta")
    invalid_grouped_material( ...
        "Owner material requires A and delta.");
end
if ~is_finite_real_matrix(shared.A) || ...
        ~isequal(size(shared.A), ...
        [config.num_vertex_w, config.len_skm])
    invalid_grouped_material("A dimensions do not match config.");
end
if ~is_finite_real_matrix(shared.delta) || ...
        ~isequal(size(shared.delta), ...
        [config.len_skm, shared.repeat_t])
    invalid_grouped_material("delta dimensions do not match groups.");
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

function valid = is_positive_integer_vector(value)
valid = is_finite_real_vector(value) && all(value > 0) && ...
    all(value == floor(value));
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end

function valid = is_nonnegative_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value >= 0 && value == floor(value);
end

function valid = is_positive_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0;
end

function invalid_grouped_material(message)
error("hierarchical:InvalidGroupedMaterial", message);
end
