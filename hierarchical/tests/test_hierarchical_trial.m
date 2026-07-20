function tests = test_hierarchical_trial
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));

rng_cleanup = preserve_rng(); %#ok<NASGU>
rng(4517, "twister");
before = rng;
fixed_config = demo_hierarchical_config();
first = run_hierarchical_trial(fixed_config);
after_first = rng;
second = run_hierarchical_trial(fixed_config);
after_second = rng;

testCase.TestData.fixed_config = fixed_config;
testCase.TestData.first = first;
testCase.TestData.second = second;
testCase.TestData.rng_before = before;
testCase.TestData.rng_after_first = after_first;
testCase.TestData.rng_after_second = after_second;
clear rng_cleanup
end

function testTrialRequiresExplicitOwnerCredentials(testCase)
verifyError(testCase, @() run_hierarchical_trial(), ...
    "hierarchical:MissingOwnerCredentials");
end

function testMeshQualityMetricsExactAndNonfiniteSnr(testCase)
reference = [1, 2, 3; 4, 5, 6];
candidate = reference + 1;

metrics = mesh_quality_metrics(reference, candidate);
identical = mesh_quality_metrics(reference, reference);
zero_signal = mesh_quality_metrics(zeros(2), ones(2));

verifyEqual(testCase, sort(string(fieldnames(metrics))), ...
    sort(["mse"; "mae"; "snr_db"]));
verifyEqual(testCase, metrics.mse, 1);
verifyEqual(testCase, metrics.mae, 1);
verifyGreaterThan(testCase, metrics.snr_db, 0);
verifyEqual(testCase, identical.mse, 0);
verifyEqual(testCase, identical.mae, 0);
verifyEqual(testCase, identical.snr_db, Inf);
verifyEqual(testCase, zero_signal.snr_db, -Inf);
end

function testMeshQualityMetricsRejectMalformedInputs(testCase)
verifyError(testCase, @() mesh_quality_metrics([1, 2], [1; 2]), ...
    "hierarchical:MetricSizeMismatch");

invalid_pairs = { ...
    {[1, 2], {1, 2}}, ...
    {complex([1, 2], 1), [1, 2]}, ...
    {[1, NaN], [1, 2]}, ...
    {[1, 2], [1, Inf]}, ...
    {[], []}};
for index = 1:numel(invalid_pairs)
    pair = invalid_pairs{index};
    verifyError(testCase, @() mesh_quality_metrics(pair{1}, pair{2}), ...
        "hierarchical:InvalidMetricInput");
end
end

