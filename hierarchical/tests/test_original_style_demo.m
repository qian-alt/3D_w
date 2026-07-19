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
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, ...
    seeds.master, seeds.trans, seeds.suff);
after = rng;
reference = generate_layer_luts(config.T, sigma, seeds);

verifyEqual(testCase, before, after);
verifyEqual(testCase, ELUT_master, reference.master);
verifyEqual(testCase, ELUT_trans, reference.trans);
verifyEqual(testCase, ELUT_suff, reference.suff);
verifyError(testCase, @() ELUT_3L_Gen( ...
    1, 0.5, 2, config.T, seeds.master, seeds.trans, seeds.suff), ...
    "hierarchical:InvalidSigmaOrder");
verifyError(testCase, @() ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, config.T, ...
    seeds.master, seeds.trans, seeds.master), ...
    "hierarchical:DuplicateLayerSeeds");
end

function testMappingGeneratorMatchesOriginalRules(testCase)
config = default_hierarchical_config();
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));

rng(config.shared_seed, "twister");
[first_G, first_index_G] = G_Gen(config.T, config.L, config.S);
rng(config.shared_seed, "twister");
[second_G, second_index_G] = G_Gen(config.T, config.L, config.S);

verifyEqual(testCase, first_G, second_G);
verifyEqual(testCase, first_index_G, second_index_G);
verifySize(testCase, first_G, [config.T, config.L]);
verifySize(testCase, first_index_G, [config.T, 1]);
verifyEqual(testCase, sum(first_G, 2), ones(config.T, 1));
verifyTrue(testCase, all(first_G(:) == 0 | first_G(:) == 1));
verifyTrue(testCase, all(sum(first_G, 1) >= config.S));
verifyEqual(testCase, first_index_G, first_G * (1:config.L)');
verifyError(testCase, @() G_Gen(3, 4, 1), ...
    "hierarchical:InsufficientLutAssignments");

clear cleanup
end
