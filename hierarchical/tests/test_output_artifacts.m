function tests = test_output_artifacts
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));

output_dir = tempname;
testCase.TestData.output_cleanup = onCleanup( ...
    @() remove_directory(output_dir));
testCase.TestData.trial = run_hierarchical_trial( ...
    demo_hierarchical_config());
testCase.TestData.output_dir = output_dir;
save_hierarchical_outputs(testCase.TestData.trial, output_dir);
end

function testWritesExactlyTheRequiredFiles(testCase)
verifyEqual(testCase, output_names(testCase.TestData.output_dir), ...
    managed_names());
end

function testStlFilesMatchCanonicalTrialFaces(testCase)
trial = testCase.TestData.trial;
states = ["original", "encrypted", "sufficient", ...
    "transparent", "master"];

for state = states
    mesh = stlread(fullfile(testCase.TestData.output_dir, ...
        state + ".stl"));
    actual = canonical_faces(mesh.Points, mesh.ConnectivityList);
    expected_points = double(single(trial.points.(state)));
    expected = canonical_faces(expected_points, ...
        trial.mesh.connectivity);
    verifyEqual(testCase, actual, expected, "AbsTol", 1e-4);
end
end

function testMetricsCsvMatchesTrialResults(testCase)
expected = testCase.TestData.trial.results;
actual = readtable(fullfile(testCase.TestData.output_dir, ...
    "metrics.csv"), "TextType", "string");

verifyEqual(testCase, string(actual.Properties.VariableNames), ...
    string(expected.Properties.VariableNames));
verifyClass(testCase, actual.state, "string");
verifyEqual(testCase, actual.state, expected.state);
for variable = string(expected.Properties.VariableNames(2:end))
    verifyClass(testCase, actual.(variable), "double");
    verifyEqual(testCase, actual.(variable), expected.(variable), ...
        "AbsTol", 1e-10);
end
end

function testTrialMatContainsOnlyRedactedPublicData(testCase)
trial = testCase.TestData.trial;
mat_path = fullfile(testCase.TestData.output_dir, "trial.mat");
details = whos("-file", mat_path);
expected_names = sort(["public_config", "results"]);

verifyEqual(testCase, sort(string({details.name})), expected_names);
saved = load(mat_path, "public_config", "results");
verifyEqual(testCase, sort(string(fieldnames(saved))), ...
    sort(expected_names(:)));
verifyEqual(testCase, saved.results, trial.results);

expected_fields = sort(["mesh_name"; "vertex_count"; "face_count"; ...
    "L"; "Delta_num"; "Delta"; "T"; "S"; "md"; "len_skm"; ...
    "num_vertex_w"; "sigma"]);
verifyEqual(testCase, sort(string(fieldnames(saved.public_config))), ...
    expected_fields);
verifyEqual(testCase, saved.public_config.mesh_name, "jixie.stl");
[mesh_folder, mesh_stem, mesh_extension] = fileparts( ...
    saved.public_config.mesh_name);
verifyEqual(testCase, string(mesh_folder), "");
verifyEqual(testCase, string(mesh_stem) + string(mesh_extension), ...
    saved.public_config.mesh_name);

forbidden = ["watermark", "key", "iv", "anchor", "b0", "cipher", ...
    "elut", "lut", "seed", "path", "output_dir", "layers", ...
    "shared", "client_packages", "points", "radii"];
all_names = lower(recursive_field_names(saved.public_config));
for name = lower(forbidden)
    verifyFalse(testCase, any(contains(all_names, name)));
end

public_numbers = [saved.public_config.L, ...
    saved.public_config.Delta_num, saved.public_config.Delta, ...
    saved.public_config.T, saved.public_config.S, ...
    saved.public_config.md, saved.public_config.len_skm, ...
    saved.public_config.num_vertex_w, ...
    saved.public_config.sigma.master, ...
    saved.public_config.sigma.trans, ...
    saved.public_config.sigma.suff];
verifyFalse(testCase, isfield(trial.config, "layer_seeds"));
reproducibility_seeds = [trial.config.shared_seed, trial.config.user_seed];
verifyFalse(testCase, any(ismember(public_numbers, reproducibility_seeds)));
verifyFalse(testCase, contains_secret_material(saved, trial));
end

function testSecretScannerDetectsNeutralNestedByteSequence(testCase)
trial = testCase.TestData.trial;
neutral = struct("payload", {{uint8(7), ...
    [uint8(8); trial.key_ring.K_trans; uint8(9)]}});

