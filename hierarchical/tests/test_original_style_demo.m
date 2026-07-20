function tests = test_original_style_demo
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
testCase.TestData.repo_dir = repo_dir;
end

function testThreeLayerElutMatchesReference(testCase)
config = default_hierarchical_config();
sigma = config.sigma;
seeds = legacy_layer_seeds();

before = rng;
cleanup = onCleanup(@() rng(before));
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, ...
    seeds.master, seeds.trans, seeds.suff);
after = rng;
reference = generate_layer_luts(config.T, sigma, seeds);

verifyEqual(testCase, before, after);
verifyEqual(testCase, ELUT_master, reference.master);
verifyEqual(testCase, ELUT_trans, reference.trans);
verifyEqual(testCase, ELUT_suff, reference.suff);

integer_sigma = struct("master", uint8(1), "trans", uint8(2), ...
    "suff", uint8(3));
double_reference = generate_layer_luts(config.T, ...
    structfun(@double, integer_sigma, "UniformOutput", false), seeds);
[integer_master, integer_trans, integer_suff] = ELUT_3L_Gen( ...
    integer_sigma.master, integer_sigma.trans, integer_sigma.suff, ...
    uint16(config.T), uint16(seeds.master), uint16(seeds.trans), ...
    uint16(seeds.suff));
verifyEqual(testCase, integer_master, double_reference.master);
verifyEqual(testCase, integer_trans, double_reference.trans);
verifyEqual(testCase, integer_suff, double_reference.suff);

verifyError(testCase, @() ELUT_3L_Gen( ...
    1, 0.5, 2, config.T, seeds.master, seeds.trans, seeds.suff), ...
    "hierarchical:InvalidSigmaOrder");
verifyError(testCase, @() ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, ...
    seeds.master, seeds.trans, seeds.master), ...
    "hierarchical:DuplicateLayerSeeds");

clear cleanup
end

function testMappingGeneratorMatchesOriginalRules(testCase)
config = default_hierarchical_config();
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
T = 24;
L = 4;
S = 3;

rng(config.shared_seed, "twister");
[first_G, first_index_G] = G_Gen(T, L, S);
generator_rng = rng;
rng(config.shared_seed, "twister");
[second_G, second_index_G] = G_Gen(T, L, S);
rng(config.shared_seed, "twister");
[reference_G, reference_index_G] = original_mapping_loop(T, L, S);
reference_rng = rng;
rng(config.shared_seed, "twister");
[integer_G, integer_index_G] = G_Gen( ...
    uint16(T), uint8(L), uint32(S));

