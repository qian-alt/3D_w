# Hierarchical Composite LUT Prototype Implementation Plan

> Historical implementation plan. The current robust API requires an explicit
> owner configuration. Runnable teaching examples must use
> `demo_hierarchical_config()`; its published credentials provide no secrecy.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (- [ ]) syntax for tracking.

**Goal:** Build a deterministic MATLAB prototype in which one encrypted 3D mesh supports sufficient, transparent, and master visual-access results, each produced by one user-specific composite D-LUT and carrying exactly one recoverable watermark.

**Architecture:** Preserve every original main script and baseline helper. Add an isolated hierarchical module that reproduces baseline preprocessing, generates three owner-only ELUTs over one shared projection structure, encrypts once with their sum, and issues one composite client package per access level. Prove the vector algebra first, then run a real jixie.stl acceptance test for clean watermark accuracy, visual hierarchy, reproducibility, outputs, and baseline compatibility.

**Tech Stack:** MATLAB R2023a or later, function-based MATLAB unit tests, built-in stlread/stlwrite/triangulation, and the existing Dire_corr, SD_gen, SKm_Gen, water_embed_c, and detection functions.

---

## File Structure

Create an isolated hierarchical directory:

- hierarchical/default_hierarchical_config.m: baseline parameters, three sigma values, and deterministic seeds.
- hierarchical/validate_hierarchical_config.m: named input and dimension errors.
- hierarchical/generate_layer_luts.m: deterministic E_master, E_trans, and E_suff.
- hierarchical/build_composite_dlut.m: the three approved composite formulas.
- hierarchical/build_client_package.m: user package that excludes individual ELUTs.
- hierarchical/apply_lut_projection.m: vectorized equivalent of the original nested LUT loop.
- hierarchical/preprocess_mesh.m: unchanged PCA, direction correction, translation, spherical conversion, and radius normalization.
- hierarchical/spherical_to_points.m: spherical reconstruction.
- hierarchical/generate_shared_material.m: common G, SD_w, A, index_sd, keys, permutation, and dither.
- hierarchical/apply_grouped_lut.m: one common full-group/remainder pass for encryption and decryption.
- hierarchical/mesh_quality_metrics.m: MSE, MAE, and SNR.
- hierarchical/run_hierarchical_trial.m: owner-to-encrypt-to-three-clients-to-detection workflow.
- hierarchical/save_hierarchical_outputs.m: five STL files, metrics.csv, and trial.mat.
- hierarchical/run_hierarchical_demo.m: no-argument entry point.
- hierarchical/tests: focused MATLAB tests.
- hierarchical/README.md: usage and limitations.
- .gitignore: generated result directory only.

The original main*.m files and baseline helpers remain unchanged. SHA-3/AES key derivation remains outside this plan.

### Task 1: Configuration and Deterministic Owner ELUTs

**Files:**
- Create: hierarchical/default_hierarchical_config.m
- Create: hierarchical/validate_hierarchical_config.m
- Create: hierarchical/generate_layer_luts.m
- Test: hierarchical/tests/test_layer_luts.m

- [ ] **Step 1: Write the failing tests**

Create hierarchical/tests/test_layer_luts.m:

~~~matlab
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
verifyNotEqual(testCase, first.master, first.trans);
verifyNotEqual(testCase, first.trans, first.suff);
verifyTrue(testCase, all(isfinite([first.master; first.trans; first.suff])));
end

function testInvalidSigmaOrder(testCase)
config = default_hierarchical_config();
config.sigma.trans = 100;
verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InvalidSigmaOrder");
end

function testInsufficientAssignments(testCase)
config = default_hierarchical_config();
config.T = config.L * config.S - 1;
verifyError(testCase, @() validate_hierarchical_config(config), ...
    "hierarchical:InsufficientLutAssignments");
end
~~~

- [ ] **Step 2: Run the red test**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_layer_luts.m'); assert(all([r.Passed]))"
~~~

Expected: failure naming undefined default_hierarchical_config.

- [ ] **Step 3: Implement the default configuration**

Create hierarchical/default_hierarchical_config.m:

~~~matlab
function config = default_hierarchical_config()
repo_dir = fileparts(fileparts(mfilename("fullpath")));
config.mesh_path = fullfile(repo_dir, "jixie.stl");
config.L = 128;
config.Delta_num = 10;
config.Delta = 10 / config.Delta_num;
config.T = 3000;
config.S = 4;
config.md = 256;
config.len_skm = 128;
config.num_vertex_w = 640;
config.sigma = struct("master", 0.5, "trans", 5, "suff", 50);
config.layer_seeds = struct("master", 1101, "trans", 1102, "suff", 1103);
config.shared_seed = 2101;
config.user_seed = 3101;
config.output_dir = fullfile(repo_dir, "hierarchical", "results", "jixie_default");
end
~~~

- [ ] **Step 4: Implement named validation**

Create hierarchical/validate_hierarchical_config.m:

~~~matlab
function validate_hierarchical_config(config)
required = ["mesh_path","L","Delta_num","Delta","T","S","md","len_skm", ...
    "num_vertex_w","sigma","layer_seeds","shared_seed","user_seed","output_dir"];
for name = required
    if ~isfield(config, name)
        error("hierarchical:MissingConfigField", "Missing config field: %s", name);
    end
end
if ~isfile(config.mesh_path)
    error("hierarchical:MissingMesh", "Mesh does not exist: %s", config.mesh_path);
end
if ~(config.L <= config.len_skm && config.len_skm <= config.md && ...
        config.md < config.num_vertex_w)
    error("hierarchical:InvalidDimensions", ...
        "Expected L <= len_skm <= md < num_vertex_w.");
end
if config.T < config.L * config.S
    error("hierarchical:InsufficientLutAssignments", "T must be at least L*S.");
end
s = config.sigma;
if ~(s.master > 0 && s.master <= s.trans && s.trans <= s.suff)
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end
values = [config.L,config.Delta_num,config.T,config.S,config.md, ...
    config.len_skm,config.num_vertex_w,config.shared_seed,config.user_seed];
if any(~isfinite(values)) || any(values <= 0) || any(values ~= floor(values))
    error("hierarchical:InvalidIntegerParameter", ...
        "Counts and seeds must be finite positive integers.");
end
if abs(config.Delta - 10/config.Delta_num) > eps(config.Delta)
    error("hierarchical:InvalidDelta", "Delta must equal 10/Delta_num.");
end
end
~~~

- [ ] **Step 5: Implement RNG-isolated layer generation**

Create hierarchical/generate_layer_luts.m:

~~~matlab
function layers = generate_layer_luts(T, sigma, seeds)
if ~(sigma.master > 0 && sigma.master <= sigma.trans && sigma.trans <= sigma.suff)
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end
names = ["master","trans","suff"];
layers = struct();
for name = names
    stream = RandStream("mt19937ar", "Seed", seeds.(name));
    layers.(name) = sigma.(name) .* randn(stream, T, 1);
end
if any(~isfinite([layers.master;layers.trans;layers.suff]))
    error("hierarchical:InvalidLayerLut", "Generated ELUT contains NaN or Inf.");
end
end
~~~

- [ ] **Step 6: Run the green test and commit**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_layer_luts.m'); assert(all([r.Passed]))"
git add hierarchical/default_hierarchical_config.m hierarchical/validate_hierarchical_config.m hierarchical/generate_layer_luts.m hierarchical/tests/test_layer_luts.m
git commit -m "feat: add deterministic hierarchical layer LUTs"
~~~

Expected: 3 tests pass; commit contains only the four Task 1 files.

### Task 2: Composite Algebra and Client Boundary

**Files:**
- Create: hierarchical/build_composite_dlut.m
- Create: hierarchical/build_client_package.m
- Create: hierarchical/apply_lut_projection.m
- Test: hierarchical/tests/test_composite_algebra.m

- [ ] **Step 1: Write the failing algebra tests**

Create hierarchical/tests/test_composite_algebra.m:

~~~matlab
function tests = test_composite_algebra
tests = functiontests(localfunctions);
end

function setupOnce(~)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
addpath(repo_dir, fullfile(repo_dir, "hierarchical"));
end

function testDefinitions(testCase)
layers = struct("master",(1:6)',"trans",(11:16)',"suff",(21:26)');
W = (31:36)';
verifyEqual(testCase, build_composite_dlut(layers,W,"sufficient"), -layers.suff+W);
verifyEqual(testCase, build_composite_dlut(layers,W,"transparent"), ...
    -(layers.suff+layers.trans)+W);
verifyEqual(testCase, build_composite_dlut(layers,W,"master"), ...
    -(layers.suff+layers.trans+layers.master)+W);
verifyError(testCase, @() build_composite_dlut(layers,W,"guest"), ...
    "hierarchical:InvalidAccessLevel");
end

function testProjectedCancellation(testCase)
rng(7);
r = randn(8,1);
SD_w = orth(randn(8,4));
S = 2;
SKm = (1:8)';
layers = struct("master",randn(8,1),"trans",randn(8,1),"suff",randn(8,1));
W = randn(8,1);
encrypted = apply_lut_projection(r,layers.master+layers.trans+layers.suff, ...
    SKm,SD_w,S);
actual_suff = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers,W,"sufficient"),SKm,SD_w,S);
actual_trans = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers,W,"transparent"),SKm,SD_w,S);
actual_master = apply_lut_projection(encrypted, ...
    build_composite_dlut(layers,W,"master"),SKm,SD_w,S);
expected_suff = apply_lut_projection(r,layers.master+layers.trans+W,SKm,SD_w,S);
expected_trans = apply_lut_projection(r,layers.master+W,SKm,SD_w,S);
expected_master = apply_lut_projection(r,W,SKm,SD_w,S);
verifyEqual(testCase,actual_suff,expected_suff,"AbsTol",1e-10);
verifyEqual(testCase,actual_trans,expected_trans,"AbsTol",1e-10);
verifyEqual(testCase,actual_master,expected_master,"AbsTol",1e-10);
end

