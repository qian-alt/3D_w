function tests = test_mesh_and_groups
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
testCase.TestData.repo_dir = repo_dir;
testCase.TestData.mesh_path = fullfile(repo_dir, "jixie.stl");
end

function testJixiePreprocessingRoundTrip(testCase)
source = stlread(testCase.TestData.mesh_path);
state = preprocess_mesh(testCase.TestData.mesh_path);
points = spherical_to_points(state.r, state.theta, state.phi);

verifyEqual(testCase, state.mesh_path, string(testCase.TestData.mesh_path));
verifyEqual(testCase, state.points_original, source.Points);
verifyEqual(testCase, state.connectivity, source.ConnectivityList);
verifyEqual(testCase, points, state.points, "AbsTol", 1e-9);
verifySize(testCase, state.points, [8614, 3]);
verifyEqual(testCase, mean(state.r), 1000, "AbsTol", 1e-10);
verifyTrue(testCase, all(isfinite(state.points), "all"));
verifyTrue(testCase, all(isfinite([state.r; state.theta; state.phi])));
end

function testJixiePreprocessingMatchesOriginalMainSamples(testCase)
state = preprocess_mesh(testCase.TestData.mesh_path);
vertex_index = [1, 100, 1000, 8614];
face_index = [1, 100, 1000, size(state.connectivity, 1)];
expected_r = [1075.64843056175; 1078.6660233037; ...
    1071.75471917534; 1036.64754741935];
expected_theta = [0.836033092570897; 0.836637925786197; ...
    1.28141656924842; 0.800401546911273];
expected_phi = [0.761148007564602; 0.759069346434256; ...
    0.995148283860331; 0.821141906022179];
expected_points = [ ...
    577.874401718077, 550.505644629608, 721.127074266293; ...
    580.959032459890, 551.145178533530, 722.665887262112; ...
    559.181404252980, 861.649665445559, 305.833597320219; ...
    506.907054389946, 544.504449612729, 721.940634770060];
expected_connectivity = [1, 2, 3; 108, 89, 107; ...
    685, 686, 683; 8558, 8561, 8559];

verifyEqual(testCase, state.r(vertex_index), expected_r, ...
    "AbsTol", 1e-9);
verifyEqual(testCase, state.theta(vertex_index), expected_theta, ...
    "AbsTol", 1e-9);
verifyEqual(testCase, state.phi(vertex_index), expected_phi, ...
    "AbsTol", 1e-9);
verifyEqual(testCase, state.points(vertex_index, :), expected_points, ...
    "AbsTol", 1e-9);
verifyEqual(testCase, state.connectivity(face_index, :), ...
    expected_connectivity);
end

function testMissingAndUnreadableMeshErrorsAreNamed(testCase)
missing_path = fullfile(testCase.TestData.repo_dir, "missing-task3.stl");
verifyError(testCase, @() preprocess_mesh(missing_path), ...
    "hierarchical:MissingMesh");

unreadable_path = [tempname '.stl'];
file_id = fopen(unreadable_path, "w");
testCase.assertGreaterThanOrEqual(file_id, 0);
fprintf(file_id, "this is not an STL file");
fclose(file_id);
cleanup = onCleanup(@() delete_if_present(unreadable_path));
verifyError(testCase, @() preprocess_mesh(unreadable_path), ...
    "hierarchical:UnreadableMesh");
clear cleanup
end

function testSphericalConversionNormalizesVectorsAndValidatesInputs(testCase)
r = [1, 2];
theta = [pi / 2, 0];
phi = [0, pi / 3];
expected = [1, 0, 0; 0, 0, 2];

verifyEqual(testCase, spherical_to_points(r, theta, phi), ...
    expected, "AbsTol", 1e-14);
verifyError(testCase, ...
    @() spherical_to_points(r, theta(:), phi), ...
    "hierarchical:SphericalSizeMismatch");

invalid_inputs = {{1, 2}, [1, NaN], complex(r, 1)};
for index = 1:numel(invalid_inputs)
    invalid = invalid_inputs{index};
    verifyError(testCase, ...
        @() spherical_to_points(invalid, theta, phi), ...
        "hierarchical:InvalidSphericalInput");
