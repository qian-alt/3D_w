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

parent_dir = string(fileparts(output_dir));
if strlength(parent_dir) == 0
    parent_dir = string(pwd);
end
ensure_directory(parent_dir);

stage_dir = string(tempname(parent_dir));
ensure_directory(stage_dir);
stage_cleanup = onCleanup(@() remove_directory(stage_dir));
try
    write_staged_outputs(trial, stage_dir);
    commit_staged_outputs(stage_dir, output_dir);
catch exception
    if exception.identifier == "hierarchical:OutputTransactionFailed"
        rethrow(exception);
    end
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Could not replace the complete managed output set.");
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end
clear stage_cleanup
end

function write_staged_outputs(trial, stage_dir)
states = ["original", "encrypted", "sufficient", ...
    "transparent", "master"];
for state = states
    mesh = triangulation(trial.mesh.connectivity, ...
        trial.points.(state));
    stlwrite(mesh, fullfile(stage_dir, state + ".stl"));
end
writetable(trial.results, fullfile(stage_dir, "metrics.csv"));

public_config = build_public_config(trial);
results = trial.results;
save(fullfile(stage_dir, "trial.mat"), "public_config", "results");

for name = managed_names()
    if ~isfile(fullfile(stage_dir, name))
        error("hierarchical:IncompleteStaging", ...
            "Staging did not produce %s.", name);
    end
end
end

function public_config = build_public_config(trial)
[~, mesh_stem, mesh_extension] = fileparts(trial.config.mesh_path);
public_config = struct( ...
    "mesh_name", string(mesh_stem) + string(mesh_extension), ...
    "vertex_count", size(trial.points.original, 1), ...
    "face_count", size(trial.mesh.connectivity, 1), ...
    "L", trial.config.L, ...
    "Delta_num", trial.config.Delta_num, ...
    "Delta", trial.config.Delta, ...
    "T", trial.config.T, ...
    "S", trial.config.S, ...
    "md", trial.config.md, ...
    "len_skm", trial.config.len_skm, ...
    "num_vertex_w", trial.config.num_vertex_w, ...
    "sigma", trial.config.sigma);
end

function commit_staged_outputs(stage_dir, output_dir)
names = managed_names();
if isfolder(output_dir)
    for name = names
        target = fullfile(output_dir, name);
        if isfolder(target)
            transaction_error("Managed output path is a directory: %s", ...
                target);
        end
    end
end

parent_dir = string(fileparts(output_dir));
if strlength(parent_dir) == 0
    parent_dir = string(pwd);
end
backup_dir = string(tempname(parent_dir));
ensure_directory(backup_dir);
backup_cleanup = onCleanup(@() remove_directory(backup_dir));

created_output_dir = false;
if ~isfolder(output_dir)
    ensure_directory(output_dir);
    created_output_dir = true;
end
moved_old = false(size(names));
moved_new = false(size(names));
try
    for index = 1:numel(names)
        target = fullfile(output_dir, names(index));
        if isfile(target)
            move_checked(target, fullfile(backup_dir, names(index)));
            moved_old(index) = true;
        end
    end
    for index = 1:numel(names)
        move_checked(fullfile(stage_dir, names(index)), ...
            fullfile(output_dir, names(index)));
        moved_new(index) = true;
    end
catch exception
    rollback_message = rollback_outputs(output_dir, backup_dir, names, ...
        moved_old, moved_new, created_output_dir);
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Managed output replacement failed.%s", rollback_message);
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end
clear backup_cleanup
end

function rollback_message = rollback_outputs(output_dir, backup_dir, ...
        names, moved_old, moved_new, created_output_dir)
rollback_errors = strings(2 * numel(names) + 1, 1);
rollback_error_count = 0;
for index = find(moved_new)
    target = fullfile(output_dir, names(index));
    try
        if isfile(target)
            delete(target);
        end
    catch exception
        rollback_error_count = rollback_error_count + 1;
        rollback_errors(rollback_error_count) = string(exception.message);
    end
end
for index = find(moved_old)
    source = fullfile(backup_dir, names(index));
    target = fullfile(output_dir, names(index));
    try
        if isfile(source)
            move_checked(source, target);
        end
    catch exception
        rollback_error_count = rollback_error_count + 1;
        rollback_errors(rollback_error_count) = string(exception.message);
    end