function testPackageDoesNotExposeOwnerLuts(testCase)
layers = struct("master",ones(8,1),"trans",2*ones(8,1),"suff",3*ones(8,1));
shared = struct("key_skm",[1;2;3],"index_G",(1:8)', ...
    "SD_w",eye(2),"index_th",[2 1],"repeat_t",1,"num_vertices",2, ...
    "G",eye(8),"A",eye(2),"index_sd",[1 2],"delta",zeros(2,1));
config = struct("L",2,"T",8,"S",1,"md",2,"len_skm",2, ...
    "num_vertex_w",2,"Delta",1);
package = build_client_package("transparent",layers,4*ones(8,1),shared,config);
names = string(fieldnames(package));
verifyTrue(testCase,isfield(package,"composite_DLUT"));
verifyFalse(testCase,any(contains(names,"ELUT")));
verifyFalse(testCase,any(ismember(names,["master","trans","suff"])));
verifyFalse(testCase,any(isfield(package.projection,{"G","A","index_sd","delta"})));
verifyEqual(testCase,package.parameters.T,8);
end
~~~

- [ ] **Step 2: Run the red test**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_composite_algebra.m'); assert(all([r.Passed]))"
~~~

Expected: failure naming undefined build_composite_dlut.

- [ ] **Step 3: Implement the composite formula function**

Create hierarchical/build_composite_dlut.m:

~~~matlab
function DLUT = build_composite_dlut(layers, WLUT, access_level)
if ~isequal(size(layers.master),size(layers.trans),size(layers.suff),size(WLUT))
    error("hierarchical:LutSizeMismatch", "All ELUTs and WLUT must share one size.");
end
switch string(access_level)
    case "sufficient"
        DLUT = -layers.suff + WLUT;
    case "transparent"
        DLUT = -(layers.suff + layers.trans) + WLUT;
    case "master"
        DLUT = -(layers.suff + layers.trans + layers.master) + WLUT;
    otherwise
        error("hierarchical:InvalidAccessLevel", ...
            "Access level must be sufficient, transparent, or master.");
end
if any(~isfinite(DLUT))
    error("hierarchical:InvalidCompositeLut", "Composite DLUT contains NaN or Inf.");
end
end
~~~

- [ ] **Step 4: Implement the exact projection primitive**

Create hierarchical/apply_lut_projection.m:

~~~matlab
function r_out = apply_lut_projection(r_in,lut,SKm,SD_w,S)
r_in = r_in(:);
lut = lut(:);
SKm = SKm(:);
md = size(SD_w,2);
if size(SD_w,1) ~= numel(r_in)
    error("hierarchical:ProjectionRowMismatch", ...
        "SD_w rows must equal the number of input radii.");
end
if numel(SKm) ~= md*S
    error("hierarchical:SkmLengthMismatch", "SKm length must equal md*S.");
end
if any(SKm < 1) || any(SKm > numel(lut)) || any(SKm ~= floor(SKm))
    error("hierarchical:InvalidSkmIndex", "SKm contains an invalid LUT index.");
end
selected = reshape(lut(SKm),S,md);
pad = sum(selected,1)';
r_out = r_in + SD_w*pad;
end
~~~

- [ ] **Step 5: Implement the client package boundary**

Create hierarchical/build_client_package.m:

~~~matlab
function package = build_client_package(access_level,layers,WLUT,shared,config)
package = struct();
package.access_level = string(access_level);
package.composite_DLUT = build_composite_dlut(layers,WLUT,access_level);
package.projection = struct("key_skm",shared.key_skm, ...
    "index_G",shared.index_G,"SD_w",shared.SD_w, ...
    "index_th",shared.index_th,"repeat_t",shared.repeat_t, ...
    "num_vertices",shared.num_vertices);
package.parameters = struct("L",config.L,"T",config.T,"S",config.S, ...
    "md",config.md,"len_skm",config.len_skm, ...
    "num_vertex_w",config.num_vertex_w,"Delta",config.Delta);
end
~~~

- [ ] **Step 6: Run the green test and commit**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_composite_algebra.m'); assert(all([r.Passed]))"
git add hierarchical/build_composite_dlut.m hierarchical/build_client_package.m hierarchical/apply_lut_projection.m hierarchical/tests/test_composite_algebra.m
git commit -m "feat: add hierarchical composite decryption LUTs"
~~~

Expected: 3 tests pass, including the 1e-10 projected-cancellation assertion.

### Task 3: Mesh Preprocessing and Shared Group Traversal

**Files:**
- Create: hierarchical/preprocess_mesh.m
- Create: hierarchical/spherical_to_points.m
- Create: hierarchical/generate_shared_material.m
- Create: hierarchical/apply_grouped_lut.m
- Test: hierarchical/tests/test_mesh_and_groups.m

