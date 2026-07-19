function replace_managed_outputs(stage_dir, output_dir, names, varargin)
replace_existing = true;
if nargin == 3
    move_action = @move_checked;
elseif nargin == 4 && isa(varargin{1}, "function_handle")
    move_action = varargin{1};
elseif nargin == 4 && islogical(varargin{1}) && isscalar(varargin{1})
    replace_existing = varargin{1};
    if replace_existing
        move_action = @move_checked;
    else
        move_action = @move_directory_without_replace;
    end
elseif nargin == 4 && islogical(varargin{1})
    error("hierarchical:InvalidReplacePolicy", ...
        "Replace policy must be a scalar logical value.");
elseif nargin == 5 && isa(varargin{1}, "function_handle") && ...
        islogical(varargin{2}) && isscalar(varargin{2})
    move_action = varargin{1};
    replace_existing = varargin{2};
elseif nargin == 5 && isa(varargin{1}, "function_handle")
    error("hierarchical:InvalidReplacePolicy", ...
        "Replace policy must be a scalar logical value.");
else
    error("hierarchical:InvalidMoveAction", ...
        "Move action must be a function handle.");
end
stage_dir = string(stage_dir);
output_dir = string(output_dir);
names = string(names);

if ~isfolder(stage_dir) || isempty(names) || ...
        any(strlength(names) == 0) || numel(unique(names)) ~= numel(names)
    error("hierarchical:InvalidOutputTransaction", ...
        "Staging directory and managed names must be valid.");
end
for name = names
    if ~isfile(fullfile(stage_dir, name))
        error("hierarchical:InvalidOutputTransaction", ...
            "Staged managed file is missing: %s", name);
    end
end
if ~replace_existing
    publish_strict_outputs(stage_dir, output_dir, names, move_action);
    return
end
if isfile(output_dir)
    error("hierarchical:InvalidOutputDirectory", ...
        "Output directory cannot name an existing file.");
end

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
ensure_directory(parent_dir);
backup_dir = string(tempname(parent_dir));
ensure_directory(backup_dir);

created_output_dir = false;
moved_old = false(size(names));
moved_new = false(size(names));
try
    if ~isfolder(output_dir)
        ensure_directory(output_dir);
        created_output_dir = true;
    end
    for index = 1:numel(names)
        target = fullfile(output_dir, names(index));
        if isfile(target)
            move_action(target, fullfile(backup_dir, names(index)));
            moved_old(index) = true;
        end
    end
    for index = 1:numel(names)
        move_action(fullfile(stage_dir, names(index)), ...
            fullfile(output_dir, names(index)));
        moved_new(index) = true;
    end
catch exception
    rollback_errors = rollback_outputs(output_dir, backup_dir, names, ...
        moved_old, moved_new, created_output_dir, move_action);
    if isempty(rollback_errors)
        try
            remove_directory(backup_dir);
        catch cleanup_exception
            rollback_errors = string(cleanup_exception.message);
        end
    end
    if isempty(rollback_errors)
        detail = " Previous managed outputs were restored.";
    else
        detail = " Rollback was incomplete. Backup retained at """ + ...
            backup_dir + """. Rollback errors: " + ...
            strjoin(rollback_errors, " | ");
    end
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Managed output replacement failed.%s", detail);
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end

try
    remove_directory(backup_dir);
catch exception
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Outputs were replaced, but old-output backup was retained at ""%s"".", ...
        backup_dir);
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end
end

function publish_strict_outputs(stage_dir, output_dir, names, ...
        move_action)
if ~isscalar(stage_dir) || ~isscalar(output_dir)
    error("hierarchical:InvalidOutputTransaction", ...
        "Staging and output directories must be scalar paths.");
end

stage_parent = parent_directory(stage_dir);
output_parent = parent_directory(output_dir);
if ~isfolder(output_parent) || ...
        ~strcmpi(canonical_path(stage_parent), ...
        canonical_path(output_parent))
    error("hierarchical:InvalidOutputTransaction", ...
        "Strict staging and output directories must share a parent.");
end
if ~has_exact_managed_entries(stage_dir, names)
    error("hierarchical:InvalidOutputTransaction", ...
        "Strict staging must contain exactly the managed files.");
end

try
    if isfile(output_dir) || isfolder(output_dir)
        error("hierarchical:OutputDestinationExists", ...
            "Output destination already exists: %s", output_dir);
    end
    move_action(stage_dir, output_dir);
    if isfile(stage_dir) || isfolder(stage_dir) || ...
            ~isfolder(output_dir) || ...
            ~has_exact_managed_entries(output_dir, names)
        error("hierarchical:OutputPublicationVerificationFailed", ...
            "Strict output directory publication could not be verified.");
    end
catch exception
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Strict managed output directory publication failed.");
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end
end

function parent = parent_directory(path_value)
parent = string(fileparts(path_value));
if strlength(parent) == 0
    parent = string(pwd);
end
end

function path_value = canonical_path(path_value)
path_file = javaObject("java.io.File", char(path_value));
path_value = string(path_file.getCanonicalPath());
end

function exact = has_exact_managed_entries(directory, names)
listing = dir(directory);
listing = listing(~ismember(string({listing.name}), [".", ".."]));
if any([listing.isdir])
    exact = false;
    return
end
actual_names = sort(string({listing.name}));
expected_names = sort(reshape(names, 1, []));
exact = isequal(actual_names, expected_names);
end

function errors = rollback_outputs(output_dir, backup_dir, names, ...
        moved_old, moved_new, created_output_dir, move_action)
errors = strings(2 * numel(names) + 1, 1);
error_count = 0;
for index = find(moved_new)
    target = fullfile(output_dir, names(index));
    try
        if isfile(target)
            delete(target);
        end
    catch exception
        error_count = error_count + 1;
        errors(error_count) = string(exception.message);
    end
end
for index = find(moved_old)
    source = fullfile(backup_dir, names(index));
    target = fullfile(output_dir, names(index));
    try
        if isfile(source)
            move_action(source, target);
        end
    catch exception
        error_count = error_count + 1;
        errors(error_count) = string(exception.message);
    end
end
if created_output_dir
    try
        listing = dir(output_dir);
        if isempty(listing(~ismember({listing.name}, {'.', '..'})))
            rmdir(output_dir);
        end
    catch exception
        error_count = error_count + 1;
        errors(error_count) = string(exception.message);
    end
end
errors = errors(1:error_count);
end

function move_checked(source, destination)
[success, message] = movefile(source, destination, "f");
if ~success
    error("hierarchical:OutputMoveFailed", "%s", message);
end
end

function move_directory_without_replace(source, destination)
copy_options = javaArray("java.nio.file.CopyOption", 0);
source_path = javaObject("java.io.File", char(source)).toPath();
destination_path = javaObject( ...
    "java.io.File", char(destination)).toPath();
javaMethod("move", "java.nio.file.Files", source_path, ...
    destination_path, copy_options);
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

function transaction_error(message, varargin)
error("hierarchical:OutputTransactionFailed", message, varargin{:});
end
