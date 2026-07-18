function save_hierarchical_outputs(trial, output_dir)
if nargin ~= 2 || ~is_scalar_path(output_dir)
    error("hierarchical:InvalidOutputDirectory", ...
        "Output directory must be a nonempty scalar path.");
end
output_dir = string(output_dir);
if isfile(output_dir)
    error("hierarchical:InvalidOutputDirectory", ...
        "Output directory cannot name an existing file.");
end

validate_output_trial(trial);

if ~isfolder(output_dir)
    [created, message] = mkdir(output_dir);
    if ~created
        error("hierarchical:OutputWriteFailed", ...
            "Could not create output directory: %s", message);
    end
end

states = ["original", "encrypted", "sufficient", ...
    "transparent", "master"];
for state = states
    mesh = triangulation(trial.mesh.connectivity, ...
        trial.points.(state));
    stlwrite(mesh, fullfile(output_dir, state + ".stl"));
end
writetable(trial.results, fullfile(output_dir, "metrics.csv"));

config = trial.config;
results = trial.results;
watermark = trial.watermark;
layer_seeds = trial.config.layer_seeds;
save(fullfile(output_dir, "trial.mat"), "config", "results", ...
    "watermark", "layer_seeds");
end

function valid = is_scalar_path(path)
valid_type = (isstring(path) && isscalar(path)) || ...
    (ischar(path) && isrow(path));
valid = valid_type && ~ismissing(string(path)) && ...
    strlength(strtrim(string(path))) > 0;
end

function validate_output_trial(trial)
required = ["config", "mesh", "points", "results", "watermark"];
if ~isstruct(trial) || ~isscalar(trial) || ...
        ~all(isfield(trial, required))
    invalid_trial("Trial is missing a required output field.");
end

try
    validate_hierarchical_config(trial.config);
catch
    invalid_trial("Trial config is incomplete or invalid.");
end

if ~isstruct(trial.mesh) || ~isscalar(trial.mesh) || ...
        ~isfield(trial.mesh, "connectivity")
    invalid_trial("Trial mesh connectivity is missing.");
end
if ~isstruct(trial.points) || ~isscalar(trial.points)
    invalid_trial("Trial point states must be stored in a scalar struct.");
end

states = ["original", "encrypted", "sufficient", ...
    "transparent", "master"];
if ~all(isfield(trial.points, states))
    invalid_trial("Trial is missing a required point state.");
end
point_size = size(trial.points.original);
if numel(point_size) ~= 2 || point_size(1) == 0 || point_size(2) ~= 3
    invalid_trial("Point states must have a nonempty N-by-3 shape.");
end
for state = states
    points = trial.points.(state);
    if ~isnumeric(points) || ~isreal(points) || ...
            ~isequal(size(points), point_size) || ...
            any(~isfinite(points), "all")
        invalid_trial("Point states must share a finite N-by-3 shape.");
    end
end

connectivity = trial.mesh.connectivity;
valid_connectivity = isnumeric(connectivity) && ...
    isreal(connectivity) && ismatrix(connectivity) && ...
    ~isempty(connectivity) && size(connectivity, 2) == 3 && ...
    all(isfinite(connectivity), "all") && ...
    all(connectivity == floor(connectivity), "all") && ...
    all(connectivity >= 1, "all") && ...
    all(connectivity <= point_size(1), "all");
if ~valid_connectivity
    invalid_trial("Mesh connectivity must contain valid triangle indices.");
end

expected_variables = ["state", "mse", "mae", "snr_db", ...
    "watermark_accuracy", "runtime_seconds", "lut_bytes"];
valid_results = istable(trial.results) && height(trial.results) == 5 && ...
    isequal(string(trial.results.Properties.VariableNames), ...
    expected_variables);
if ~valid_results || ~isstring(trial.results.state) || ...
        ~isequal(trial.results.state, states')
    invalid_trial("Trial results do not use the required metrics schema.");
end
for variable = expected_variables(2:end)
    values = trial.results.(variable);
    if ~isnumeric(values) || ~isreal(values) || ...
            ~isequal(size(values), [5, 1])
        invalid_trial("Trial metric columns must be numeric five-row vectors.");
    end
end

watermark = trial.watermark;
if ~isnumeric(watermark) || ~isreal(watermark) || ...
        ~isvector(watermark) || numel(watermark) ~= trial.config.L || ...
        any(~isfinite(watermark))
    invalid_trial("Trial watermark is incomplete or invalid.");
end
end

function invalid_trial(message)
error("hierarchical:InvalidOutputTrial", "%s", message);
end