- [ ] **Step 1: Write the failing mesh and group tests**

Create hierarchical/tests/test_mesh_and_groups.m:

~~~matlab
function tests = test_mesh_and_groups
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
addpath(repo_dir,fullfile(repo_dir,"hierarchical"));
testCase.TestData.repo_dir = repo_dir;
end

function testJixiePreprocessingRoundTrip(testCase)
state = preprocess_mesh(fullfile(testCase.TestData.repo_dir,"jixie.stl"));
points = spherical_to_points(state.r,state.theta,state.phi);
verifyEqual(testCase,points,state.points,"AbsTol",1e-9);
verifySize(testCase,points,[8614,3]);
verifyEqual(testCase,mean(state.r),1000,"AbsTol",1e-10);
verifyTrue(testCase,all(isfinite(points),"all"));
end

function testSharedMaterialAndGroupedPassAreDeterministic(testCase)
config = small_config();
before = rng;
first = generate_shared_material(40,config);
after = rng;
second = generate_shared_material(40,config);
verifyEqual(testCase,before,after);
verifyEqual(testCase,first,second);
verifySize(testCase,first.SD_w,[16,8]);
verifySize(testCase,first.delta,[4,2]);
r = 900+(1:40)';
lut = linspace(-1,1,config.T)';
before = rng;
encrypted = apply_grouped_lut(r,lut,first,config,true);
after = rng;
verifyEqual(testCase,before,after);
verifySize(testCase,encrypted,size(r));
verifyTrue(testCase,all(isfinite(encrypted)));
end

function config = small_config()
config = struct("L",4,"Delta_num",10,"Delta",1,"T",64,"S",2, ...
    "md",8,"len_skm",4,"num_vertex_w",16,"shared_seed",99);
end
~~~

- [ ] **Step 2: Run the red test**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_mesh_and_groups.m'); assert(all([r.Passed]))"
~~~

Expected: failure naming undefined preprocess_mesh.

- [ ] **Step 3: Extract baseline preprocessing without changing its equations**

Create hierarchical/preprocess_mesh.m:

~~~matlab
function state = preprocess_mesh(mesh_path)
if ~isfile(mesh_path)
    error("hierarchical:MissingMesh","Mesh does not exist: %s",mesh_path);
end
F = stlread(mesh_path);
original = F.Points;
num = size(original,1);
amended = original-sum(original)/num;
x = amended(:,1); y = amended(:,2); z = amended(:,3);
C = [sum(x.*x),sum(x.*y),sum(x.*z); ...
     sum(x.*y),sum(y.*y),sum(y.*z); ...
     sum(x.*z),sum(y.*z),sum(z.*z)];
[e_vector,~] = eig(C);
pca_points = [amended*e_vector(:,1),amended*e_vector(:,2),amended*e_vector(:,3)];
[pca_points(:,1),pca_points(:,2),pca_points(:,3)] = ...
    Dire_corr(pca_points(:,1),pca_points(:,2),pca_points(:,3));
shifted = pca_points-min(pca_points)+max(pca_points);
x = shifted(:,1); y = shifted(:,2); z = shifted(:,3);
r = sqrt(x.*x+y.*y+z.*z);
if any(r == 0)
    error("hierarchical:ZeroRadius","Preprocessed mesh contains a zero-radius vertex.");
end
theta = acos(z./r);
phi = atan(y./x);
r = r/(mean(r)/1000);
points = spherical_to_points(r,theta,phi);
if any(~isfinite(points),"all")
    error("hierarchical:InvalidMeshState","Preprocessing produced NaN or Inf.");
end
state = struct("mesh_path",string(mesh_path),"points_original",original, ...
    "points",points,"connectivity",F.ConnectivityList,"r",r, ...
    "theta",theta,"phi",phi);
end
~~~

Create hierarchical/spherical_to_points.m:

~~~matlab
function points = spherical_to_points(r,theta,phi)
r = r(:); theta = theta(:); phi = phi(:);
if ~isequal(size(r),size(theta),size(phi))
    error("hierarchical:SphericalSizeMismatch", ...
        "r, theta, and phi must have the same size.");
end
points = [r.*sin(theta).*cos(phi),r.*sin(theta).*sin(phi),r.*cos(theta)];
end
~~~

- [ ] **Step 4: Implement deterministic shared material**

Create hierarchical/generate_shared_material.m:

~~~matlab
function shared = generate_shared_material(num_vertices,config)
if num_vertices < config.num_vertex_w
    error("hierarchical:MeshTooSmall", ...
        "Mesh must contain at least num_vertex_w vertices.");
end
if ~(config.L <= config.len_skm && config.len_skm <= config.md && ...
        config.md < config.num_vertex_w)
    error("hierarchical:InvalidDimensions", ...
        "Expected L <= len_skm <= md < num_vertex_w.");
end
if config.T < config.L*config.S
    error("hierarchical:InsufficientLutAssignments","T must be at least L*S.");
