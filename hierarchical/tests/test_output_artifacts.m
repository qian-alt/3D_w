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
testCase.TestData.trial = run_hierarchical_trial();
testCase.TestData.output_dir = output_dir;
save_hierarchical_outputs(testCase.TestData.trial, output_dir);
end

function testWritesExactlyTheRequiredFiles(testCase)
expected = sort(["encrypted.stl", "master.stl", "metrics.csv", ...
    "original.stl", "sufficient.stl", "transparent.stl", ...
    "trial.mat"]);
listing = dir(testCase.TestData.output_dir);
actual = sort(string({listing(~[listing.isdir]).name}));

verifyEqual(testCase, actual, expected);
end

function testStlFilesContainValidMeshes(testCase)
trial = testCase.TestData.trial;
states = ["original", "encrypted", "sufficient", ...
    "transparent", "master"];
expected_face_count = size(trial.mesh.connectivity, 1);

for state = states
    mesh = stlread(fullfile(testCase.TestData.output_dir, ...
        state + ".stl"));
    verifyGreaterThan(testCase, size(mesh.Points, 1), 0);
    verifyEqual(testCase, size(mesh.Points, 2), 3);
    verifyEqual(testCase, size(mesh.ConnectivityList, 1), ...
        expected_face_count);
    verifyTrue(testCase, all(isfinite(mesh.Points), "all"));
    verifyTrue(testCase, all(isfinite(mesh.ConnectivityList), "all"));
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

function testTrialMatContainsOnlyCompactVariables(testCase)
mat_path = fullfile(testCase.TestData.output_dir, "trial.mat");
details = whos("-file", mat_path);
actual_names = sort(string({details.name}));
expected_names = sort(["config", "layer_seeds", "results", ...
    "watermark"]);

verifyEqual(testCase, actual_names, expected_names);
loaded = load(mat_path, "config", "layer_seeds", "results", ...
    "watermark");
verifyEqual(testCase, sort(string(fieldnames(loaded))), ...
    sort(expected_names(:)));
verifyEqual(testCase, loaded.config, testCase.TestData.trial.config);
verifyEqual(testCase, loaded.results, testCase.TestData.trial.results);
verifyEqual(testCase, loaded.watermark, ...
    testCase.TestData.trial.watermark);
verifyEqual(testCase, loaded.layer_seeds, ...
    testCase.TestData.trial.config.layer_seeds);

excluded = ["layers", "shared", "WLUT", "client_packages", ...
    "points"];
verifyFalse(testCase, any(ismember(actual_names, excluded)));
end

function testInvalidInputsFailBeforeCreatingOutputs(testCase)
trial = testCase.TestData.trial;
invalid_trials = cell(7, 1);
invalid_trials{1} = rmfield(trial, "results");
invalid_trials{2} = trial;
invalid_trials{2}.points = rmfield(trial.points, "master");
invalid_trials{3} = trial;
invalid_trials{3}.points.master(1, 1) = NaN;
invalid_trials{4} = trial;
invalid_trials{4}.points.master = trial.points.master(1:end - 1, :);
invalid_trials{5} = trial;
invalid_trials{5}.mesh.connectivity(1, 1) = 0;
invalid_trials{6} = trial;
invalid_trials{6}.results = trial.results(:, 1:end - 1);
invalid_trials{7} = trial;
invalid_trials{7}.config = rmfield(trial.config, "layer_seeds");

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
end

function remove_directory(path)
if isfolder(path)
    rmdir(path, "s");
end
end