function testDemoTrialGeometryResultsAndPackages(testCase)
trial = testCase.TestData.first;
levels = ["sufficient", "transparent", "master"];
states = ["original"; "encrypted"; levels'];

verifyEqual(testCase, trial.config, testCase.TestData.fixed_config);
expected_key_ring = Key_3L_Gen(trial.mesh.r, ...
    trial.config.master_key_hex, trial.config.master_iv_hex);
verifyEqual(testCase, trial.key_ring, expected_key_ring);
verifyEqual(testCase, trial.layers, generate_layer_luts( ...
    trial.config.T, trial.config.sigma, trial.key_ring));
verifyEqual(testCase, trial.points.original, trial.mesh.points);
verifyEqual(testCase, sort(string(fieldnames(trial.points))), ...
    sort(states));
for state = states'
    points = trial.points.(state);
    verifySize(testCase, points, [8614, 3]);
    verifyTrue(testCase, all(isfinite(points), "all"));
end

expected_columns = ["state", "mse", "mae", "snr_db", ...
    "watermark_accuracy", "runtime_seconds", "lut_bytes"];
verifyEqual(testCase, string(trial.results.Properties.VariableNames), ...
    expected_columns);
verifyEqual(testCase, trial.results.state, states);
verifyEqual(testCase, height(trial.results), 5);
verifyTrue(testCase, all(isnan( ...
    trial.results.watermark_accuracy(1:2))));
verifyEqual(testCase, trial.results.watermark_accuracy(3:5), ...
    ones(3, 1));

verifyGreaterThan(testCase, trial.results.snr_db(5), ...
    trial.results.snr_db(4));
verifyGreaterThan(testCase, trial.results.snr_db(4), ...
    trial.results.snr_db(3));
verifyGreaterThan(testCase, trial.results.snr_db(3), ...
    trial.results.snr_db(2));
for metric_name = ["mse", "mae"]
    values = trial.results.(metric_name);
    verifyGreaterThan(testCase, values(2), values(3));
    verifyGreaterThan(testCase, values(3), values(4));
    verifyGreaterThan(testCase, values(4), values(5));
end
verifyGreaterThan(testCase, diff(trial.results.snr_db(2:5)), ...
    0.3 * ones(3, 1));
verifyGreaterThan(testCase, -diff(trial.results.mse(2:5)), ...
    0.001 * ones(3, 1));

verifyTrue(testCase, any(trial.points.sufficient ~= ...
    trial.points.transparent, "all"));
verifyTrue(testCase, any(trial.points.transparent ~= ...
    trial.points.master, "all"));
verifyTrue(testCase, any(trial.points.sufficient ~= ...
    trial.points.master, "all"));

verifyEqual(testCase, sort(string(fieldnames(trial.client_packages))), ...
    sort(levels)');
for level = levels
    package = trial.client_packages.(level);
    verifyEqual(testCase, package.access_level, level);
    verifySize(testCase, package.composite_DLUT, [trial.config.T, 1]);
    verifyEqual(testCase, numel(package.projection.key_skm), ...
        trial.shared.repeat_t + 1);
    verifyEqual(testCase, package.projection.key_skm, ...
        trial.shared.key_skm(1:trial.shared.repeat_t + 1));

    package_fields = string(fieldnames(package));
    verifyFalse(testCase, any(ismember(package_fields, ...
        ["ELUT", "master", "trans", "suff", "radii"])));
    verifyFalse(testCase, any(contains(package_fields, "ELUT")));
    verifyFalse(testCase, any(isfield(package.projection, ...
        ["G", "A", "index_sd", "delta"])));
    verifyFalse(testCase, has_owner_key_material(package));
end

expected_lut_bytes = [3 * trial.config.T * 8; 0; ...
    repmat(trial.config.T * 8, 3, 1)];
verifyEqual(testCase, trial.results.lut_bytes, expected_lut_bytes);
verifyEqual(testCase, trial.results.runtime_seconds(1), 0);
verifyGreaterThanOrEqual(testCase, trial.results.runtime_seconds, ...
    zeros(5, 1));
verifyTrue(testCase, all(isfinite(trial.results.runtime_seconds)));
end

function testDemoTrialReturnsPositiveRadii(testCase)
trial = testCase.TestData.first;
states = ["original"; "encrypted"; "sufficient"; ...
    "transparent"; "master"];

verifyEqual(testCase, sort(string(fieldnames(trial.radii))), ...
    sort(states));
for state = states'
    radii = trial.radii.(state);
    verifySize(testCase, radii, [8614, 1]);
    verifyTrue(testCase, all(isfinite(radii)));
    verifyGreaterThan(testCase, radii, zeros(8614, 1));
end
end

function testLutBytesRemainDoubleForIntegerT(testCase)
config = testCase.TestData.fixed_config;
config.T = uint16(3000);

trial = run_hierarchical_trial(config);

verifyClass(testCase, trial.results.lut_bytes, "double");
verifyEqual(testCase, trial.results.lut_bytes, ...
    [72000; 0; 24000; 24000; 24000]);
end

function testMasterMatchesOneWatermarkBaseline(testCase)
trial = testCase.TestData.first;
expected_master_r = apply_grouped_lut( ...
    trial.mesh.r, trial.WLUT, trial.shared, trial.config, true);
expected_points = spherical_to_points(expected_master_r, ...
    trial.mesh.theta, trial.mesh.phi);

verifyEqual(testCase, trial.points.master, expected_points, ...
    "AbsTol", 1e-10);
end

function testTrialIsDeterministicAndPreservesCallerRng(testCase)
first = testCase.TestData.first;
second = testCase.TestData.second;

verifyEqual(testCase, testCase.TestData.rng_after_first, ...
    testCase.TestData.rng_before);
verifyEqual(testCase, testCase.TestData.rng_after_second, ...
    testCase.TestData.rng_before);
verifyEqual(testCase, first.config, second.config);
verifyEqual(testCase, first.mesh, second.mesh);
verifyEqual(testCase, first.key_ring, second.key_ring);
verifyEqual(testCase, first.layers, second.layers);
verifyEqual(testCase, first.shared, second.shared);
verifyEqual(testCase, first.watermark, second.watermark);
verifyEqual(testCase, first.WLUT, second.WLUT);
verifyEqual(testCase, first.radii, second.radii);
verifyEqual(testCase, first.points, second.points);
verifyEqual(testCase, first.client_packages, second.client_packages);
verifyEqual(testCase, first.results(:, 1:5), second.results(:, 1:5));
verifyEqual(testCase, first.results.lut_bytes, second.results.lut_bytes);
end

function testAllLevelsUseTheSameEncryptedGeometry(testCase)
trial = testCase.TestData.first;
encryption_lut = trial.layers.master + trial.layers.trans + ...
    trial.layers.suff;
encrypted_r = apply_grouped_lut(trial.mesh.r, encryption_lut, ...
    trial.shared, trial.config, true);
expected_encrypted_points = spherical_to_points(encrypted_r, ...
    trial.mesh.theta, trial.mesh.phi);

verifyEqual(testCase, trial.points.encrypted, ...
    expected_encrypted_points, "AbsTol", 1e-10);
for level = ["sufficient", "transparent", "master"]
    package = trial.client_packages.(level);
    decrypted_r = apply_grouped_lut(encrypted_r, ...
        package.composite_DLUT, package.projection, ...
        package.parameters, false);
    expected_points = spherical_to_points(decrypted_r, ...
        trial.mesh.theta, trial.mesh.phi);
    verifyEqual(testCase, trial.points.(level), expected_points, ...
        "AbsTol", 1e-10);
end
end

function cleanup = preserve_rng()
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
end

function found = has_owner_key_material(value)
forbidden = ["key_ring", "master_key_hex", "master_iv_hex", ...
    "K_master", "K_trans", "K_suff", "IV_master", "IV_trans", ...
    "IV_suff", "B0_master", "B0_trans", "C0_master", "C0_trans"];
found = false;
if ~isstruct(value)
    return
end
for index = 1:numel(value)
    names = string(fieldnames(value(index)));
    if any(ismember(names, forbidden))
        found = true;
        return
    end
    for name = names'
        if has_owner_key_material(value(index).(name))
            found = true;
            return
        end
    end
end
end