end
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
rng(config.shared_seed,"twister");
missing = 1;
index_G = zeros(config.T,1);
while ~isempty(missing)
    G = zeros(config.T,config.L);
    for i = 1:config.T
        j = randi([1,config.L]);
        G(i,j) = 1;
        index_G(i) = j;
    end
    missing = find(sum(G)<config.S,1);
end
repeat_t = floor(num_vertices/config.num_vertex_w);
[SD_w,A,index_sd] = SD_gen(config.num_vertex_w,config.md,config.len_skm);
key_skm = randi([1,1000000],repeat_t+3,1);
rng(key_skm(repeat_t+3),"twister");
delta = config.Delta*rand(config.len_skm,repeat_t)-config.Delta/2;
rng(key_skm(repeat_t+2),"twister");
index_th = randperm(num_vertices);
shared = struct("G",G,"index_G",index_G,"SD_w",SD_w,"A",A, ...
    "index_sd",index_sd,"key_skm",key_skm,"delta",delta, ...
    "index_th",index_th,"repeat_t",repeat_t,"num_vertices",num_vertices);
clear cleanup
end
~~~

- [ ] **Step 5: Implement one common grouped pass**

Create hierarchical/apply_grouped_lut.m:

~~~matlab
function r_out = apply_grouped_lut(r_in,lut,shared,config,add_zero_quantization)
r_in = r_in(:);
if numel(r_in) ~= shared.num_vertices
    error("hierarchical:RadiusLengthMismatch", ...
        "Radius length must match shared.num_vertices.");
end
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
r_out = r_in;
for group = 1:shared.repeat_t
    first = (group-1)*config.num_vertex_w+1;
    last = group*config.num_vertex_w;
    vertex_index = shared.index_th(first:last);
    r_group = r_in(vertex_index);
    SKm = SKm_Gen(shared.index_G,config.md,config.len_skm,config.S, ...
        config.T,config.L,shared.key_skm(group));
    projected = apply_lut_projection(r_group,lut,SKm,shared.SD_w,config.S);
    if add_zero_quantization
        projected = projected+water_embed_c(r_group,shared.A, ...
            config.Delta,shared.delta(:,group));
    end
    r_out(vertex_index) = projected;
end
remainder_first = shared.repeat_t*config.num_vertex_w+1;
if remainder_first <= shared.num_vertices
    vertex_index = shared.index_th(remainder_first:end);
    r_group = r_in(vertex_index);
    SKm = SKm_Gen(shared.index_G,config.md,config.len_skm,config.S, ...
        config.T,config.L,shared.key_skm(shared.repeat_t+1));
    r_out(vertex_index) = apply_lut_projection(r_group,lut,SKm, ...
        shared.SD_w(1:numel(r_group),:),config.S);
end
clear cleanup
end
~~~

The boolean add_zero_quantization is true only for encryption. Decryption must call this function once with false.

- [ ] **Step 6: Run the green test and commit**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_mesh_and_groups.m'); assert(all([r.Passed]))"
git add hierarchical/preprocess_mesh.m hierarchical/spherical_to_points.m hierarchical/generate_shared_material.m hierarchical/apply_grouped_lut.m hierarchical/tests/test_mesh_and_groups.m
git commit -m "feat: add baseline mesh and grouped projection pipeline"
~~~

Expected: 2 tests pass; caller RNG state is unchanged by both material generation and grouped projection.

### Task 4: End-to-End Three-Level Trial

**Files:**
- Create: hierarchical/mesh_quality_metrics.m
- Create: hierarchical/run_hierarchical_trial.m
- Test: hierarchical/tests/test_hierarchical_trial.m

- [ ] **Step 1: Write the failing end-to-end tests**

Create hierarchical/tests/test_hierarchical_trial.m:

~~~matlab
function tests = test_hierarchical_trial
tests = functiontests(localfunctions);
end

function setupOnce(~)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
addpath(repo_dir,fullfile(repo_dir,"hierarchical"));
end

function testThreeTraceableLevels(testCase)
trial = run_hierarchical_trial(demo_hierarchical_config());
expected = sort(["original";"encrypted";"sufficient";"transparent";"master"]);
verifyEqual(testCase,sort(string(fieldnames(trial.points))),expected);
for state = expected'
    verifySize(testCase,trial.points.(state),[8614,3]);
    verifyTrue(testCase,all(isfinite(trial.points.(state)),"all"));
