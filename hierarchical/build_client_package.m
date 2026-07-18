function package = build_client_package(access_level, layers, WLUT, shared, config)
projection_fields = ["key_skm", "index_G", "SD_w", "index_th", ...
    "repeat_t", "num_vertices"];
parameter_fields = ["L", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "Delta"];

validate_required_fields(shared, projection_fields, ...
    "hierarchical:InvalidShared", "hierarchical:MissingSharedField", ...
    "shared");
validate_required_fields(config, parameter_fields, ...
    "hierarchical:InvalidConfig", "hierarchical:MissingConfigField", ...
    "config");

composite_DLUT = build_composite_dlut(layers, WLUT, access_level);
validate_client_material(shared, config, composite_DLUT);
client_key_count = shared.repeat_t + 1;

package = struct();
package.access_level = string(access_level);
package.composite_DLUT = composite_DLUT;
package.projection = struct( ...
    "key_skm", shared.key_skm(1:client_key_count), ...
    "index_G", shared.index_G, ...
    "SD_w", shared.SD_w, ...
    "index_th", shared.index_th, ...
    "repeat_t", shared.repeat_t, ...
    "num_vertices", shared.num_vertices);
package.parameters = struct( ...
    "L", config.L, ...
    "T", config.T, ...
    "S", config.S, ...
    "md", config.md, ...
    "len_skm", config.len_skm, ...
    "num_vertex_w", config.num_vertex_w, ...
    "Delta", config.Delta);
end

function validate_client_material(shared, config, composite_DLUT)
dimension_fields = ["L", "T", "S", "md", "len_skm", "num_vertex_w"];
for name = dimension_fields
    if ~is_positive_integer_scalar(config.(name))
        invalid_client_material("Config dimensions must be positive integers.");
    end
end
if ~(isnumeric(config.Delta) && isreal(config.Delta) && ...
        isscalar(config.Delta) && isfinite(config.Delta) && config.Delta > 0)
    invalid_client_material("Delta must be a finite positive scalar.");
end

if ~is_nonnegative_integer_scalar(shared.repeat_t) || ...
        ~is_positive_integer_scalar(shared.num_vertices)
    invalid_client_material("Shared counts must be finite integers.");
end
if ~is_finite_real_vector(shared.index_G) || ...
        ~is_finite_real_matrix(shared.SD_w) || ...
        ~is_finite_real_vector(shared.index_th) || ...
        ~is_positive_integer_vector(shared.key_skm)
    invalid_client_material("Shared projection material is malformed.");
end

if config.T ~= numel(composite_DLUT) || ...
        config.T ~= numel(shared.index_G)
    invalid_client_material( ...
        "T must equal the composite DLUT and index_G lengths.");
end
if config.md ~= size(shared.SD_w, 2) || ...
        config.num_vertex_w ~= size(shared.SD_w, 1)
    invalid_client_material("SD_w dimensions do not match config.");
end
if shared.repeat_t ~= floor(shared.num_vertices / config.num_vertex_w)
    invalid_client_material("repeat_t does not match the vertex grouping.");
end

expected_indices = (1:shared.num_vertices)';
if numel(shared.index_th) ~= shared.num_vertices || ...
        ~isequal(sort(double(shared.index_th(:))), expected_indices)
    invalid_client_material( ...
        "index_th must be a permutation of 1:num_vertices.");
end
if numel(shared.key_skm) < shared.repeat_t + 1
    invalid_client_material("Insufficient client group keys.");
end
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end

function valid = is_nonnegative_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value >= 0 && value == floor(value);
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

function invalid_client_material(message)
error("hierarchical:InvalidClientMaterial", message);
end

function validate_required_fields(value, required, invalid_id, missing_id, label)
if ~(isstruct(value) && isscalar(value))
    error(invalid_id, "%s must be a scalar struct.", label);
end

for name = required
    if ~isfield(value, name)
        error(missing_id, "Missing %s field: %s", label, name);
    end
end
end
