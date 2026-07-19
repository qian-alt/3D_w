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
        move_action = @move_without_force;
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
    claim_and_promote_outputs(stage_dir, output_dir, names, move_action);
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

function claim_and_promote_outputs(stage_dir, output_dir, names, ...
        move_action)
if ~isscalar(stage_dir) || ~isscalar(output_dir)
    error("hierarchical:InvalidOutputTransaction", ...
        "Staging and output directories must be scalar paths.");
end

parent_dir = string(fileparts(output_dir));
if strlength(parent_dir) == 0
    parent_dir = string(pwd);
end
ensure_directory(parent_dir);
if ~isfolder(parent_dir)
    error("hierarchical:InvalidOutputTransaction", ...
        "Output parent must be an existing directory.");
end

created_output_dir = false;
claimed_new = false(size(names));
try
    if isfile(output_dir) || isfolder(output_dir)
        error("hierarchical:OutputDestinationExists", ...
            "Output destination already exists: %s", output_dir);
    end
    [created, message, message_id] = mkdir(output_dir);
    if ~created || strlength(string(message)) > 0 || ...
            strlength(string(message_id)) > 0
        error("hierarchical:OutputDestinationClaimFailed", ...
            "Could not exclusively claim output directory: %s", ...
            message);
    end
    created_output_dir = true;

    for index = 1:numel(names)
        source = fullfile(stage_dir, names(index));
        target = fullfile(output_dir, names(index));
        if isfile(target) || isfolder(target)
            error("hierarchical:OutputDestinationExists", ...
                "Output entry appeared during promotion: %s", target);
        end
        claim_output_entry(target);
        claimed_new(index) = true;
        move_action(source, target);
    end
catch exception
    rollback_errors = rollback_claimed_outputs(output_dir, names, ...
        claimed_new, created_output_dir);
    if isempty(rollback_errors)
        detail = " Claimed outputs were rolled back.";
    else
        detail = " Rollback errors: " + ...
            strjoin(rollback_errors, " | ");
    end
    wrapped = MException("hierarchical:OutputTransactionFailed", ...
        "Managed output claim failed.%s", detail);
    wrapped = addCause(wrapped, exception);
    throw(wrapped);
end
end

function claim_output_entry(target)
target_file = javaObject("java.io.File", char(target));
if ~target_file.createNewFile()
    error("hierarchical:OutputDestinationExists", ...
        "Output entry appeared during promotion: %s", target);
end
end

function errors = rollback_claimed_outputs(output_dir, names, ...
        claimed_new, created_output_dir)
errors = strings(numel(names) + 1, 1);
error_count = 0;
for index = find(claimed_new)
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

function move_without_force(source, destination)
[success, message] = movefile(source, destination);
if ~success
    error("hierarchical:OutputMoveFailed", "%s", message);
end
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