end
verifyEqual(testCase,trial.results.watermark_accuracy(3:5),ones(3,1));
verifyGreaterThan(testCase,trial.results.snr_db(5),trial.results.snr_db(4));
verifyGreaterThan(testCase,trial.results.snr_db(4),trial.results.snr_db(3));
verifyGreaterThan(testCase,trial.results.snr_db(3),trial.results.snr_db(2));
verifyGreaterThan(testCase,trial.results.mse(2),trial.results.mse(3));
verifyGreaterThan(testCase,trial.results.mse(3),trial.results.mse(4));
verifyGreaterThan(testCase,trial.results.mse(4),trial.results.mse(5));
verifyGreaterThan(testCase,trial.results.mae(2),trial.results.mae(3));
verifyGreaterThan(testCase,trial.results.mae(3),trial.results.mae(4));
verifyGreaterThan(testCase,trial.results.mae(4),trial.results.mae(5));
verifyFalse(testCase,isequal(trial.points.sufficient,trial.points.transparent));
verifyFalse(testCase,isequal(trial.points.transparent,trial.points.master));
expected_master_r = apply_grouped_lut(trial.mesh.r,trial.WLUT,trial.shared, ...
    trial.config,true);
expected_master = spherical_to_points(expected_master_r,trial.mesh.theta, ...
    trial.mesh.phi);
verifyEqual(testCase,trial.points.master,expected_master,"AbsTol",1e-10);
verifyEqual(testCase,trial.results.lut_bytes, ...
    [3*trial.config.T*8;0;trial.config.T*8;trial.config.T*8;trial.config.T*8]);
for level = ["sufficient","transparent","master"]
    package = trial.client_packages.(level);
    names = string(fieldnames(package));
    verifyEqual(testCase,package.access_level,level);
    verifyEqual(testCase,numel(package.composite_DLUT),trial.config.T);
    verifyFalse(testCase,any(contains(names,"ELUT")));
    verifyFalse(testCase,any(ismember(names,["master","trans","suff"])));
end
end

function testFixedSeedsReproduceGeometryAndQuality(testCase)
config = demo_hierarchical_config();
first = run_hierarchical_trial(config);
second = run_hierarchical_trial(config);
verifyEqual(testCase,first.points,second.points);
verifyEqual(testCase,first.watermark,second.watermark);
verifyEqual(testCase,first.results(:,1:5),second.results(:,1:5));
end
~~~

Rows 1 through 5 are original, encrypted, sufficient, transparent, and master. Runtime is excluded from deterministic equality because wall-clock measurements naturally vary.

- [ ] **Step 2: Run the red test**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_hierarchical_trial.m'); assert(all([r.Passed]))"
~~~

Expected: failure naming undefined run_hierarchical_trial.

- [ ] **Step 3: Implement quality metrics**

Create hierarchical/mesh_quality_metrics.m:

~~~matlab
function metrics = mesh_quality_metrics(reference,candidate)
if ~isequal(size(reference),size(candidate))
    error("hierarchical:MetricSizeMismatch", ...
        "Reference and candidate vertices must have the same size.");
end
difference = double(candidate)-double(reference);
noise_power = sum(difference.^2,"all");
signal_power = sum(double(reference).^2,"all");
metrics.mse = mean(difference.^2,"all");
metrics.mae = mean(abs(difference),"all");
if noise_power == 0
    metrics.snr_db = Inf;
else
    metrics.snr_db = 10*log10(signal_power/noise_power);
end
end
~~~

- [ ] **Step 4: Implement one complete trial**

Create hierarchical/run_hierarchical_trial.m:

~~~matlab
function trial = run_hierarchical_trial(config)
if nargin == 0
    config = default_hierarchical_config();
end
validate_hierarchical_config(config);
previous_rng = rng;
cleanup = onCleanup(@() rng(previous_rng));
mesh = preprocess_mesh(config.mesh_path);
layers = generate_layer_luts(config.T,config.sigma,config.layer_seeds);
shared = generate_shared_material(numel(mesh.r),config);

encryption_lut = layers.master+layers.trans+layers.suff;
timer_value = tic;
r_encrypted = apply_grouped_lut(mesh.r,encryption_lut,shared,config,true);
encryption_seconds = toc(timer_value);
if any(r_encrypted <= 0)
    error("hierarchical:NonPositiveEncryptedRadius", ...
        "Reduce sigma values because encrypted radii must remain positive.");
end
points = struct("original",mesh.points,"encrypted", ...
    spherical_to_points(r_encrypted,mesh.theta,mesh.phi));

user_stream = RandStream("mt19937ar","Seed",config.user_seed);
watermark = 2*randi(user_stream,[0,1],config.L,1)-1;
WLUT = config.Delta/(4*config.S)*shared.G*watermark;
levels = ["sufficient","transparent","master"];
client_packages = struct();
watermark_accuracy = nan(5,1);
runtime_seconds = [0;encryption_seconds;zeros(3,1)];
lut_bytes = [3*config.T*8;0;config.T*8;config.T*8;config.T*8];

for level_index = 1:numel(levels)
    level = levels(level_index);
    package = build_client_package(level,layers,WLUT,shared,config);
    timer_value = tic;
    r_decrypted = apply_grouped_lut(r_encrypted,package.composite_DLUT, ...
        package.projection,package.parameters,false);
    runtime_seconds(level_index+2) = toc(timer_value);
    points.(level) = spherical_to_points(r_decrypted,mesh.theta,mesh.phi);
    [~,extracted] = detection(points.(level),config.Delta_num, ...
        shared.key_skm,shared.A,shared.index_G,shared.G,config.md, ...
        config.len_skm,config.S,config.T,shared.index_sd,config.L, ...
        mesh.connectivity,config.num_vertex_w);
    watermark_accuracy(level_index+2) = ...
        1-nnz(watermark~=extracted)/config.L;
    client_packages.(level) = package;
