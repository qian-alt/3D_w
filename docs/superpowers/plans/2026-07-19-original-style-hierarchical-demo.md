# Original-Style Hierarchical MATLAB Demo Implementation Plan

> Historical implementation plan. The current robust API requires an explicit
> owner configuration. Runnable teaching examples must use
> `demo_hierarchical_config()`; its published credentials provide no secrecy.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an original-paper-style MATLAB script and four focused `*_Gen.m` functions that expose every important three-level LUT intermediate in the workspace without changing the tested prototype results.

**Architecture:** Keep `run_hierarchical_trial.m` and all validated lower-level functions as the reference implementation. Add a teaching script that mirrors the original `main.m` execution order, directly calls the original projection/index/watermark functions, and leaves intermediate variables visible. Add focused generator functions only for genuinely new three-level materials.

**Tech Stack:** MATLAB R2023a or later, function-based MATLAB unit tests, existing `ELUT_Gen`, `SD_gen`, `SKm_Gen`, `water_embed_c`, `detection`, and current hierarchical test helpers.

---

## File Structure

- Create `hierarchical/ELUT_3L_Gen.m`: deterministic generation of three layer ELUTs.
- Create `hierarchical/G_Gen.m`: original-style one-hot watermark mapping generation.
- Create `hierarchical/WLUT_Gen.m`: deterministic user watermark and watermark LUT generation.
- Create `hierarchical/DLUT_3L_Gen.m`: three approved composite decryption LUT formulas.
- Create `hierarchical/main_hierarchical.m`: complete student-facing script with visible intermediate variables.
- Create `hierarchical/tests/test_original_style_demo.m`: generator and script-equivalence tests.
- Modify `hierarchical/README.md`: document the teaching entry point and distinguish it from the robust API.
- Do not modify any original root-level MATLAB source.

### Task 1: Three-Layer ELUT and Mapping Generators

**Files:**
- Create: `hierarchical/ELUT_3L_Gen.m`
- Create: `hierarchical/G_Gen.m`
- Test: `hierarchical/tests/test_original_style_demo.m`

- [ ] **Step 1: Write failing generator tests**

Create `hierarchical/tests/test_original_style_demo.m` with the initial content:

```matlab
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
before = rng;
[master, trans, suff] = ELUT_3L_Gen( ...
    config.sigma.master, config.sigma.trans, config.sigma.suff, ...
    config.T, config.layer_seeds.master, ...
    config.layer_seeds.trans, config.layer_seeds.suff);
after = rng;
reference = generate_layer_luts( ...
    config.T, config.sigma, config.layer_seeds);

verifyEqual(testCase, before, after);
verifyEqual(testCase, master, reference.master);
verifyEqual(testCase, trans, reference.trans);
verifyEqual(testCase, suff, reference.suff);
verifyError(testCase, @() ELUT_3L_Gen(1, 0.5, 2, 8, 1, 2, 3), ...
    "hierarchical:InvalidSigmaOrder");
verifyError(testCase, @() ELUT_3L_Gen(1, 2, 3, 8, 1, 1, 3), ...
    "hierarchical:DuplicateLayerSeeds");
end

function testMappingGeneratorMatchesOriginalRules(testCase)
config = default_hierarchical_config();
rng(config.shared_seed, "twister");
[first_G, first_index] = G_Gen(config.T, config.L, config.S);
rng(config.shared_seed, "twister");
[second_G, second_index] = G_Gen(config.T, config.L, config.S);

verifyEqual(testCase, first_G, second_G);
verifyEqual(testCase, first_index, second_index);
verifySize(testCase, first_G, [config.T, config.L]);
verifySize(testCase, first_index, [config.T, 1]);
verifyEqual(testCase, sum(first_G, 2), ones(config.T, 1));
verifyTrue(testCase, all(first_G == 0 | first_G == 1, "all"));
verifyGreaterThanOrEqual(testCase, sum(first_G, 1), ...
    config.S * ones(1, config.L));
verifyEqual(testCase, first_index, ...
    first_G * (1:config.L)');
verifyError(testCase, @() G_Gen(3, 4, 1), ...
    "hierarchical:InsufficientLutAssignments");
end
```

- [ ] **Step 2: Run the focused test to verify RED**

Run:

```powershell
matlab -batch "restoredefaultpath; addpath(pwd); addpath('hierarchical'); r=runtests('hierarchical/tests/test_original_style_demo.m'); assert(all([r.Passed]))"
```

Expected: failures naming undefined `ELUT_3L_Gen` and `G_Gen`.

- [ ] **Step 3: Implement `ELUT_3L_Gen.m`**

Create:

```matlab
function [ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
        sigma_master, sigma_trans, sigma_suff, T, ...
        seed_master, seed_trans, seed_suff)
%ELUT_3L_GEN Generate the master, transparent, and sufficient E-LUTs.
%   The three independent streams reproduce the tested layer generator
%   without changing MATLAB's global random state.

sigma = struct("master", sigma_master, ...
    "trans", sigma_trans, "suff", sigma_suff);
seeds = struct("master", seed_master, ...
    "trans", seed_trans, "suff", seed_suff);
layers = generate_layer_luts(T, sigma, seeds);

ELUT_master = layers.master;
ELUT_trans = layers.trans;
ELUT_suff = layers.suff;
end
```

- [ ] **Step 4: Implement `G_Gen.m`**

Create:

```matlab
function [G, index_G] = G_Gen(T, L, S)
%G_GEN Generate the one-hot LUT-to-watermark mapping used by SKm_Gen.
%   This function intentionally consumes the active random stream, matching
%   the inline loop in the original main.m. Seed the stream before calling.

valid_counts = isnumeric(T) && isreal(T) && isscalar(T) && ...
    isfinite(T) && T > 0 && T == floor(T) && T <= flintmax("double") && ...
    isnumeric(L) && isreal(L) && isscalar(L) && ...
    isfinite(L) && L > 0 && L == floor(L) && L <= flintmax("double") && ...
    isnumeric(S) && isreal(S) && isscalar(S) && ...
    isfinite(S) && S > 0 && S == floor(S) && S <= flintmax("double");
if ~valid_counts
    error("hierarchical:InvalidIntegerParameter", ...
        "T, L, and S must be finite positive integers.");
end
if T < L * S
    error("hierarchical:InsufficientLutAssignments", ...
        "T must be at least L*S.");
end

missing = 1;
index_G = zeros(T, 1);
while ~isempty(missing)
    G = zeros(T, L);
    for index = 1:T
        column = randi([1, L]);
        G(index, column) = 1;
        index_G(index) = column;
    end
    missing = find(sum(G, 1) < S, 1);
end
end
```

- [ ] **Step 5: Run focused tests and commit**

Run the command from Step 2. Expected: 2/2 tests pass.

Commit:

```powershell
git add hierarchical/ELUT_3L_Gen.m hierarchical/G_Gen.m hierarchical/tests/test_original_style_demo.m
git commit -m "feat: add original-style layer and mapping generators"
```

### Task 2: User Watermark and Composite DLUT Generators

**Files:**
- Create: `hierarchical/WLUT_Gen.m`
- Create: `hierarchical/DLUT_3L_Gen.m`
- Modify: `hierarchical/tests/test_original_style_demo.m`

- [ ] **Step 1: Add failing WLUT and DLUT tests**

Append these local test functions before the end of the test file:

```matlab
function testWatermarkLutGenerator(testCase)
config = default_hierarchical_config();
rng(config.shared_seed, "twister");
[G, ~] = G_Gen(config.T, config.L, config.S);
before = rng;
[first_w, first_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);
after = rng;
[second_w, second_WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);

verifyEqual(testCase, before, after);
verifyEqual(testCase, first_w, second_w);
verifyEqual(testCase, first_WLUT, second_WLUT);
verifyTrue(testCase, all(ismember(first_w, [-1, 1])));
verifyEqual(testCase, first_WLUT, ...
    config.Delta / (4 * config.S) * G * first_w);
end

function testThreeCompositeDlutDefinitions(testCase)
config = default_hierarchical_config();
[master, trans, suff] = ELUT_3L_Gen( ...
    config.sigma.master, config.sigma.trans, config.sigma.suff, ...
    config.T, config.layer_seeds.master, ...
    config.layer_seeds.trans, config.layer_seeds.suff);
rng(config.shared_seed, "twister");
[G, ~] = G_Gen(config.T, config.L, config.S);
[~, WLUT] = WLUT_Gen( ...
    config.L, config.Delta, config.S, G, config.user_seed);

[DLUT_suff, DLUT_trans, DLUT_master] = ...
    DLUT_3L_Gen(master, trans, suff, WLUT);
verifyEqual(testCase, DLUT_suff, -suff + WLUT);
verifyEqual(testCase, DLUT_trans, -(suff + trans) + WLUT);
verifyEqual(testCase, DLUT_master, ...
    -(suff + trans + master) + WLUT);
verifyError(testCase, @() DLUT_3L_Gen( ...
    master(1:end-1), trans, suff, WLUT), ...
    "hierarchical:LutSizeMismatch");
end
```