verifyTrue(testCase, contains_secret_material(neutral, trial));
end

function testInvalidInputsFailBeforeCreatingOutputs(testCase)
trial = testCase.TestData.trial;
invalid_trials = basic_invalid_trials(trial);
domain_invalid = domain_invalid_trials(trial);
invalid_trials = [invalid_trials; domain_invalid];

for index = 1:numel(invalid_trials)
    output_dir = tempname;
    cleanup = onCleanup(@() remove_directory(output_dir));
    verifyError(testCase, @() save_hierarchical_outputs( ...
        invalid_trials{index}, output_dir), ...
        "hierarchical:InvalidOutputTrial");
    verifyFalse(testCase, isfolder(output_dir));
    clear cleanup
end

verifyError(testCase, @() save_hierarchical_outputs( ...
    trial, ["first", "second"]), ...
    "hierarchical:InvalidOutputDirectory");
verifyError(testCase, @() save_hierarchical_outputs( ...
    trial, tempname, 0), ...
    "hierarchical:InvalidReplacePolicy");
verifyError(testCase, @() save_hierarchical_outputs( ...
    trial, tempname, [true, false]), ...
    "hierarchical:InvalidReplacePolicy");
verifyError(testCase, @() save_hierarchical_outputs( ...
    trial, tempname, false, false), ...
    "hierarchical:InvalidReplacePolicy");
end

function testOverwriteReplacesManagedSetAndPreservesUnrelatedFiles(testCase)
output_dir = tempname;
strict_existing_dir = string(tempname);
strict_new_dir = string(tempname);
cleanup = onCleanup(@() remove_directories( ...
    [string(output_dir), strict_existing_dir, strict_new_dir]));
trial = testCase.TestData.trial;
save_hierarchical_outputs(trial, output_dir);
write_text(fullfile(output_dir, "notes.txt"), "keep me");

updated = trial;
updated.points.master(:, 1) = updated.points.master(:, 1) + 0.125;
updated.results.runtime_seconds(2) = ...
    updated.results.runtime_seconds(2) + 1;
save_hierarchical_outputs(updated, output_dir);

verifyEqual(testCase, output_names(output_dir), ...
    sort([managed_names(), "notes.txt"]));
verifyEqual(testCase, string(fileread(fullfile(output_dir, ...
    "notes.txt"))), "keep me");
saved_metrics = readtable(fullfile(output_dir, "metrics.csv"), ...
    "TextType", "string");
verifyEqual(testCase, saved_metrics.runtime_seconds(2), ...
    updated.results.runtime_seconds(2), "AbsTol", 1e-10);
saved_master = stlread(fullfile(output_dir, "master.stl"));
verifyEqual(testCase, canonical_faces(saved_master.Points, ...
    saved_master.ConnectivityList), canonical_faces( ...
    double(single(updated.points.master)), updated.mesh.connectivity), ...
    "AbsTol", 1e-6);

[created, message] = mkdir(strict_existing_dir);
assert(created, message);
sentinel_path = fullfile(strict_existing_dir, "original.stl");
sentinel = uint8([0, 17, 34, 255]);
write_bytes(sentinel_path, sentinel);
names_before = output_names(strict_existing_dir);
verifyError(testCase, @() save_hierarchical_outputs( ...
    updated, strict_existing_dir, false), ...
    "hierarchical:OutputTransactionFailed");
verifyEqual(testCase, output_names(strict_existing_dir), names_before);
sentinel_after = read_bytes(strict_existing_dir, "original.stl");
verifyEqual(testCase, sentinel_after{1}, sentinel(:));

save_hierarchical_outputs(updated, strict_new_dir, false);
verifyEqual(testCase, output_names(strict_new_dir), managed_names());
clear cleanup
end

function testStagingFailureLeavesExistingOutputsUntouched(testCase)
output_dir = tempname;
cleanup = onCleanup(@() remove_directory(output_dir));
trial = testCase.TestData.trial;
save_hierarchical_outputs(trial, output_dir);
write_text(fullfile(output_dir, "notes.txt"), "keep me");

delete(fullfile(output_dir, "metrics.csv"));
mkdir(fullfile(output_dir, "metrics.csv"));
snapshot_names = managed_names();
snapshot_names(snapshot_names == "metrics.csv") = [];
before = read_bytes(output_dir, snapshot_names);