end

state_names = ["original";"encrypted";"sufficient";"transparent";"master"];
mse = zeros(5,1); mae = zeros(5,1); snr_db = zeros(5,1);
for state_index = 1:numel(state_names)
    q = mesh_quality_metrics(mesh.points,points.(state_names(state_index)));
    mse(state_index) = q.mse;
    mae(state_index) = q.mae;
    snr_db(state_index) = q.snr_db;
end
results = table(state_names,mse,mae,snr_db,watermark_accuracy, ...
    runtime_seconds,lut_bytes,"VariableNames", ...
    ["state","mse","mae","snr_db","watermark_accuracy", ...
     "runtime_seconds","lut_bytes"]);
trial = struct("config",config,"mesh",mesh,"layers",layers,"shared",shared, ...
    "watermark",watermark,"WLUT",WLUT,"points",points, ...
    "client_packages",client_packages,"results",results);
clear cleanup
end
~~~

- [ ] **Step 5: Run the test, diagnose, and tune only sigma values**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_hierarchical_trial.m'); disp(table(r)); assert(all([r.Passed]))"
~~~

Expected final result: both tests pass, all three clean watermark accuracies equal 1.0, and SNR follows master > transparent > sufficient > encrypted.

If the hierarchy fails, run this diagnostic:

~~~powershell
matlab -batch "addpath('hierarchical'); t=run_hierarchical_trial(demo_hierarchical_config()); disp(t.results)"
~~~

Change only the three sigma values in default_hierarchical_config.m while preserving 0 < master <= trans <= suff. Do not alter the composite equations or weaken the 1.0 accuracy assertions. If encrypted radii become nonpositive, reduce the sigma triplet.

- [ ] **Step 6: Run all tests and commit**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests'); assert(all([r.Passed]))"
git add hierarchical/mesh_quality_metrics.m hierarchical/run_hierarchical_trial.m hierarchical/tests/test_hierarchical_trial.m hierarchical/default_hierarchical_config.m
git commit -m "feat: run three-level traceable decryption trial"
~~~

Expected: every test created in Tasks 1 through 4 passes.

### Task 5: Artifacts, Documentation, and Acceptance Gate

**Files:**
- Create: hierarchical/save_hierarchical_outputs.m
- Create: hierarchical/run_hierarchical_demo.m
- Create: hierarchical/tests/test_output_artifacts.m
- Create: hierarchical/README.md
- Create or modify: .gitignore
- Create after a successful run: hierarchical/results-summary.example.md

- [ ] **Step 1: Write the failing artifact test**

Create hierarchical/tests/test_output_artifacts.m:

~~~matlab
function tests = test_output_artifacts
tests = functiontests(localfunctions);
end

function setupOnce(~)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
addpath(repo_dir,fullfile(repo_dir,"hierarchical"));
end

function testCompleteArtifactSet(testCase)
trial = run_hierarchical_trial(demo_hierarchical_config());
output_dir = string(tempname);
cleanup = onCleanup(@() rmdir(output_dir,"s"));
save_hierarchical_outputs(trial,output_dir);
expected = ["original.stl","encrypted.stl","sufficient.stl", ...
    "transparent.stl","master.stl","metrics.csv","trial.mat"];
for filename = expected
    verifyTrue(testCase,isfile(fullfile(output_dir,filename)),filename);
end
saved = load(fullfile(output_dir,"trial.mat"),"config","results", ...
    "watermark","layer_seeds");
verifyEqual(testCase,saved.results,trial.results);
verifyEqual(testCase,saved.watermark,trial.watermark);
verifyEqual(testCase,saved.layer_seeds,trial.config.layer_seeds);
clear cleanup
end
~~~

- [ ] **Step 2: Run the red test**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_output_artifacts.m'); assert(all([r.Passed]))"
~~~

Expected: failure naming undefined save_hierarchical_outputs.

- [ ] **Step 3: Implement output saving**

Create hierarchical/save_hierarchical_outputs.m:

~~~matlab
function save_hierarchical_outputs(trial,output_dir)
output_dir = string(output_dir);
if ~isfolder(output_dir)
    mkdir(output_dir);
end
states = ["original","encrypted","sufficient","transparent","master"];
for state = states
    mesh = triangulation(trial.mesh.connectivity,trial.points.(state));
    stlwrite(mesh,fullfile(output_dir,state+".stl"));
end
writetable(trial.results,fullfile(output_dir,"metrics.csv"));
config = trial.config;
results = trial.results;
watermark = trial.watermark;
layer_seeds = trial.config.layer_seeds;
save(fullfile(output_dir,"trial.mat"),"config","results","watermark","layer_seeds");
end
~~~