- [ ] **Step 2: Run focused test to verify RED**

Run the Task 1 focused command. Expected: undefined `WLUT_Gen` and
`DLUT_3L_Gen` failures while Task 1 tests remain green.

- [ ] **Step 3: Implement `WLUT_Gen.m`**

Create:

```matlab
function [w, WLUT] = WLUT_Gen(L, Delta, S, G, user_seed)
%WLUT_GEN Generate one user's binary watermark and watermark lookup table.
%   WLUT implements Delta/(4*S) * G * w, where w contains only -1 and +1.

valid_counts = isnumeric(L) && isreal(L) && isscalar(L) && ...
    isfinite(L) && L > 0 && L == floor(L) && L <= flintmax("double") && ...
    isnumeric(S) && isreal(S) && isscalar(S) && ...
    isfinite(S) && S > 0 && S == floor(S) && S <= flintmax("double") && ...
    isnumeric(user_seed) && isreal(user_seed) && isscalar(user_seed) && ...
    isfinite(user_seed) && user_seed > 0 && ...
    user_seed == floor(user_seed) && user_seed <= 2^32 - 1;
if ~valid_counts
    error("hierarchical:InvalidWatermarkInput", ...
        "L, S, and user_seed must be supported positive integers.");
end
if ~(isnumeric(Delta) && isreal(Delta) && isscalar(Delta) && ...
        isfinite(Delta) && Delta > 0)
    error("hierarchical:InvalidWatermarkInput", ...
        "Delta must be a finite positive scalar.");
end
if ~(isnumeric(G) && isreal(G) && ismatrix(G) && ...
        ~isempty(G) && size(G, 2) == L && all(isfinite(G), "all"))
    error("hierarchical:InvalidWatermarkInput", ...
        "G must be a finite matrix with L columns.");
end

stream = RandStream("mt19937ar", "Seed", user_seed);
w = 2 * randi(stream, [0, 1], L, 1) - 1;
WLUT = Delta / (4 * S) * double(G) * w;
if any(~isfinite(WLUT))
    error("hierarchical:InvalidWatermarkInput", ...
        "Generated WLUT contains NaN or Inf.");
end
end
```

- [ ] **Step 4: Implement `DLUT_3L_Gen.m`**

Create:

```matlab
function [DLUT_suff, DLUT_trans, DLUT_master] = ...
        DLUT_3L_Gen(ELUT_master, ELUT_trans, ELUT_suff, WLUT)
%DLUT_3L_GEN Generate the three personalized composite decryption LUTs.

layers = struct("master", ELUT_master, ...
    "trans", ELUT_trans, "suff", ELUT_suff);
DLUT_suff = build_composite_dlut(layers, WLUT, "sufficient");
DLUT_trans = build_composite_dlut(layers, WLUT, "transparent");
DLUT_master = build_composite_dlut(layers, WLUT, "master");
end
```

- [ ] **Step 5: Run focused tests and commit**

Run the focused command. Expected: 4/4 tests pass.

Commit:

```powershell
git add hierarchical/WLUT_Gen.m hierarchical/DLUT_3L_Gen.m hierarchical/tests/test_original_style_demo.m
git commit -m "feat: add original-style watermark and decryption LUT generators"
```

### Task 3: Original-Style Complete Teaching Script

**Files:**
- Create: `hierarchical/main_hierarchical.m`
- Modify: `hierarchical/tests/test_original_style_demo.m`

- [ ] **Step 1: Add a failing script-equivalence test**

Append:

```matlab
function testTeachingScriptMatchesRobustTrial(testCase)
reference = run_hierarchical_trial(demo_hierarchical_config());
script_path = fullfile(testCase.TestData.repo_dir, ...
    "hierarchical", "main_hierarchical.m");
command = "run('" + replace(string(script_path), "'", "''") + "')";
temporary_output = string(tempname);
previous_output = string(getenv("HIERARCHICAL_OUTPUT_DIR"));
setenv("HIERARCHICAL_OUTPUT_DIR", temporary_output);
test_cleanup = onCleanup(@() cleanupTeachingScript( ...
    previous_output, temporary_output));
evalin("base", command);

required = ["ELUT_master", "ELUT_trans", "ELUT_suff", "ELUT_sum", ...
    "G", "index_G", "SD_w", "A", "index_sd", "key_skm", ...
    "delta", "index_th", "w", "WLUT", "DLUT_suff", ...
    "DLUT_trans", "DLUT_master", "r_e", "r_d_suff", ...
    "r_d_trans", "r_d_master", "accuracy_suff", ...
    "accuracy_trans", "accuracy_master", "results"];
for name = required
    verifyEqual(testCase, evalin("base", "exist('" + name + ...
        "','var')"), 1, name);
end

actual_results = evalin("base", "results");
verifyEqual(testCase, actual_results.state, reference.results.state);
verifyEqual(testCase, actual_results.mse, ...
    reference.results.mse, "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.mae, ...
    reference.results.mae, "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.snr_db(2:end), ...
    reference.results.snr_db(2:end), "AbsTol", 1e-10);
verifyEqual(testCase, actual_results.snr_db(1), Inf);
verifyEqual(testCase, actual_results.watermark_accuracy, ...
    reference.results.watermark_accuracy);
verifyEqual(testCase, actual_results.lut_bytes, ...
    reference.results.lut_bytes);
verifyEqual(testCase, evalin("base", "Points_e"), ...
    reference.points.encrypted, "AbsTol", 1e-10);
verifyEqual(testCase, evalin("base", "Points_d_suff"), ...
    reference.points.sufficient, "AbsTol", 1e-10);
verifyEqual(testCase, evalin("base", "Points_d_trans"), ...
    reference.points.transparent, "AbsTol", 1e-10);
verifyEqual(testCase, evalin("base", "Points_d_master"), ...
    reference.points.master, "AbsTol", 1e-10);
verifyEqual(testCase, [evalin("base", "accuracy_suff"); ...
    evalin("base", "accuracy_trans"); ...
    evalin("base", "accuracy_master")], ones(3, 1));
clear test_cleanup
end

function cleanupTeachingScript(previous_output, temporary_output)
evalin("base", "clear");
setenv("HIERARCHICAL_OUTPUT_DIR", previous_output);
if isfolder(temporary_output)
    rmdir(temporary_output, "s");
end
end
```

- [ ] **Step 2: Run focused test to verify RED**

Run the focused command. Expected: `main_hierarchical.m` cannot be found.

- [ ] **Step 3: Create the parameter, preprocessing, and generation sections**

Create `hierarchical/main_hierarchical.m` beginning with:

```matlab
clc;
clear;

hierarchical_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(hierarchical_dir);
addpath(repo_dir, hierarchical_dir);

%% Parameters
L = 128;
Delta_num = 10;
Delta = 10 / Delta_num;
T = 3000;
S = 4;
md = 256;
len_skm = 128;
num_vertex_w = 640;
sigma_master = 0.05;
sigma_trans = 0.05;
sigma_suff = 50;
seed_master = 1101;
seed_trans = 1102;
seed_suff = 1103;
shared_seed = 2101;
user_seed = 3101;
mesh_path = fullfile(repo_dir, "jixie.stl");
output_dir = fullfile(hierarchical_dir, "results", "jixie_default");
output_override = string(getenv("HIERARCHICAL_OUTPUT_DIR"));
if strlength(output_override) > 0
    output_dir = output_override;
end

%% Load 3D object
F = stlread(mesh_path);
Points = F.Points;
ConnectivityList = F.ConnectivityList;

%% PCA preprocessing
num = size(Points, 1);
Points_cen = sum(Points) / num;
Points_amend = Points - Points_cen;
Points_x = Points_amend(:, 1);
Points_y = Points_amend(:, 2);
Points_z = Points_amend(:, 3);
C = [sum(Points_x .* Points_x), sum(Points_x .* Points_y), ...
    sum(Points_x .* Points_z); ...
    sum(Points_x .* Points_y), sum(Points_y .* Points_y), ...
    sum(Points_y .* Points_z); ...
    sum(Points_x .* Points_z), sum(Points_y .* Points_z), ...
    sum(Points_z .* Points_z)];
[e_vector, ~] = eig(C);
Points_amend_new = [Points_amend * e_vector(:, 1), ...
    Points_amend * e_vector(:, 2), Points_amend * e_vector(:, 3)];
[Points_amend_new(:, 1), Points_amend_new(:, 2), ...
    Points_amend_new(:, 3)] = Dire_corr(Points_amend_new(:, 1), ...
    Points_amend_new(:, 2), Points_amend_new(:, 3));
Points_amend_new = Points_amend_new - min(Points_amend_new) + ...
    max(Points_amend_new);

%% Spherical coordinates
Points_x_new = Points_amend_new(:, 1);
Points_y_new = Points_amend_new(:, 2);
Points_z_new = Points_amend_new(:, 3);
r = sqrt(Points_x_new .* Points_x_new + ...
    Points_y_new .* Points_y_new + Points_z_new .* Points_z_new);
theta = acos(Points_z_new ./ r);
pha = atan(Points_y_new ./ Points_x_new);
r = r / (mean(r) / 1000);
Points_r = [r .* sin(theta) .* cos(pha), ...
    r .* sin(theta) .* sin(pha), r .* cos(theta)];

%% Generate three E-LUTs
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma_master, sigma_trans, sigma_suff, T, ...
    seed_master, seed_trans, seed_suff);
ELUT_sum = ELUT_master + ELUT_trans + ELUT_suff;

%% Generate G and index_G
rng(shared_seed, "twister");
[G, index_G] = G_Gen(T, L, S);

%% Generate projection directions
length_vertex = numel(r);
repeat_t = floor(length_vertex / num_vertex_w);
[SD_w, A, index_sd] = SD_gen(num_vertex_w, md, len_skm);

%% Generate SKm keys, delta and vertex permutation
key_skm = randi([1, 1000000], repeat_t + 3, 1);
rng(key_skm(repeat_t + 3), "twister");
delta = Delta * rand(len_skm, repeat_t) - Delta / 2;
rng(key_skm(repeat_t + 2), "twister");
index_th = randperm(length_vertex);
```

- [ ] **Step 4: Add one-time encryption and LUT generation sections**

Append:

```matlab
%% One-time encryption
encryption_timer = tic;
r_e = r;
for group = 1:repeat_t
    first = (group - 1) * num_vertex_w + 1;
    last = group * num_vertex_w;
    index_i = index_th(first:last);
    r_i = r(index_i);
    r_vec = water_embed_c(r_i, A, Delta, delta(:, group));
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm(group));
    pad_e = zeros(md, 1);
    for i = 1:md
        for j = 1:S
            pad_e(i) = pad_e(i) + ELUT_sum(SKm((i - 1) * S + j));
        end
        r_i = r_i + pad_e(i) * SD_w(:, i);
    end
    r_e(index_i) = r_i + r_vec;
end
remainder_first = repeat_t * num_vertex_w + 1;
if remainder_first <= length_vertex
    index_i = index_th(remainder_first:end);
    r_i = r(index_i);
    SKm = SKm_Gen(index_G, md, len_skm, S, T, L, ...
        key_skm(repeat_t + 1));
    pad_e = zeros(md, 1);
    for i = 1:md
        for j = 1:S
            pad_e(i) = pad_e(i) + ELUT_sum(SKm((i - 1) * S + j));
        end
        r_i = r_i + pad_e(i) * SD_w(1:numel(r_i), i);
    end
    r_e(index_i) = r_i;
end
runtime_encrypt = toc(encryption_timer);
if any(~isfinite(r_e)) || any(r_e <= 0)
    error("hierarchical:InvalidTeachingState", ...
        "Encrypted radii must be finite and positive.");
end
Points_e = [r_e .* sin(theta) .* cos(pha), ...
    r_e .* sin(theta) .* sin(pha), r_e .* cos(theta)];

%% Generate user watermark and W-LUT
[w, WLUT] = WLUT_Gen(L, Delta, S, G, user_seed);

%% Generate three composite D-LUTs
[DLUT_suff, DLUT_trans, DLUT_master] = ...
    DLUT_3L_Gen(ELUT_master, ELUT_trans, ELUT_suff, WLUT);
```

- [ ] **Step 5: Add the explicit three-level decryption loop**

Append:

```matlab
%% Three access-level decryptions
DLUT_levels = {DLUT_suff, DLUT_trans, DLUT_master};
r_d_all = zeros(length_vertex, 3);
runtime_decrypt = zeros(3, 1);
for level_index = 1:3
    decryption_timer = tic;
    DLUT = DLUT_levels{level_index};
    r_d = r_e;
    for group = 1:repeat_t
        first = (group - 1) * num_vertex_w + 1;
        last = group * num_vertex_w;
        index_i = index_th(first:last);
        r_i = r_e(index_i);
        SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm(group));
        pad_d = zeros(md, 1);
        for i = 1:md
            for j = 1:S
                pad_d(i) = pad_d(i) + DLUT(SKm((i - 1) * S + j));
            end
            r_i = r_i + pad_d(i) * SD_w(:, i);
        end
        r_d(index_i) = r_i;
    end
    if remainder_first <= length_vertex
        index_i = index_th(remainder_first:end);
        r_i = r_e(index_i);
        SKm = SKm_Gen(index_G, md, len_skm, S, T, L, ...
            key_skm(repeat_t + 1));
        pad_d = zeros(md, 1);
        for i = 1:md
            for j = 1:S
                pad_d(i) = pad_d(i) + DLUT(SKm((i - 1) * S + j));
            end
            r_i = r_i + pad_d(i) * SD_w(1:numel(r_i), i);
        end
        r_d(index_i) = r_i;
    end
    runtime_decrypt(level_index) = toc(decryption_timer);
    if any(~isfinite(r_d)) || any(r_d <= 0)
        error("hierarchical:InvalidTeachingState", ...
            "Decrypted radii must be finite and positive.");
    end
    r_d_all(:, level_index) = r_d;
end

r_d_suff = r_d_all(:, 1);
r_d_trans = r_d_all(:, 2);
r_d_master = r_d_all(:, 3);
Points_d_suff = [r_d_suff .* sin(theta) .* cos(pha), ...
    r_d_suff .* sin(theta) .* sin(pha), r_d_suff .* cos(theta)];
Points_d_trans = [r_d_trans .* sin(theta) .* cos(pha), ...
    r_d_trans .* sin(theta) .* sin(pha), r_d_trans .* cos(theta)];
Points_d_master = [r_d_master .* sin(theta) .* cos(pha), ...
    r_d_master .* sin(theta) .* sin(pha), r_d_master .* cos(theta)];
```

- [ ] **Step 6: Add detection, metrics, and safe output sections**

Append:

```matlab
%% Watermark detection
[~, w_suff] = detection(Points_d_suff, Delta_num, key_skm, A, ...
    index_G, G, md, len_skm, S, T, index_sd, L, ...
    ConnectivityList, num_vertex_w);
[~, w_trans] = detection(Points_d_trans, Delta_num, key_skm, A, ...
    index_G, G, md, len_skm, S, T, index_sd, L, ...
    ConnectivityList, num_vertex_w);
[~, w_master] = detection(Points_d_master, Delta_num, key_skm, A, ...
    index_G, G, md, len_skm, S, T, index_sd, L, ...
    ConnectivityList, num_vertex_w);
accuracy_suff = 1 - nnz(w ~= w_suff) / L;
accuracy_trans = 1 - nnz(w ~= w_trans) / L;
accuracy_master = 1 - nnz(w ~= w_master) / L;

%% Quality evaluation
state_names = ["original"; "encrypted"; "sufficient"; ...
    "transparent"; "master"];
points = struct("original", Points_r, "encrypted", Points_e, ...
    "sufficient", Points_d_suff, "transparent", Points_d_trans, ...
    "master", Points_d_master);
mse = zeros(5, 1);
mae = zeros(5, 1);
snr_db = zeros(5, 1);
for state_index = 1:numel(state_names)
    metrics = mesh_quality_metrics( ...
        Points_r, points.(state_names(state_index)));
    mse(state_index) = metrics.mse;
    mae(state_index) = metrics.mae;
    snr_db(state_index) = metrics.snr_db;
end
watermark_accuracy = [NaN; NaN; accuracy_suff; ...
    accuracy_trans; accuracy_master];
runtime_seconds = [0; runtime_encrypt; runtime_decrypt];
bytes_per_lut = double(T) * 8;
lut_bytes = [3 * bytes_per_lut; 0; bytes_per_lut; ...
    bytes_per_lut; bytes_per_lut];
results = table(state_names, mse, mae, snr_db, watermark_accuracy, ...
    runtime_seconds, lut_bytes, "VariableNames", ...
    ["state", "mse", "mae", "snr_db", "watermark_accuracy", ...
    "runtime_seconds", "lut_bytes"]);
disp(results);

%% Save results
config = default_hierarchical_config();
config.mesh_path = mesh_path;
config.L = L;
config.Delta_num = Delta_num;
config.Delta = Delta;
config.T = T;
config.S = S;
config.md = md;
config.len_skm = len_skm;
config.num_vertex_w = num_vertex_w;
config.sigma = struct("master", sigma_master, ...
    "trans", sigma_trans, "suff", sigma_suff);
config.layer_seeds = struct("master", seed_master, ...
    "trans", seed_trans, "suff", seed_suff);
config.shared_seed = shared_seed;
config.user_seed = user_seed;
config.output_dir = output_dir;
mesh_for_output = struct("connectivity", ConnectivityList);
trial_for_output = struct("config", config, "mesh", mesh_for_output, ...
    "points", points, "results", results, "watermark", w);
save_hierarchical_outputs(trial_for_output, output_dir);
```