end
if created_output_dir
    try
        listing = dir(output_dir);
        if isempty(listing(~ismember({listing.name}, {'.', '..'})))
            rmdir(output_dir);
        end
    catch exception
        rollback_error_count = rollback_error_count + 1;
        rollback_errors(rollback_error_count) = string(exception.message);
    end
end
if rollback_error_count == 0
    rollback_message = " Previous managed outputs were restored.";
else
    rollback_message = " Rollback also reported: " + ...
        strjoin(rollback_errors(1:rollback_error_count), " | ");
end
end

function move_checked(source, destination)
[success, message] = movefile(source, destination, "f");
if ~success
    error("hierarchical:OutputMoveFailed", "%s", message);
end
end

function names = managed_names()
names = ["original.stl", "encrypted.stl", "sufficient.stl", ...
    "transparent.stl", "master.stl", "metrics.csv", "trial.mat"];
end

function ensure_directory(directory)
if isfolder(directory)
    return
end
[created, message] = mkdir(directory);
if ~created
    error("hierarchical:OutputWriteFailed", ...
        "Could not create output directory: %s", message);
end
end

function remove_directory(directory)
if isfolder(directory)
    rmdir(directory, "s");
end
end

function valid = is_scalar_path(path_value)
valid_type = (isstring(path_value) && isscalar(path_value)) || ...
    (ischar(path_value) && isrow(path_value));
valid = valid_type && ~ismissing(string(path_value)) && ...
    strlength(strtrim(string(path_value))) > 0;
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

validate_results(trial.results, states);

watermark = trial.watermark;
if ~isnumeric(watermark) || ~isreal(watermark) || ...
        ~isvector(watermark) || numel(watermark) ~= trial.config.L || ...
        any(~isfinite(watermark)) || ...
        ~all(ismember(double(watermark(:)), [-1, 1]))
    invalid_trial("Trial watermark must be an L-element -1/+1 vector.");
end
end

function validate_results(results, states)
expected_variables = ["state", "mse", "mae", "snr_db", ...
    "watermark_accuracy", "runtime_seconds", "lut_bytes"];
valid_results = istable(results) && height(results) == 5 && ...
    isequal(string(results.Properties.VariableNames), expected_variables);
if ~valid_results || ~isstring(results.state) || ...
        ~isequal(results.state, states')
    invalid_trial("Trial results do not use the required metrics schema.");
end
for variable = expected_variables(2:end)
    values = results.(variable);
    if ~isnumeric(values) || ~isreal(values) || ...
            ~isequal(size(values), [5, 1])
        invalid_trial("Trial metric columns must be numeric five-row vectors.");
    end
end

if any(~isfinite(results.mse)) || any(results.mse < 0) || ...
        results.mse(1) ~= 0 || any(~isfinite(results.mae)) || ...
        any(results.mae < 0) || results.mae(1) ~= 0
    invalid_trial("MSE and MAE must be finite and nonnegative with a zero original row.");
end
if ~isinf(results.snr_db(1)) || results.snr_db(1) < 0 || ...
        any(isnan(results.snr_db(2:end))) || ...
        any(isinf(results.snr_db(2:end)) ~= (results.mse(2:end) == 0)) || ...
        any(results.snr_db(2:end) == -Inf)
    invalid_trial("SNR values are inconsistent with the reported MSE values.");
end
accuracy = results.watermark_accuracy;
if any(~isnan(accuracy(1:2))) || any(~isfinite(accuracy(3:5))) || ...
        any(accuracy(3:5) < 0 | accuracy(3:5) > 1)
    invalid_trial("Watermark accuracy must be NaN before decryption and in [0,1] afterwards.");
end
if any(~isfinite(results.runtime_seconds)) || ...
        any(results.runtime_seconds < 0) || results.runtime_seconds(1) ~= 0
    invalid_trial("Runtime values must be finite and nonnegative with a zero original row.");
end
if any(~isfinite(results.lut_bytes)) || any(results.lut_bytes < 0) || ...
        any(results.lut_bytes ~= floor(results.lut_bytes))
    invalid_trial("LUT storage values must be finite nonnegative integers.");
end
end

function transaction_error(message, varargin)
error("hierarchical:OutputTransactionFailed", message, varargin{:});
end

function invalid_trial(message)
error("hierarchical:InvalidOutputTrial", "%s", message);
end