updated = trial;
for state = ["original", "encrypted", "sufficient", ...
        "transparent", "master"]
    updated.points.(state)(:, 1) = updated.points.(state)(:, 1) + 1;
end
verifyError(testCase, @() save_hierarchical_outputs(updated, output_dir), ...
    "hierarchical:OutputTransactionFailed");

after = read_bytes(output_dir, snapshot_names);
verifyEqual(testCase, after, before);
verifyTrue(testCase, isfolder(fullfile(output_dir, "metrics.csv")));
verifyEqual(testCase, string(fileread(fullfile(output_dir, ...
    "notes.txt"))), "keep me");
clear cleanup
end

function testMidCommitFailureRestoresManagedOutputs(testCase)
output_dir = string(tempname);
stage_dir = string(tempname);
strict_output_dir = string(tempname);
strict_stage_dir = string(tempname);
cleanup = onCleanup(@() remove_directories( ...
    [output_dir, stage_dir, strict_output_dir, strict_stage_dir]));
trial = testCase.TestData.trial;
save_hierarchical_outputs(trial, output_dir);
write_text(fullfile(output_dir, "notes.txt"), "keep me");
before = read_bytes(output_dir, managed_names());

updated = trial;
updated.results.runtime_seconds(2) = ...
    updated.results.runtime_seconds(2) + 1;
save_hierarchical_outputs(updated, stage_dir);
move_count = 0;
verifyError(testCase, @() replace_managed_outputs( ...
    stage_dir, output_dir, managed_names(), @injected_move), ...
    "hierarchical:OutputTransactionFailed");

verifyEqual(testCase, read_bytes(output_dir, managed_names()), before);
verifyEqual(testCase, string(fileread(fullfile(output_dir, ...
    "notes.txt"))), "keep me");

save_hierarchical_outputs(updated, strict_stage_dir);
write_text(fullfile(strict_stage_dir, "extra.txt"), "unexpected");
verifyError(testCase, @() replace_managed_outputs( ...
    strict_stage_dir, strict_output_dir, managed_names(), false), ...
    "hierarchical:InvalidOutputTransaction");
verifyFalse(testCase, isfolder(strict_output_dir));
delete(fullfile(strict_stage_dir, "extra.txt"));
[created, message] = mkdir(fullfile(strict_stage_dir, "extra"));
assert(created, message);
verifyError(testCase, @() replace_managed_outputs( ...
    strict_stage_dir, strict_output_dir, managed_names(), false), ...
    "hierarchical:InvalidOutputTransaction");
verifyFalse(testCase, isfolder(strict_output_dir));
rmdir(fullfile(strict_stage_dir, "extra"));

strict_move_count = 0;
strict_sentinel_name = "encrypted.stl";
strict_sentinel = uint8([255, 34, 17, 0]);
verifyError(testCase, @() replace_managed_outputs( ...
    strict_stage_dir, strict_output_dir, managed_names(), ...
    @injected_strict_move, false), ...
    "hierarchical:OutputTransactionFailed");
verifyEqual(testCase, strict_move_count, 1);
verifyTrue(testCase, isfolder(strict_stage_dir));
verifyEqual(testCase, output_names(strict_stage_dir), managed_names());
verifyTrue(testCase, isfolder(strict_output_dir));
verifyEqual(testCase, output_names(strict_output_dir), ...
    strict_sentinel_name);
sentinel_after = read_bytes(strict_output_dir, strict_sentinel_name);
verifyEqual(testCase, sentinel_after{1}, strict_sentinel(:));
clear cleanup

    function injected_move(source, destination)
        move_count = move_count + 1;
        if move_count == 10
            error("hierarchical:InjectedMoveFailure", ...
                "Injected promotion failure.");
        end
        move_file(source, destination);
    end

    function injected_strict_move(source, destination)
        strict_move_count = strict_move_count + 1;
        assert(strict_move_count == 1, ...
            "Strict publication must move the stage exactly once.");
        if isfile(destination)
            delete(destination);
        end
        [created, message] = mkdir(strict_output_dir);
        assert(created, message);
        write_bytes(fullfile(strict_output_dir, ...
            strict_sentinel_name), strict_sentinel);
        move_path_without_replace(source, destination);
    end
end

function testFailedRollbackRetainsBackup(testCase)
output_dir = string(tempname);
stage_dir = string(tempname);
cleanup = onCleanup(@() remove_directories([output_dir, stage_dir]));
trial = testCase.TestData.trial;
save_hierarchical_outputs(trial, output_dir);
save_hierarchical_outputs(trial, stage_dir);
move_count = 0;
caught = [];
try
    replace_managed_outputs(stage_dir, output_dir, managed_names(), ...
        @injected_move);
