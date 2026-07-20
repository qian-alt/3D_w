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

function testKeyStreamMatchesIndependentSha3Oracles(testCase)
% Independent oracle generated with Python hashlib.sha3_256 and the
% specified 53-bit mapping; it does not duplicate the MATLAB algorithm.
key = uint8(0:31)';
expected = struct( ...
    "master", [-0.21069612913170499; -0.76907417700083702; ...
        -0.59724971244839276; -1.5020149951994444; ...
        0.22036145046525171; -1.0280130778116507; ...
        0.39113270056089294; 1.4649303435233916; ...
        -2.0462391874439469; -0.16783496021633579], ...
    "trans", [0.082752563593024478; 1.1595364536563948; ...
        1.2599784793446713; -1.2881401860719535; ...
        0.83421330711533781; -0.63203765156395553; ...
        -0.29851823561677987; 0.40370042268137996; ...
        1.3908780298014725; 0.62439962957662964], ...
    "suff", [-0.62191864942940822; -0.73115963058446065; ...
        1.9645024287703834; -1.3230131709079949; ...
        0.30993270721290944; 1.0955247777697799; ...
        0.65542417607058068; 0.25361973281036482; ...
        -1.2114236208267772; -0.51327040995369377]);

for level = ["master", "trans", "suff"]
    actual = Key_Stream_Gen(key, level, 10);
    verifyEqual(testCase, actual, expected.(level), "AbsTol", 1e-13);
end
end

function testKeyStreamUniformEndpointsStayInOpenInterval(testCase)
lower = Key_Stream_Uniform(0);
upper = Key_Stream_Uniform(2^53 - 1);

verifyEqual(testCase, lower, 2^-54);
verifyEqual(testCase, upper, 1 - eps(1) / 2);
verifyGreaterThan(testCase, lower, 0);
verifyLessThan(testCase, lower, 1);
verifyGreaterThan(testCase, upper, 0);
verifyLessThan(testCase, upper, 1);
end

function testKeyStreamIsDeterministicAndPreservesGlobalRng(testCase)
key = uint8(0:31)';
rng(20260720, "twister");
state_before = rng;
cleanup = onCleanup(@() rng(state_before));

first = Key_Stream_Gen(key, "master", 9);
second = Key_Stream_Gen(key', 'master', uint8(9));

verifyEqual(testCase, rng, state_before);
verifyEqual(testCase, first, second);
verifyClass(testCase, first, "double");
verifySize(testCase, first, [9, 1]);
verifyTrue(testCase, all(isfinite(first)));
end

function testKeyStreamSeparatesKeysAndDomains(testCase)
key = uint8(0:31)';
changed_key = key;
changed_key(end) = bitxor(changed_key(end), uint8(1));

baseline = Key_Stream_Gen(key, "master", 10);
verifyNotEqual(testCase, baseline, Key_Stream_Gen(changed_key, "master", 10));
verifyNotEqual(testCase, baseline, Key_Stream_Gen(key, "trans", 10));
verifyNotEqual(testCase, baseline, Key_Stream_Gen(key, "suff", 10));
end

function testKeyStreamAcceptsOddEvenAndMultipleCounters(testCase)
key = uint8(0:31)';

for T = [1, 2, 7, 8, 9, 10]
    actual = Key_Stream_Gen(key, "master", T);
    verifySize(testCase, actual, [T, 1]);
    verifyTrue(testCase, all(isfinite(actual)));
end
end

function testKeyStreamRejectsInvalidInputs(testCase)
valid_key = uint8(0:31)';
invalid_keys = {uint8(0:30)', uint8(zeros(32, 2)), double(valid_key), ...
    uint8.empty(0, 1)};
for index = 1:numel(invalid_keys)
    verifyError(testCase, @() Key_Stream_Gen(invalid_keys{index}, "master", 1), ...
        "hierarchical:InvalidKeyStreamInput");
end

invalid_levels = {"MASTER", "other", ["master", "trans"], 1};
for index = 1:numel(invalid_levels)
    verifyError(testCase, @() Key_Stream_Gen(valid_key, invalid_levels{index}, 1), ...
        "hierarchical:InvalidKeyStreamInput");
end

invalid_counts = {0, -1, 1.5, Inf, NaN, "1"};
for index = 1:numel(invalid_counts)
    verifyError(testCase, @() Key_Stream_Gen(valid_key, "master", invalid_counts{index}), ...
        "hierarchical:InvalidKeyStreamInput");
end
end

function testKeyedLayerLutsUseCorrespondingKeyStreams(testCase)
sigma = struct("master", 0.5, "trans", 1.0, "suff", 2.0);
key_ring = keyed_test_ring();
rng(20260720, "twister");
state_before = rng;
cleanup = onCleanup(@() rng(state_before));

layers = generate_layer_luts(10, sigma, key_ring);

verifyEqual(testCase, rng, state_before);
verifyEqual(testCase, layers.master, sigma.master * ...
    Key_Stream_Gen(key_ring.K_master, "master", 10));
verifyEqual(testCase, layers.trans, sigma.trans * ...
    Key_Stream_Gen(key_ring.K_trans, "trans", 10));
verifyEqual(testCase, layers.suff, sigma.suff * ...
    Key_Stream_Gen(key_ring.K_suff, "suff", 10));
verifyClass(testCase, layers.master, "double");
verifySize(testCase, layers.suff, [10, 1]);
verifyTrue(testCase, all(isfinite([layers.master; layers.trans; layers.suff])));
end

function testKeyedLayerLutsRejectMalformedKeyRing(testCase)
sigma = struct("master", 0.5, "trans", 1.0, "suff", 2.0);
invalid_rings = {struct(), struct("K_master", uint8(0:31)'), ...
    struct("K_master", uint8(0:31)', "K_trans", uint8(0:31)', ...
        "K_suff", uint8(0:30)'), ...
    struct("K_master", double(0:31)', "K_trans", uint8(0:31)', ...
        "K_suff", uint8(0:31)')};

for index = 1:numel(invalid_rings)
    verifyError(testCase, @() generate_layer_luts(10, sigma, invalid_rings{index}), ...
        "hierarchical:InvalidKeyRing");
end
end

function testKeyedElutSignatureMatchesKeyedLayers(testCase)
sigma = struct("master", 0.5, "trans", 1.0, "suff", 2.0);
key_ring = keyed_test_ring();
[master, trans, suff] = ELUT_3L_Gen( ...
    sigma.master, sigma.trans, sigma.suff, 9, key_ring);
layers = generate_layer_luts(9, sigma, key_ring);

verifyEqual(testCase, master, layers.master);
verifyEqual(testCase, trans, layers.trans);
verifyEqual(testCase, suff, layers.suff);
verifyError(testCase, @() ELUT_3L_Gen(1, 2, 3, 4), ...
    "hierarchical:InvalidElutInput");
verifyError(testCase, @() ELUT_3L_Gen(1, 2, 3), ...
    "hierarchical:InvalidElutInput");
verifyError(testCase, @() ELUT_3L_Gen(0.5, 1.0, 2.0, 9, struct()), ...
    "hierarchical:InvalidKeyRing");
end

function key_ring = keyed_test_ring()
key_ring = struct( ...
    "K_master", uint8(0:31)', ...
    "K_trans", uint8(32:63)', ...
    "K_suff", uint8(64:95)');
end
