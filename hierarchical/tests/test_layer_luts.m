function tests = test_layer_luts
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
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

function testMalformedSigmaFields(testCase)
field_names = ["master", "trans", "suff"];
invalid_values = {[0.5, 1], [], {"bad"}};

for index = 1:numel(field_names)
    config = default_hierarchical_config();
    config.sigma.(field_names(index)) = invalid_values{index};

    verifyError(testCase, @() validate_hierarchical_config(config), ...
        "hierarchical:InvalidSigmaOrder");
    verifyError(testCase, @() generate_layer_luts( ...
        config.T, config.sigma, config.layer_seeds), ...
        "hierarchical:InvalidSigmaOrder");
end
end

function testMissingSigmaField(testCase)
config = default_hierarchical_config();
config.sigma = rmfield(config.sigma, "suff");

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidSigmaOrder");
verifyError(testCase, @() generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidSigmaOrder");
end

function testNonfiniteSigmaFields(testCase)
field_names = ["master", "trans"];
invalid_values = {NaN, Inf};

for index = 1:numel(field_names)
    config = default_hierarchical_config();
    config.sigma.(field_names(index)) = invalid_values{index};

    verifyError(testCase, @() validate_hierarchical_config(config), ...
        "hierarchical:InvalidSigmaOrder");
    verifyError(testCase, @() generate_layer_luts( ...
        config.T, config.sigma, config.layer_seeds), ...
        "hierarchical:InvalidSigmaOrder");
end
end

function testDuplicateLayerSeeds(testCase)
config = default_hierarchical_config();
config.layer_seeds.suff = config.layer_seeds.master;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:DuplicateLayerSeeds");
verifyError(testCase, @() generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:DuplicateLayerSeeds");
end

function testOutOfRangeLayerSeed(testCase)
config = default_hierarchical_config();
config.layer_seeds.master = 2^40;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
verifyError(testCase, @() generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidIntegerParameter");
end

function testMalformedLayerSeed(testCase)
config = default_hierarchical_config();
config.layer_seeds.trans = [1102, 1103];

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
verifyError(testCase, @() generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidIntegerParameter");
end

function testMissingLayerSeedField(testCase)
config = default_hierarchical_config();
config.layer_seeds = rmfield(config.layer_seeds, "trans");

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
verifyError(testCase, @() generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidIntegerParameter");
end

function testInvalidGeneratorT(testCase)
config = default_hierarchical_config();

verifyError(testCase, @() generate_layer_luts( ...
    0, config.sigma, config.layer_seeds), ...
    "hierarchical:InvalidIntegerParameter");
end

function testSeedLocality(testCase)
config = default_hierarchical_config();
names = ["master", "trans", "suff"];
baseline = generate_layer_luts(config.T, config.sigma, config.layer_seeds);

for changed_index = 1:numel(names)
    changed_seeds = config.layer_seeds;
    changed_name = names(changed_index);
    changed_seeds.(changed_name) = changed_seeds.(changed_name) + 100;
    changed = generate_layer_luts(config.T, config.sigma, changed_seeds);

    for observed_index = 1:numel(names)
        observed_name = names(observed_index);
        if observed_index == changed_index
            verifyNotEqual(testCase, baseline.(observed_name), ...
                changed.(observed_name));
        else
            verifyEqual(testCase, baseline.(observed_name), ...
                changed.(observed_name));
        end
    end
end
end

function testInvalidOutputDir(testCase)
config = default_hierarchical_config();
config.output_dir = ["first", "second"];

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidOutputDir");
end

function testOutOfRangeSharedSeed(testCase)
config = default_hierarchical_config();
config.shared_seed = 2^40;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
end

function testOutOfRangeUserSeed(testCase)
config = default_hierarchical_config();
config.user_seed = 2^40;

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidIntegerParameter");
end

function testNonscalarConfig(testCase)
config = repmat(default_hierarchical_config(), 1, 2);

verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidConfig");
end