verifyEqual(testCase, first_G, second_G);
verifyEqual(testCase, first_index_G, second_index_G);
verifyEqual(testCase, first_G, reference_G);
verifyEqual(testCase, first_index_G, reference_index_G);
verifyEqual(testCase, generator_rng, reference_rng);
verifyEqual(testCase, integer_G, reference_G);
verifyEqual(testCase, integer_index_G, reference_index_G);
verifySize(testCase, first_G, [T, L]);
verifySize(testCase, first_index_G, [T, 1]);
verifyEqual(testCase, sum(first_G, 2), ones(T, 1));
verifyTrue(testCase, all(first_G(:) == 0 | first_G(:) == 1));
verifyTrue(testCase, all(sum(first_G, 1) >= S));
verifyEqual(testCase, first_index_G, first_G * (1:L)');
verifyError(testCase, @() G_Gen(3, 4, 1), ...
    "hierarchical:InsufficientLutAssignments");

clear cleanup
end

function testWatermarkLutGenerator(testCase)
entry_rng = rng;
cleanup = onCleanup(@() rng(entry_rng));
config = default_hierarchical_config();
rng(config.shared_seed, "twister");
[G, ~] = G_Gen(config.T, config.L, config.S);

caller_rng = rng;
[first_w, first_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);
verifyEqual(testCase, caller_rng, rng);

stream = RandStream("mt19937ar", "Seed", config.user_seed);
expected_w = 2 * randi(stream, [0, 1], config.L, 1) - 1;
expected_WLUT = config.Delta / (4 * config.S) * double(G) * expected_w;
verifyEqual(testCase, first_w, expected_w);
verifyEqual(testCase, first_WLUT, expected_WLUT);
verifyTrue(testCase, all(first_w == -1 | first_w == 1));

[repeat_w, repeat_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);
verifyEqual(testCase, repeat_w, first_w);
verifyEqual(testCase, repeat_WLUT, first_WLUT);

second_seed = config.user_seed + 1;
second_stream = RandStream("mt19937ar", "Seed", second_seed);
expected_second_w = 2 * randi( ...
    second_stream, [0, 1], config.L, 1) - 1;
expected_second_WLUT = config.Delta / (4 * config.S) * ...
    double(G) * expected_second_w;
[second_w, second_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, second_seed);
verifyEqual(testCase, second_w, expected_second_w);
verifyEqual(testCase, second_WLUT, expected_second_WLUT);
verifyNotEqual(testCase, second_w, first_w);

[mixed_w, mixed_WLUT] = WLUT_Gen(uint16(config.L), ...
    single(config.Delta), uint8(config.S), single(G), ...
    uint32(config.user_seed));
verifyEqual(testCase, mixed_w, expected_w);
verifyEqual(testCase, mixed_WLUT, expected_WLUT);

verifyError(testCase, @() WLUT_Gen( ...
    0, config.Delta, config.S, G, config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");
verifyError(testCase, @() WLUT_Gen( ...
    config.L, config.Delta, 0, G, config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");
verifyError(testCase, @() WLUT_Gen( ...
    config.L, config.Delta, config.S, G, 2^32), ...
    "hierarchical:InvalidWatermarkInput");
verifyError(testCase, @() WLUT_Gen( ...
    config.L, NaN, config.S, G, config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");
verifyError(testCase, @() WLUT_Gen( ...
    config.L, config.Delta, config.S, G(:, 1:end-1), config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");
invalid_G = G;
invalid_G(1) = Inf;
verifyError(testCase, @() WLUT_Gen( ...
    config.L, config.Delta, config.S, invalid_G, config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");
verifyError(testCase, @() WLUT_Gen( ...
    1, realmax("double"), 1, realmax("double"), 1), ...
    "hierarchical:InvalidWatermarkInput");
verifyEqual(testCase, caller_rng, rng);

clear cleanup
end

function testThreeCompositeDlutDefinitions(testCase)
entry_rng = rng;
cleanup = onCleanup(@() rng(entry_rng));
config = default_hierarchical_config();
sigma = config.sigma;
key_ring = Key_3L_Gen((900:918)', ...
    config.master_key_hex, config.master_iv_hex);
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, key_ring);
rng(config.shared_seed, "twister");
[G, ~] = G_Gen(config.T, config.L, config.S);
stream = RandStream("mt19937ar", "Seed", config.user_seed);
w = 2 * randi(stream, [0, 1], config.L, 1) - 1;
WLUT = config.Delta / (4 * config.S) * G * w;

[DLUT_suff, DLUT_trans, DLUT_master] = DLUT_3L_Gen( ...
    ELUT_master, ELUT_trans, ELUT_suff, WLUT);

verifyEqual(testCase, DLUT_suff, -ELUT_suff + WLUT);
verifyEqual(testCase, DLUT_trans, ...
    -(ELUT_suff + ELUT_trans) + WLUT);
verifyEqual(testCase, DLUT_master, ...
    -(ELUT_suff + ELUT_trans + ELUT_master) + WLUT);
verifyError(testCase, @() DLUT_3L_Gen( ...
    ELUT_master, ELUT_trans, ELUT_suff, WLUT(1:end-1)), ...
    "hierarchical:LutSizeMismatch");

clear cleanup
end

function testTeachingScriptMatchesRobustTrial(testCase)
entry_rng = rng;
rng_cleanup = onCleanup(@() rng(entry_rng));
reference = run_hierarchical_trial(default_hierarchical_config());
script_path = fullfile(testCase.TestData.repo_dir, ...
    "hierarchical", "main_hierarchical.m");
temporary_output = string(tempname);
existing_output = string(tempname);
previous_output = string(getenv("HIERARCHICAL_OUTPUT_DIR"));
test_cleanup = onCleanup(@() cleanupTeachingScript( ...
    previous_output, [temporary_output, existing_output]));

[created, message] = mkdir(existing_output);
assert(created, message);
setenv("HIERARCHICAL_OUTPUT_DIR", existing_output);
verifyError(testCase, @() runTeachingScriptIsolated(script_path), ...
    "hierarchical:UnsafeOutputOverride");
verifyEmpty(testCase, listDirectoryEntries(existing_output));

setenv("HIERARCHICAL_OUTPUT_DIR", temporary_output);
actual = runTeachingScriptIsolated(script_path);

required = ["master_key_hex", "master_iv_hex", "key_ring", ...
    "K_master", "K_trans", "K_suff", "IV_master", "IV_trans", ...
    "IV_suff", "B0_master", "B0_trans", "C0_master", "C0_trans", ...
    "ELUT_master", "ELUT_trans", "ELUT_suff", "ELUT_sum", ...
    "G", "index_G", "SD_w", "A", "index_sd", "key_skm", ...
    "delta", "index_th", "w", "WLUT", "DLUT_suff", ...
    "DLUT_trans", "DLUT_master", "r_e", "r_d_suff", ...
    "r_d_trans", "r_d_master", "Points_e", "Points_d_suff", ...
    "Points_d_trans", "Points_d_master", "accuracy_suff", ...
    "accuracy_trans", "accuracy_master", "results"];
verifyTrue(testCase, all(isfield(actual, required)));
verifyEqual(testCase, actual.master_key_hex, reference.config.master_key_hex);
verifyEqual(testCase, actual.master_iv_hex, reference.config.master_iv_hex);
verifyEqual(testCase, actual.key_ring, reference.key_ring);
for name = ["K_master", "K_trans", "K_suff", ...
        "IV_master", "IV_trans", "IV_suff", "B0_master", ...
        "B0_trans", "C0_master", "C0_trans"]
    verifyEqual(testCase, actual.(name), reference.key_ring.(name));
end
verifyEqual(testCase, actual.ELUT_master, reference.layers.master);
verifyEqual(testCase, actual.ELUT_trans, reference.layers.trans);
verifyEqual(testCase, actual.ELUT_suff, reference.layers.suff);
verifyEqual(testCase, actual.w, reference.watermark);

actual_results = actual.results;
verifyEqual(testCase, actual_results.state, reference.results.state);
verifyEqual(testCase, actual_results.mse(2:end), ...
    reference.results.mse(2:end), "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.mae(2:end), ...
    reference.results.mae(2:end), "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.snr_db(2:end), ...
    reference.results.snr_db(2:end), "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.snr_db(1), Inf);
verifyEqual(testCase, actual_results.watermark_accuracy, ...
    reference.results.watermark_accuracy);
verifyEqual(testCase, actual_results.lut_bytes, ...
    reference.results.lut_bytes);
verifyEqual(testCase, actual.Points_e, ...
    reference.points.encrypted, "AbsTol", 1e-10);
verifyEqual(testCase, actual.Points_d_suff, ...
    reference.points.sufficient, "AbsTol", 1e-10);
verifyEqual(testCase, actual.Points_d_trans, ...
    reference.points.transparent, "AbsTol", 1e-10);
verifyEqual(testCase, actual.Points_d_master, ...
    reference.points.master, "AbsTol", 1e-10);
verifyEqual(testCase, [actual.accuracy_suff; actual.accuracy_trans; ...
    actual.accuracy_master], ones(3, 1));

verifyEqual(testCase, actual.output_dir, temporary_output);
verifyTrue(testCase, isfolder(actual.output_dir));
artifact_listing = listDirectoryEntries(actual.output_dir);
verifyFalse(testCase, any([artifact_listing.isdir]));
artifact_names = sort(string({artifact_listing.name}));
expected_artifacts = sort(["original.stl", "encrypted.stl", ...
    "sufficient.stl", "transparent.stl", "master.stl", ...
    "metrics.csv", "trial.mat"]);
verifyEqual(testCase, artifact_names, expected_artifacts);

saved = load(fullfile(actual.output_dir, "trial.mat"));
verifyEqual(testCase, saved.results, actual.results);
[~, mesh_stem, mesh_extension] = fileparts(actual.config.mesh_path);
verifyEqual(testCase, saved.public_config.mesh_name, ...
    string(mesh_stem) + string(mesh_extension));
verifyEqual(testCase, saved.public_config.vertex_count, ...
    size(reference.points.original, 1));
verifyEqual(testCase, saved.public_config.face_count, ...
    size(reference.mesh.connectivity, 1));
verifyEqual(testCase, saved.public_config.sigma, actual.config.sigma);
verifyEqual(testCase, actual.config.sigma, reference.config.sigma);

clear test_cleanup
clear rng_cleanup
verifyEqual(testCase, rng, entry_rng);
end

function actual = runTeachingScriptIsolated(script_path)
run(script_path);

actual.master_key_hex = master_key_hex;
actual.master_iv_hex = master_iv_hex;
actual.key_ring = key_ring;
actual.K_master = K_master;
actual.K_trans = K_trans;
actual.K_suff = K_suff;
actual.IV_master = IV_master;
actual.IV_trans = IV_trans;
actual.IV_suff = IV_suff;
actual.B0_master = B0_master;
actual.B0_trans = B0_trans;
actual.C0_master = C0_master;
actual.C0_trans = C0_trans;
actual.ELUT_master = ELUT_master;
actual.ELUT_trans = ELUT_trans;
actual.ELUT_suff = ELUT_suff;
actual.ELUT_sum = ELUT_sum;
actual.G = G;
actual.index_G = index_G;
actual.SD_w = SD_w;
actual.A = A;
actual.index_sd = index_sd;
actual.key_skm = key_skm;
actual.delta = delta;
actual.index_th = index_th;
actual.w = w;
actual.WLUT = WLUT;
actual.DLUT_suff = DLUT_suff;
actual.DLUT_trans = DLUT_trans;
actual.DLUT_master = DLUT_master;
actual.r_e = r_e;
actual.r_d_suff = r_d_suff;
actual.r_d_trans = r_d_trans;
actual.r_d_master = r_d_master;
actual.Points_e = Points_e;
actual.Points_d_suff = Points_d_suff;
actual.Points_d_trans = Points_d_trans;
actual.Points_d_master = Points_d_master;
actual.accuracy_suff = accuracy_suff;
actual.accuracy_trans = accuracy_trans;
actual.accuracy_master = accuracy_master;
actual.points = points;
actual.results = results;
actual.output_dir = string(output_dir);
actual.config = config;
end

function entries = listDirectoryEntries(directory)
entries = dir(directory);
names = string({entries.name});
keep = ~ismember(names, [".", ".."]);
entries = entries(keep);
end

function cleanupTeachingScript(previous_output, temporary_outputs)
setenv("HIERARCHICAL_OUTPUT_DIR", previous_output);

temp_root = string(tempdir);
if endsWith(temp_root, filesep)
    temp_root = extractBefore(temp_root, strlength(temp_root));
end
for temporary_output = temporary_outputs
    [output_parent, output_name, output_extension] = ...
        fileparts(temporary_output);
    verified_temporary_output = ...
        strcmpi(string(output_parent), temp_root) && ...
        strlength(string(output_name) + string(output_extension)) > 0;
    assert(verified_temporary_output, ...
        "Refusing to remove an unverified output directory.");
    if isfolder(temporary_output)
        rmdir(temporary_output, "s");
    end
end
end

function [G, index_G] = original_mapping_loop(T, L, S)
G_zero = 1;
index_G = zeros(T, 1);
while isempty(G_zero) == 0
    G = zeros(T, L);
    for index = 1:T
        column = randi([1, L]);
        G(index, column) = 1;
        index_G(index) = column;
    end
    sum_G = sum(G);
    G_zero = find(sum_G < S);
end
end

function seeds = legacy_layer_seeds()
seeds = struct("master", 1101, "trans", 1102, "suff", 1103);
end
