function tests = test_composite_algebra
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
end

function testCompositeDefinitionsAreFinite(testCase)
layers = struct("master", (1:6)', "trans", (11:16)', ...
    "suff", (21:26)');
WLUT = (31:36)';

sufficient = build_composite_dlut(layers, WLUT, "sufficient");
transparent = build_composite_dlut(layers, WLUT, "transparent");
master = build_composite_dlut(layers, WLUT, "master");

verifyEqual(testCase, sufficient, -layers.suff + WLUT);
verifyEqual(testCase, transparent, -(layers.suff + layers.trans) + WLUT);
verifyEqual(testCase, master, ...
    -(layers.suff + layers.trans + layers.master) + WLUT);
verifyTrue(testCase, all(isfinite([sufficient; transparent; master])));
end

function testCompositeRejectsInvalidAccessLevel(testCase)
[layers, WLUT] = valid_luts();

verifyError(testCase, @() build_composite_dlut(layers, WLUT, "guest"), ...
    "hierarchical:InvalidAccessLevel");
verifyError(testCase, ...
    @() build_composite_dlut(layers, WLUT, ["master", "sufficient"]), ...
    "hierarchical:InvalidAccessLevel");
end

function testCompositeRejectsMismatchedLutSizes(testCase)
[layers, WLUT] = valid_luts();
layers.trans = layers.trans(1:end-1);

verifyError(testCase, ...
    @() build_composite_dlut(layers, WLUT, "transparent"), ...
    "hierarchical:LutSizeMismatch");
end

function testCompositeRejectsMalformedAndNonfiniteInputs(testCase)
[layers, WLUT] = valid_luts();

verifyError(testCase, ...
    @() build_composite_dlut(struct(), WLUT, "master"), ...
    "hierarchical:InvalidCompositeLut");
verifyError(testCase, ...
    @() build_composite_dlut(repmat(layers, 1, 2), WLUT, "master"), ...
    "hierarchical:InvalidCompositeLut");

missing = rmfield(layers, "trans");
verifyError(testCase, ...
    @() build_composite_dlut(missing, WLUT, "master"), ...
    "hierarchical:InvalidCompositeLut");

nonnumeric = layers;
nonnumeric.suff = {1; 2; 3; 4};
verifyError(testCase, ...
    @() build_composite_dlut(nonnumeric, WLUT, "master"), ...
    "hierarchical:InvalidCompositeLut");

nonfinite = layers;
nonfinite.master(2) = NaN;
verifyError(testCase, ...
    @() build_composite_dlut(nonfinite, WLUT, "master"), ...
    "hierarchical:InvalidCompositeLut");
verifyError(testCase, ...
    @() build_composite_dlut(layers, [WLUT(1:3); Inf], "master"), ...
    "hierarchical:InvalidCompositeLut");
verifyError(testCase, ...
    @() build_composite_dlut(layers, WLUT.', "master"), ...
    "hierarchical:InvalidCompositeLut");
verifyError(testCase, ...
    @() build_composite_dlut(layers, complex(WLUT, 1), "master"), ...
    "hierarchical:InvalidCompositeLut");

overflow_layers = struct("master", zeros(2, 1), ...
    "trans", zeros(2, 1), "suff", -realmax("double") * ones(2, 1));
verifyError(testCase, @() build_composite_dlut(overflow_layers, ...
    realmax("double") * ones(2, 1), "sufficient"), ...
    "hierarchical:InvalidCompositeLut");
end

function testProjectionMatchesExplicitLoop(testCase)
rng_cleanup = preserve_rng();
rng(17);
r_in = randn(7, 1);
lut = randn(20, 1);
SKm = randperm(20, 12)';
SD_w = randn(7, 4);
S = 3;

expected = r_in;
md = size(SD_w, 2);
for i = 1:md
    pad = 0;
    for j = 1:S
        pad = pad + lut(SKm((i - 1) * S + j));
    end
    expected = expected + pad * SD_w(:, i);
end

actual = apply_lut_projection(r_in, lut, SKm, SD_w, S);
verifyEqual(testCase, actual, expected, "AbsTol", 1e-12);
verifyTrue(testCase, all(isfinite(actual)));
clear rng_cleanup
end

function testProjectionValidatesDimensions(testCase)
[r_in, lut, SKm, SD_w, S] = valid_projection_inputs();

verifyError(testCase, ...
    @() apply_lut_projection(r_in, lut, SKm, SD_w(1:end-1, :), S), ...
    "hierarchical:ProjectionRowMismatch");
verifyError(testCase, ...
    @() apply_lut_projection(r_in, lut, SKm(1:end-1), SD_w, S), ...
    "hierarchical:SkmLengthMismatch");
end

function testProjectionRejectsInvalidSkmIndices(testCase)
[r_in, lut, SKm, SD_w, S] = valid_projection_inputs();
invalid_indices = {replace_first(SKm, 0), ...
    replace_first(SKm, numel(lut) + 1), ...
    replace_first(SKm, 1.5), replace_first(SKm, NaN)};

for index = 1:numel(invalid_indices)
    bad_skm = invalid_indices{index};
    verifyError(testCase, ...
        @() apply_lut_projection(r_in, lut, bad_skm, SD_w, S), ...
        "hierarchical:InvalidSkmIndex");
end
end

function testProjectionRejectsMalformedInputs(testCase)
[r_in, lut, SKm, SD_w, S] = valid_projection_inputs();

verifyError(testCase, ...
    @() apply_lut_projection(reshape(1:4, 2, 2), lut, SKm, SD_w, S), ...
    "hierarchical:InvalidProjectionInput");
verifyError(testCase, ...
    @() apply_lut_projection(replace_first(r_in, Inf), lut, SKm, SD_w, S), ...
    "hierarchical:InvalidProjectionInput");
verifyError(testCase, ...
    @() apply_lut_projection(r_in, complex(lut, 1), SKm, SD_w, S), ...
    "hierarchical:InvalidProjectionInput");

bad_sd = SD_w;
bad_sd(1, 1) = NaN;
verifyError(testCase, ...
    @() apply_lut_projection(r_in, lut, SKm, bad_sd, S), ...
    "hierarchical:InvalidProjectionInput");
verifyError(testCase, ...
    @() apply_lut_projection(r_in, lut, "bad", SD_w, S), ...
    "hierarchical:InvalidProjectionInput");

invalid_s = {0, -1, 1.5, NaN, [1, 2]};
for index = 1:numel(invalid_s)
    bad_s = invalid_s{index};
    verifyError(testCase, ...
        @() apply_lut_projection(r_in, lut, SKm, SD_w, bad_s), ...
        "hierarchical:InvalidProjectionInput");
end
end

function testProjectedCancellation(testCase)
rng_cleanup = preserve_rng();
rng(7);
r = randn(8, 1);
SD_w = randn(8, 4);
S = 2;
SKm = (1:8)';
layers = struct("master", randn(8, 1), ...
    "trans", randn(8, 1), "suff", randn(8, 1));
W = randn(8, 1);

encrypted = apply_lut_projection(r, ...
    layers.master + layers.trans + layers.suff, SKm, SD_w, S);
actual_suff = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers, W, "sufficient"), SKm, SD_w, S);
actual_trans = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers, W, "transparent"), SKm, SD_w, S);
actual_master = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers, W, "master"), SKm, SD_w, S);