catch exception
    caught = exception;
end

verifyNotEmpty(testCase, caught);
verifyEqual(testCase, string(caught.identifier), ...
    "hierarchical:OutputTransactionFailed");
match = regexp(caught.message, ...
    'Backup retained at "([^"]+)"', "tokens", "once");
verifyNotEmpty(testCase, match);
backup_dir = string(match{1});
backup_cleanup = onCleanup(@() remove_directory(backup_dir));
verifyTrue(testCase, isfolder(backup_dir));
verifyTrue(testCase, isfile(fullfile(backup_dir, "master.stl")));
clear backup_cleanup cleanup

    function injected_move(source, destination)
        move_count = move_count + 1;
        if any(move_count == [10, 12])
            error("hierarchical:InjectedMoveFailure", ...
                "Injected promotion or rollback failure.");
        end
        move_file(source, destination);
    end
end

function testDemoPreservesCallerPath(testCase)
path_before = path;
output_dir = tempname;
cleanup = onCleanup(@() restore_path_and_remove_output( ...
    path_before, output_dir));
config = demo_hierarchical_config();
config.output_dir = output_dir;
evalc("run_hierarchical_demo(config);");
verifyEqual(testCase, path, path_before);
clear cleanup
end

function trials = basic_invalid_trials(trial)
trials = cell(8, 1);
trials{1} = rmfield(trial, "results");
trials{2} = trial;
trials{2}.points = rmfield(trial.points, "master");
trials{3} = trial;
trials{3}.points.master(1, 1) = NaN;
trials{4} = trial;
trials{4}.points.master = trial.points.master(1:end - 1, :);
trials{5} = trial;
trials{5}.mesh.connectivity(1, 1) = 0;
trials{6} = trial;
trials{6}.results = trial.results(:, 1:end - 1);
trials{7} = trial;
trials{7}.config = rmfield(trial.config, "master_key_hex");
trials{8} = trial;
trials{8}.config = rmfield(trial.config, "master_iv_hex");
end

function trials = domain_invalid_trials(trial)
trials = repmat({trial}, 15, 1);
trials{1}.results.mse(2) = -1;
trials{2}.results.mae(2) = NaN;
trials{3}.results.mse(1) = 1;
trials{4}.results.snr_db(1) = NaN;
trials{5}.results.snr_db(2) = Inf;
trials{6}.results.watermark_accuracy(1) = 0;
trials{7}.results.watermark_accuracy(2) = 1;
trials{8}.results.watermark_accuracy(3) = 1.1;
trials{9}.results.runtime_seconds(2) = -1;
trials{10}.results.lut_bytes(2) = -1;
trials{11}.watermark(1) = 0;
trials{12}.watermark = char(trial.watermark + 65);
trials{13}.results.runtime_seconds(2) = Inf;
trials{14}.results.lut_bytes(3) = 0.5;
trials{15}.results.watermark_accuracy(3) = NaN;
end

function names = managed_names()
names = sort(["encrypted.stl", "master.stl", "metrics.csv", ...
    "original.stl", "sufficient.stl", "transparent.stl", ...
    "trial.mat"]);
end

function names = output_names(output_dir)
listing = dir(output_dir);
names = sort(string({listing(~[listing.isdir]).name}));
end