end
matrix = [1, 2; 3, 4];
verifyError(testCase, ...
    @() spherical_to_points(matrix, matrix, matrix), ...
    "hierarchical:InvalidSphericalInput");
end

function testSharedMaterialIsExactAndRestoresCallerRng(testCase)
config = small_config();
rng_cleanup = preserve_rng(); %#ok<NASGU>
rng(7123, "twister");
before = rng;
first = generate_shared_material(40, config);
after = rng;
second = generate_shared_material(40, config);

verifyEqual(testCase, after, before);
verifyEqual(testCase, rng, before);
verifyEqual(testCase, first, second);
verifyEqual(testCase, first.repeat_t, 2);
verifyEqual(testCase, first.num_vertices, 40);
verifySize(testCase, first.G, [64, 4]);
verifySize(testCase, first.index_G, [64, 1]);
verifySize(testCase, first.SD_w, [16, 8]);
verifySize(testCase, first.A, [16, 4]);
verifySize(testCase, first.index_sd, [1, 4]);
verifySize(testCase, first.delta, [4, 2]);
verifySize(testCase, first.key_skm, [5, 1]);
verifyGreaterThanOrEqual(testCase, sum(first.G, 1), ...
    config.S * ones(1, config.L));
verifyEqual(testCase, first.index_G, first.G * (1:config.L)');
verifyEqual(testCase, sort(first.index_th(:)), (1:40)');
clear rng_cleanup
end

function testSharedMaterialRejectsInvalidConfigurations(testCase)
config = small_config();
verifyError(testCase, @() generate_shared_material(15, config), ...
    "hierarchical:MeshTooSmall");

bad = config;
bad.len_skm = bad.L - 1;
verifyError(testCase, @() generate_shared_material(40, bad), ...
    "hierarchical:InvalidDimensions");

bad = config;
bad.T = bad.L * bad.S - 1;
verifyError(testCase, @() generate_shared_material(40, bad), ...
    "hierarchical:InsufficientLutAssignments");

bad = rmfield(config, "shared_seed");
verifyError(testCase, @() generate_shared_material(40, bad), ...
    "hierarchical:MissingConfigField");

bad = config;
bad.shared_seed = 1.5;
verifyError(testCase, @() generate_shared_material(40, bad), ...
    "hierarchical:InvalidSharedConfig");
bad.shared_seed = 2^40;
verifyError(testCase, @() generate_shared_material(40, bad), ...
    "hierarchical:InvalidSharedConfig");
verifyError(testCase, @() generate_shared_material(40.5, config), ...
    "hierarchical:InvalidSharedConfig");
end

function testIntegerCountsDoNotSaturateAssignmentProduct(testCase)
config = struct("L", uint8(16), "Delta", 1, ...
    "T", uint8(255), "S", uint8(16), "md", uint8(16), ...
    "len_skm", uint8(16), "num_vertex_w", uint8(17), ...
    "shared_seed", uint8(99));
original_config = config;

verifyError(testCase, ...
    @() generate_shared_material(uint8(16), config), ...
    "hierarchical:InsufficientLutAssignments");
verifyEqual(testCase, config, original_config);
end

function testGroupedProjectionNormalizesIntegerConfig(testCase)
config = struct("L", uint8(1), "Delta", 1, ...
    "T", uint8(16), "S", uint8(16), "md", uint8(16), ...
    "len_skm", uint8(1), "num_vertex_w", uint8(17), ...
    "shared_seed", uint8(99));
original_config = config;
shared = generate_shared_material(34, config);
r = 900 + (1:34)';
lut = linspace(-1, 1, 16)';
double_config = config;
dimension_fields = ["L", "T", "S", "md", "len_skm", ...
    "num_vertex_w", "Delta"];
for name = dimension_fields
    double_config.(name) = double(double_config.(name));
end

expected = apply_grouped_lut( ...
    r, lut, shared, double_config, false);
actual = apply_grouped_lut(r, lut, shared, config, false);
restored = apply_grouped_lut( ...
    actual, -lut, shared, config, false);

verifySize(testCase, actual, [34, 1]);
verifyTrue(testCase, all(isfinite(actual)));
verifyEqual(testCase, actual, expected, "AbsTol", 1e-10);
verifyEqual(testCase, restored, r, "AbsTol", 1e-10);
verifyEqual(testCase, config, original_config);
end

function testGroupedApplicationIsFiniteAndRestoresCallerRng(testCase)
[shared, config, r, lut] = grouped_inputs();
rng_cleanup = preserve_rng(); %#ok<NASGU>
rng(8123, "twister");
before = rng;
encrypted = apply_grouped_lut(r, lut, shared, config, true);
after = rng;

verifyEqual(testCase, after, before);
verifySize(testCase, encrypted, size(r));
verifyTrue(testCase, all(isfinite(encrypted)));
clear rng_cleanup
end

function testGroupedProjectionCancelsWithNegativeLut(testCase)
[shared, config, r, lut] = grouped_inputs();
projected = apply_grouped_lut(r, lut, shared, config, false);
restored = apply_grouped_lut(projected, -lut, shared, config, false);

verifyEqual(testCase, restored, r, "AbsTol", 1e-10);
end

function testGroupedProjectionMatchesIndependentBaselineLoop(testCase)
[shared, config, r, lut] = grouped_inputs();
rng_cleanup = preserve_rng(); %#ok<NASGU>
actual = apply_grouped_lut(r, lut, shared, config, false);
expected = r;
covered = false(size(r));

verifyEqual(testCase, shared.repeat_t, 2);
for group = 1:shared.repeat_t
    first = (group - 1) * config.num_vertex_w + 1;
    last = group * config.num_vertex_w;
    vertex_index = shared.index_th(first:last);
    SKm = SKm_Gen(shared.index_G, config.md, config.len_skm, ...
        config.S, config.T, config.L, shared.key_skm(group));
    expected_group = original_loop_projection( ...
        r(vertex_index), lut, SKm, shared.SD_w, config.S);
    expected(vertex_index) = expected_group;
    covered(vertex_index) = true;
    verifyEqual(testCase, actual(vertex_index), expected_group, ...
        "AbsTol", 1e-10);
end

remainder_first = shared.repeat_t * config.num_vertex_w + 1;
vertex_index = shared.index_th(remainder_first:end);
verifyEqual(testCase, numel(vertex_index), 8);
SKm = SKm_Gen(shared.index_G, config.md, config.len_skm, ...
    config.S, config.T, config.L, ...
    shared.key_skm(shared.repeat_t + 1));
expected_remainder = original_loop_projection( ...
    r(vertex_index), lut, SKm, ...
    shared.SD_w(1:numel(vertex_index), :), config.S);
expected(vertex_index) = expected_remainder;
covered(vertex_index) = true;
verifyEqual(testCase, actual(vertex_index), expected_remainder, ...
    "AbsTol", 1e-10);
verifyTrue(testCase, all(covered));
verifyEqual(testCase, actual, expected, "AbsTol", 1e-10);
end

function testClientProjectionMaterialWorksWithoutOwnerFields(testCase)
[shared, config, r, lut] = grouped_inputs();
client = rmfield(shared, {'G', 'A', 'index_sd', 'delta'});
client.key_skm = client.key_skm(1:client.repeat_t + 1);

actual = apply_grouped_lut(r, lut, client, config, false);
expected = apply_grouped_lut(r, lut, shared, config, false);

verifyEqual(testCase, actual, expected, "AbsTol", 1e-12);
verifyTrue(testCase, all(isfinite(actual)));
end

function testOwnerPassAddsOnlyFullGroupZeroMessageCorrection(testCase)
[shared, config, r, ~] = grouped_inputs();
zero_lut = zeros(config.T, 1);
without_correction = apply_grouped_lut( ...
    r, zero_lut, shared, config, false);
with_correction = apply_grouped_lut( ...
    r, zero_lut, shared, config, true);
expected = r;

for group = 1:shared.repeat_t
    first = (group - 1) * config.num_vertex_w + 1;
    last = group * config.num_vertex_w;
    vertex_index = shared.index_th(first:last);
    r_group = r(vertex_index);
    expected(vertex_index) = r_group + water_embed_c( ...
        r_group, shared.A, config.Delta, shared.delta(:, group));
end

verifyEqual(testCase, without_correction, r, "AbsTol", 1e-12);
verifyEqual(testCase, with_correction, expected, "AbsTol", 1e-12);
verifyNotEqual(testCase, with_correction, without_correction);

missing_a = rmfield(shared, "A");
verifyError(testCase, @() apply_grouped_lut( ...
    r, zero_lut, missing_a, config, true), ...
    "hierarchical:InvalidGroupedMaterial");
missing_delta = rmfield(shared, "delta");
verifyError(testCase, @() apply_grouped_lut( ...
    r, zero_lut, missing_delta, config, true), ...
    "hierarchical:InvalidGroupedMaterial");

bad_a = shared;
bad_a.A = bad_a.A(1:end - 1, :);
verifyError(testCase, @() apply_grouped_lut( ...
    r, zero_lut, bad_a, config, true), ...
    "hierarchical:InvalidGroupedMaterial");
bad_delta = shared;
bad_delta.delta = bad_delta.delta(:, 1);
verifyError(testCase, @() apply_grouped_lut( ...
    r, zero_lut, bad_delta, config, true), ...
    "hierarchical:InvalidGroupedMaterial");
end

function testGroupedApplicationRejectsMalformedMaterial(testCase)
[shared, config, r, lut] = grouped_inputs();

verifyError(testCase, @() apply_grouped_lut( ...
    r(1:end - 1), lut, shared, config, false), ...
    "hierarchical:RadiusLengthMismatch");
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, shared, config, 1), ...
    "hierarchical:InvalidGroupedMaterial");
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut(1:end - 1), shared, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad = shared;
bad.index_th(1) = bad.index_th(2);
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, bad, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad = shared;
bad.SD_w = bad.SD_w(:, 1:end - 1);
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, bad, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad = shared;
bad.key_skm = bad.key_skm(1:bad.repeat_t);
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, bad, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad = shared;
bad.key_skm(1) = 2^40;
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, bad, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad = shared;
bad.index_G(:) = 1;
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, bad, config, false), ...
    "hierarchical:InvalidGroupedMaterial");