expected_suff = apply_lut_projection(r, ...
    layers.master + layers.trans + W, SKm, SD_w, S);
expected_trans = apply_lut_projection(r, layers.master + W, SKm, SD_w, S);
expected_master = apply_lut_projection(r, W, SKm, SD_w, S);

verifyEqual(testCase, actual_suff, expected_suff, "AbsTol", 1e-10);
verifyEqual(testCase, actual_trans, expected_trans, "AbsTol", 1e-10);
verifyEqual(testCase, actual_master, expected_master, "AbsTol", 1e-10);
clear rng_cleanup
end

function testClientPackageContainsOnlyClientFields(testCase)
[layers, WLUT] = valid_luts();
[shared, config] = valid_package_inputs();

package = build_client_package("transparent", layers, WLUT, shared, config);

verifyEqual(testCase, package.access_level, "transparent");
verifyTrue(testCase, isStringScalar(package.access_level));
verifyEqual(testCase, package.composite_DLUT, ...
    -(layers.suff + layers.trans) + WLUT);
verifyEqual(testCase, sort(string(fieldnames(package))), ...
    sort(["access_level"; "composite_DLUT"; "projection"; "parameters"]));

projection_fields = ["key_skm"; "index_G"; "SD_w"; "index_th"; ...
    "repeat_t"; "num_vertices"];
parameter_fields = ["L"; "T"; "S"; "md"; "len_skm"; ...
    "num_vertex_w"; "Delta"];
verifyEqual(testCase, sort(string(fieldnames(package.projection))), ...
    sort(projection_fields));
verifyEqual(testCase, sort(string(fieldnames(package.parameters))), ...
    sort(parameter_fields));

for name = projection_fields'
    if name ~= "key_skm"
        verifyEqual(testCase, package.projection.(name), shared.(name));
    end
end
for name = parameter_fields'
    verifyEqual(testCase, package.parameters.(name), config.(name));
end