- [ ] **Step 4: Add the one-command demo**

Create hierarchical/run_hierarchical_demo.m:

~~~matlab
function trial = run_hierarchical_demo()
repo_dir = fileparts(fileparts(mfilename("fullpath")));
addpath(repo_dir,fullfile(repo_dir,"hierarchical"));
config = demo_hierarchical_config();
trial = run_hierarchical_trial(config);
save_hierarchical_outputs(trial,config.output_dir);
disp(trial.results);
fprintf("Saved hierarchical prototype outputs to %s\n",config.output_dir);
end
~~~

- [ ] **Step 5: Document usage and limitations**

Create hierarchical/README.md:

~~~markdown
# Hierarchical Composite LUT Prototype

This module validates three visual-access levels on top of the 2026 dual-protection
code while leaving the original main scripts unchanged.

Run from the repository root:

    addpath("hierarchical");
    trial = run_hierarchical_demo();

The demo uses jixie.stl and fixed reproducibility seeds. It writes five meshes,
metrics.csv, and trial.mat under hierarchical/results/jixie_default.

The metrics columns are state, mse, mae, snr_db, watermark_accuracy,
runtime_seconds, and lut_bytes. Rows are original, encrypted, sufficient,
transparent, and master.

Fixed MATLAB seeds are not cryptographic keys. SHA-3/AES key derivation, secure
client delivery, attack sweeps, and multi-object publication experiments are
outside this prototype.
~~~

Add exactly this line to .gitignore:

~~~gitignore
hierarchical/results/
~~~

- [ ] **Step 6: Run artifact and full tests**

Run:

~~~powershell
matlab -batch "r=runtests('hierarchical/tests'); assert(all([r.Passed]))"
~~~

Expected: all tests pass and temporary output cleanup succeeds.

- [ ] **Step 7: Run the demo and retain its actual table**

Run:

~~~powershell
matlab -batch "addpath('hierarchical'); t=run_hierarchical_demo(); assert(all(t.results.watermark_accuracy(3:5)==1))"
~~~

Expected: five table rows are printed and seven files appear under hierarchical/results/jixie_default.

- [ ] **Step 8: Write the acceptance record using the printed values**

Create hierarchical/results-summary.example.md containing:

- Mesh name and vertex count: jixie.stl, 8614.
- The exact passing sigma triplet.
- The exact layer, shared, and user seeds.
- A seven-column Markdown table transcribed from trial.results.
- The exact main_clip.m success_rate from Step 9.
- A final PASS statement only when all watermark accuracies are 1.0 and SNR ordering passes.

Do not write estimated or rounded-to-zero values when MATLAB printed more precision. Verify every table number against metrics.csv.

- [ ] **Step 9: Run the unchanged baseline regression**

Run:

~~~powershell
matlab -batch "main_clip"
~~~

Expected: success_rate is approximately 0.9998. Record the exact output in the acceptance record; do not edit main_clip.m.

- [ ] **Step 10: Verify baseline files are untouched**

Run:

~~~powershell
git diff -- main.m main_clip.m main_visual.m main_noise.m main_noise_clip.m main_effiency.m ELUT_Gen.m SKm_Gen.m SD_gen.m water_embed_c.m detection.m
~~~

Expected: no output.

- [ ] **Step 11: Run a clean-path final verification**

Run:

~~~powershell
matlab -batch "restoredefaultpath; addpath(pwd); addpath('hierarchical'); r=runtests('hierarchical/tests'); assert(all([r.Passed]))"
git diff --check
git status --short
~~~

Expected: all tests pass, no whitespace errors, and status lists only the hierarchical module, its documentation/tests, and .gitignore.

- [ ] **Step 12: Commit outputs infrastructure and acceptance record**

Run:

~~~powershell
git add .gitignore hierarchical/save_hierarchical_outputs.m hierarchical/run_hierarchical_demo.m hierarchical/tests/test_output_artifacts.m hierarchical/README.md hierarchical/results-summary.example.md
git commit -m "test: record hierarchical prototype acceptance"
~~~

## Final Acceptance Checklist

- [ ] One encrypted radius vector is reused for all three levels.
- [ ] water_embed_c is called only during encryption.
- [ ] Each level uses exactly one call to apply_grouped_lut with one composite DLUT.
- [ ] Client packages contain no individual ELUT or pure cancellation LUT.
- [ ] All three clean watermark accuracies are exactly 1.0 on jixie.stl.
- [ ] SNR is master > transparent > sufficient > encrypted; MSE and MAE show reverse quality ordering.
- [ ] Fixed seeds reproduce LUTs, material, vertices, watermark bits, and quality metrics; runtime is measured but not compared for equality.
- [ ] Five STL files, metrics.csv, and trial.mat are generated.
- [ ] Original baseline source files have no diff.
- [ ] main_clip.m retains its established success rate.
- [ ] SHA-3/AES key derivation remains deferred until this gate passes.
