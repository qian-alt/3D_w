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
seeds = config.layer_seeds;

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
config = default_hierarchical_config();
rng(config.shared_seed, "twister");
[G, ~] = G_Gen(config.T, config.L, config.S);

before = rng;
cleanup = onCleanup(@() rng(before));
[first_w, first_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);
after = rng;
[second_w, second_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);

verifyEqual(testCase, before, after);
verifyEqual(testCase, first_w, second_w);
verifyEqual(testCase, first_WLUT, second_WLUT);
verifyTrue(testCase, all(first_w == -1 | first_w == 1));
verifyEqual(testCase, first_WLUT, ...
    config.Delta / (4 * config.S) * G * first_w);
verifyError(testCase, @() WLUT_Gen( ...
    config.L, config.Delta, config.S, G(:, 1:end-1), config.user_seed), ...
    "hierarchical:InvalidWatermarkInput");

clear cleanup
end

function testThreeCompositeDlutDefinitions(testCase)
config = default_hierarchical_config();
sigma = config.sigma;
seeds = config.layer_seeds;
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, ...
    seeds.master, seeds.trans, seeds.suff);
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