expected_keys = shared.key_skm(1:shared.repeat_t + 1);
terminal_secrets = shared.key_skm(shared.repeat_t + 2:end);
verifyEqual(testCase, package.projection.key_skm, expected_keys);
verifyFalse(testCase, ...
    any(ismember(package.projection.key_skm, terminal_secrets)));

owner_fields = ["G", "A", "index_sd", "delta"];
verifyFalse(testCase, any(isfield(package, owner_fields)));
verifyFalse(testCase, any(isfield(package.projection, owner_fields)));
verifyFalse(testCase, any(isfield(package.parameters, owner_fields)));
verifyFalse(testCase, any(isfield(package, ["master", "trans", "suff"])));
verifyFalse(testCase, any(contains(string(fieldnames(package)), "ELUT")));
end

function testClientPackageValidatesRequiredFields(testCase)
[layers, WLUT] = valid_luts();
[shared, config] = valid_package_inputs();
shared_fields = ["key_skm", "index_G", "SD_w", "index_th", ...
    "repeat_t", "num_vertices"];
config_fields = ["L", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "Delta"];

for name = shared_fields
    missing = rmfield(shared, name);
    verifyError(testCase, @() build_client_package( ...
        "master", layers, WLUT, missing, config), ...
        "hierarchical:MissingSharedField");
end
for name = config_fields
    missing = rmfield(config, name);
    verifyError(testCase, @() build_client_package( ...
        "master", layers, WLUT, shared, missing), ...
        "hierarchical:MissingConfigField");
end

verifyError(testCase, @() build_client_package( ...
    "master", layers, WLUT, "bad", config), ...
    "hierarchical:InvalidShared");
verifyError(testCase, @() build_client_package( ...
    "master", layers, WLUT, shared, repmat(config, 1, 2)), ...
    "hierarchical:InvalidConfig");
end

function testClientPackageRejectsInconsistentMaterial(testCase)
[layers, WLUT] = valid_luts();
[shared, config] = valid_package_inputs();

bad_config = config;
bad_config.T = config.T + 1;
verify_invalid_material(testCase, layers, WLUT, shared, bad_config);

bad_shared = shared;
bad_shared.index_G = shared.index_G(1:end-1);
verify_invalid_material(testCase, layers, WLUT, bad_shared, config);

bad_config = config;
bad_config.md = config.md + 1;
verify_invalid_material(testCase, layers, WLUT, shared, bad_config);

bad_shared = shared;
bad_shared.SD_w = shared.SD_w(1:end-1, :);
verify_invalid_material(testCase, layers, WLUT, bad_shared, config);

bad_shared = shared;
bad_shared.repeat_t = shared.repeat_t + 1;
verify_invalid_material(testCase, layers, WLUT, bad_shared, config);

bad_shared = shared;
bad_shared.index_th = [1, 1, 3, 4];
verify_invalid_material(testCase, layers, WLUT, bad_shared, config);

bad_shared = shared;
bad_shared.key_skm = shared.key_skm(1:shared.repeat_t);
verify_invalid_material(testCase, layers, WLUT, bad_shared, config);

bad_config = config;
bad_config.L = 0;
verify_invalid_material(testCase, layers, WLUT, shared, bad_config);

bad_config = config;
bad_config.S = 1.5;
verify_invalid_material(testCase, layers, WLUT, shared, bad_config);

bad_config = config;
bad_config.md = [config.md, config.md];
verify_invalid_material(testCase, layers, WLUT, shared, bad_config);
end

function [layers, WLUT] = valid_luts()
layers = struct("master", (1:4)', "trans", (5:8)', "suff", (9:12)');
WLUT = (13:16)';
end

function [r_in, lut, SKm, SD_w, S] = valid_projection_inputs()
r_in = (1:4)';
lut = (1:8)' / 10;
SKm = [1; 3; 5; 7];
SD_w = reshape(1:8, 4, 2) / 10;
S = 2;
end

function changed = replace_first(values, replacement)
changed = values;
changed(1) = replacement;
end

function cleanup = preserve_rng()
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
end

function verify_invalid_material(testCase, layers, WLUT, shared, config)
verifyError(testCase, @() build_client_package( ...
    "master", layers, WLUT, shared, config), ...
    "hierarchical:InvalidClientMaterial");
end

function [shared, config] = valid_package_inputs()
shared = struct("key_skm", [101; 102; 900001; 900002], ...
    "index_G", (1:4)', ...
    "SD_w", eye(4, 2), "index_th", [4, 3, 2, 1], ...
    "repeat_t", 1, "num_vertices", 4, "G", eye(4), ...
    "A", eye(2), "index_sd", [1, 2], "delta", zeros(2, 1));
config = struct("L", 2, "T", 4, "S", 2, "md", 2, ...
    "len_skm", 2, "num_vertex_w", 4, "Delta", 1);
end
