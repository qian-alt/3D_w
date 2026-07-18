function tests = test_layer_luts
tests = functiontests(localfunctions);
end

function setupOnce(~)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
addpath(repo_dir, fullfile(repo_dir, "hierarchical"));
end

function testDefaultsAndDeterminism(testCase)
config = default_hierarchical_config();
verifyWarningFree(testCase, @() validate_hierarchical_config(config));

before = rng;
first = generate_layer_luts(config.T, config.sigma, config.layer_seeds);
after = rng;
second = generate_layer_luts(config.T, config.sigma, config.layer_seeds);

verifyEqual(testCase, before, after);
verifyEqual(testCase, first, second);
verifySize(testCase, first.master, [config.T, 1]);
verifySize(testCase, first.trans, [config.T, 1]);
verifySize(testCase, first.suff, [config.T, 1]);
verifyNotEqual(testCase, first.master, first.trans);
verifyNotEqual(testCase, first.master, first.suff);
verifyNotEqual(testCase, first.trans, first.suff);
verifyTrue(testCase, all(isfinite([first.master; first.trans; first.suff])));
end

function testInvalidSigmaOrder(testCase)
config = default_hierarchical_config();
config.sigma.trans = 100;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidSigmaOrder");
verifyError(testCase, ...
    @() generate_layer_luts(config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidSigmaOrder");
end

function testInsufficientAssignments(testCase)
config = default_hierarchical_config();
config.T = config.L * config.S - 1;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InsufficientLutAssignments");
end

function testNonnumericCount(testCase)
config = default_hierarchical_config();
config.L = "bad";

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
end

function testNonscalarSeed(testCase)
config = default_hierarchical_config();
config.shared_seed = [1, 2];

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
end