function canonical = canonical_faces(points, connectivity)
face_count = size(connectivity, 1);
canonical = zeros(face_count, 9);
for index = 1:face_count
    vertices = double(points(connectivity(index, :), :));
    cycles = [reshape(vertices([1, 2, 3], :)', 1, 9); ...
        reshape(vertices([2, 3, 1], :)', 1, 9); ...
        reshape(vertices([3, 1, 2], :)', 1, 9)];
    cycles = sortrows(cycles);
    canonical(index, :) = cycles(1, :);
end
canonical = sortrows(canonical);
end

function values = read_bytes(output_dir, names)
values = cell(size(names));
for index = 1:numel(names)
    file_id = fopen(fullfile(output_dir, names(index)), "r");
    assert(file_id >= 0);
    file_cleanup = onCleanup(@() fclose(file_id));
    values{index} = fread(file_id, Inf, "*uint8");
    clear file_cleanup
end
end

function write_text(path, value)
file_id = fopen(path, "w");
assert(file_id >= 0);
cleanup = onCleanup(@() fclose(file_id));
fprintf(file_id, "%s", value);
clear cleanup
end

function write_bytes(path, value)
file_id = fopen(path, "wb");
assert(file_id >= 0);
cleanup = onCleanup(@() fclose(file_id));
fwrite(file_id, value, "uint8");
clear cleanup
end

function move_file(source, destination)
[success, message] = movefile(source, destination, "f");
assert(success, message);
end

function move_path_without_replace(source, destination)
copy_options = javaArray("java.nio.file.CopyOption", 0);
source_path = javaObject("java.io.File", char(source)).toPath();
destination_path = javaObject( ...
    "java.io.File", char(destination)).toPath();
javaMethod("move", "java.nio.file.Files", source_path, ...
    destination_path, copy_options);
end

function restore_path_and_remove_output(path_before, output_dir)
path(path_before);
remove_directory(output_dir);
end

function remove_directories(paths)
for directory = paths
    remove_directory(directory);
end
end

function remove_directory(path)
if isfolder(path)
    rmdir(path, "s");
end
end

function names = recursive_field_names(value)
names = strings(0, 1);
if isstruct(value)
    for index = 1:numel(value)
        fields = string(fieldnames(value(index)));
        names = [names; fields]; %#ok<AGROW>
        for field = fields'
            names = [names; recursive_field_names( ...
                value(index).(field))]; %#ok<AGROW>
        end
    end
elseif istable(value)
    fields = string(value.Properties.VariableNames)';
    names = [names; fields];
    for field = fields'
        names = [names; recursive_field_names(value.(field))]; %#ok<AGROW>
    end
elseif iscell(value)
    for index = 1:numel(value)
        names = [names; recursive_field_names(value{index})]; %#ok<AGROW>
    end
end
end

function found = contains_secret_material(value, trial)
ring_fields = string(fieldnames(trial.key_ring));
secret_bytes = cell(numel(ring_fields), 1);
for index = 1:numel(ring_fields)
    secret_bytes{index} = trial.key_ring.(ring_fields(index));
end
secret_text = [string(trial.config.master_key_hex), ...
    string(trial.config.master_iv_hex)];
found = contains_secret_value(value, secret_bytes, secret_text);
end

function found = contains_secret_value(value, secret_bytes, secret_text)
if isstruct(value)
    found = false;
    for index = 1:numel(value)
        fields = string(fieldnames(value(index)));
        for field = fields'
            if contains_secret_value( ...
                    value(index).(field), secret_bytes, secret_text)
                found = true;
                return
            end
        end
    end
elseif istable(value)
    found = false;
    for field = string(value.Properties.VariableNames)
        if contains_secret_value(value.(field), secret_bytes, secret_text)
            found = true;
            return
        end
    end
elseif iscell(value)
    found = false;
    for index = 1:numel(value)
        if contains_secret_value(value{index}, secret_bytes, secret_text)
            found = true;
            return
        end
    end
elseif ischar(value) || isstring(value)
    text_values = string(value);
    text_values = lower(text_values(~ismissing(text_values)));
    found = false;
    for secret = lower(secret_text)
        if any(contains(text_values, secret), "all")
            found = true;
            return
        end
    end
elseif isnumeric(value)
    found = numeric_contains_secret(value, secret_bytes);
else
    found = false;
end
end

function found = numeric_contains_secret(value, secret_bytes)
found = false;
if isempty(value) || ~isreal(value)
    return
end

value_size = size(value);
for dimension = 1:ndims(value)
    if value_size(dimension) == 1
        continue
    end
    order = [dimension, 1:dimension - 1, ...
        dimension + 1:ndims(value)];
    lines = reshape(permute(value, order), value_size(dimension), []);
    for line_index = 1:size(lines, 2)
        line = lines(:, line_index);
        for secret_index = 1:numel(secret_bytes)
            if line_contains_bytes(line, secret_bytes{secret_index})
                found = true;
                return
            end
        end
    end
end
end

function found = line_contains_bytes(line, secret)
secret = uint8(secret(:));
found = false;
if numel(line) < numel(secret)
    return
end

for first = 1:numel(line) - numel(secret) + 1
    candidate = line(first:first + numel(secret) - 1);
    valid_bytes = all(isfinite(candidate)) && ...
        all(candidate >= 0 & candidate <= 255) && ...
        all(candidate == floor(candidate));
    if valid_bytes && isequal(uint8(candidate(:)), secret)
        found = true;
        return
    end
end
end