bad_config = rmfield(config, "md");
verifyError(testCase, @() apply_grouped_lut( ...
    r, lut, shared, bad_config, false), ...
    "hierarchical:InvalidGroupedMaterial");
end

function testGroupedErrorAfterRngMutationRestoresCallerState(testCase)
[shared, config, r, ~] = grouped_inputs();
explosive_lut = realmax("double") * ones(config.T, 1);
rng_cleanup = preserve_rng(); %#ok<NASGU>
rng(9274, "twister");
before = rng;

verifyError(testCase, @() apply_grouped_lut( ...
    r, explosive_lut, shared, config, false), ...
    "hierarchical:InvalidProjectionInput");
verifyEqual(testCase, rng, before);
end

function [shared, config, r, lut] = grouped_inputs()
config = small_config();
shared = generate_shared_material(40, config);
r = 900 + (1:40)';
lut = linspace(-1, 1, config.T)';
end

function config = small_config()
config = struct("L", 4, "Delta", 1, "T", 64, "S", 2, ...
    "md", 8, "len_skm", 4, "num_vertex_w", 16, ...
    "shared_seed", 99);
end

function projected = original_loop_projection(r_group, lut, SKm, SD_w, S)
projected = r_group;
md = size(SD_w, 2);
for dimension = 1:md
    pad = 0;
    for assignment = 1:S
        skm_index = (dimension - 1) * S + assignment;
        pad = pad + lut(SKm(skm_index));
    end
    projected = projected + pad * SD_w(:, dimension);
end
end

function cleanup = preserve_rng()
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
end

function delete_if_present(path)
if isfile(path)
    delete(path);
end
end