- [ ] **Step 7: Run focused tests and commit**

Run the focused command. Expected: all 5 test functions pass, script variables
exist, all three accuracies equal `1.0`, and geometry matches the robust trial.

Commit:

```powershell
git add hierarchical/main_hierarchical.m hierarchical/tests/test_original_style_demo.m
git commit -m "feat: add original-style hierarchical teaching script"
```

### Task 4: Documentation and Full Regression

**Files:**
- Modify: `hierarchical/README.md`
- Test: all `hierarchical/tests`

- [ ] **Step 1: Document the two entry points**

Add a section to `hierarchical/README.md`:

````markdown
## Student-facing original-style script

To follow the algorithm in the same style as the original `main.m`, run:

```matlab
run("hierarchical/main_hierarchical.m")
```

The script keeps the three ELUTs, projection matrices, SKm material, watermark,
three composite DLUTs, encrypted/decrypted radii, extracted watermarks, and
metrics in the MATLAB workspace. Use `run_hierarchical_demo()` for the compact,
validated programmatic API and `main_hierarchical.m` for line-by-line study.
````

- [ ] **Step 2: Run focused and full clean-path tests**

Run:

```powershell
matlab -batch "restoredefaultpath; addpath(pwd); addpath('hierarchical'); r=runtests('hierarchical/tests/test_original_style_demo.m'); disp(table(r)); assert(all([r.Passed]))"
matlab -batch "restoredefaultpath; addpath(pwd); addpath('hierarchical'); r=runtests('hierarchical/tests'); assert(all([r.Passed])); fprintf('ALL_TESTS=%d/%d\n',nnz([r.Passed]),numel(r))"
```

Expected: focused tests pass and the full count is `68/68` (the previous 63
tests plus five new original-style tests).

- [ ] **Step 3: Run Code Analyzer**

Run:

```powershell
matlab -batch "files={'hierarchical/ELUT_3L_Gen.m','hierarchical/G_Gen.m','hierarchical/WLUT_Gen.m','hierarchical/DLUT_3L_Gen.m','hierarchical/main_hierarchical.m'}; bad=0; for i=1:numel(files), issues=checkcode(files{i},'-id'); bad=bad+numel(issues); end; fprintf('CHECKCODE=%d\n',bad); assert(bad==0)"
```

Expected: `CHECKCODE=0`.

- [ ] **Step 4: Verify original sources and baseline**

Run:

```powershell
git diff -- main.m main_clip.m main_visual.m main_noise.m main_noise_clip.m main_effiency.m ELUT_Gen.m SD_gen.m SKm_Gen.m SKm_w_Gen.m water_embed_c.m detection.m
matlab -batch "main_clip"
```

Expected: Git prints no source diff; `main_clip.m` remains near its established
`0.9995` stochastic success rate.

- [ ] **Step 5: Verify repository state and commit**

Run:

```powershell
git diff --check
git status --short
git add hierarchical/README.md
git commit -m "docs: explain original-style hierarchical demo"
```

Expected: only the planned hierarchical files and documentation are included;
generated `hierarchical/results/` files remain ignored.
