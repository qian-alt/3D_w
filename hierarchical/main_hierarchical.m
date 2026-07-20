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

%% PUBLIC DEMONSTRATION CREDENTIALS - NOT SECRETS
% These published NIST values exist only for teaching and reproducibility.
% They provide no confidentiality and must not be used for robust trials.
master_key_hex = ...
    "603deb1015ca71be2b73aef0857d7781" + ...
    "1f352c073b6108d72d9810a30914dff4";
master_iv_hex = "000102030405060708090a0b0c0d0e0f";
shared_seed = 2101;
user_seed = 3101;
mesh_path = fullfile(repo_dir, "jixie.stl");
output_dir = fullfile(hierarchical_dir, "results", "jixie_default");
output_override = string(getenv("HIERARCHICAL_OUTPUT_DIR"));
using_output_override = strlength(output_override) > 0;
if using_output_override
    if isfile(output_override) || isfolder(output_override)
        error("hierarchical:UnsafeOutputOverride", ...
            "HIERARCHICAL_OUTPUT_DIR must name a nonexisting path.");
    end
    output_dir = output_override;
end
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
config.master_key_hex = master_key_hex;
config.master_iv_hex = master_iv_hex;
config.shared_seed = shared_seed;
config.user_seed = user_seed;
config.output_dir = output_dir;
validate_hierarchical_config(config);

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

%% Generate SHA-3 hierarchical key ring.
key_ring = Key_3L_Gen(r, master_key_hex, master_iv_hex);
K_master = key_ring.K_master;
K_trans = key_ring.K_trans;
K_suff = key_ring.K_suff;
IV_master = key_ring.IV_master;
IV_trans = key_ring.IV_trans;
IV_suff = key_ring.IV_suff;
B0_master = key_ring.B0_master;
B0_trans = key_ring.B0_trans;
C0_master = key_ring.C0_master;
C0_trans = key_ring.C0_trans;

%% Generate three E-LUTs
[ELUT_master, ELUT_trans, ELUT_suff] = ELUT_3L_Gen( ...
    sigma_master, sigma_trans, sigma_suff, T, key_ring);
ELUT_sum = ELUT_master + ELUT_trans + ELUT_suff;

%% Generate G and index_G
rng(shared_seed, "twister");
[G, index_G] = G_Gen(T, L, S);

%% Generate projection directions
length_vertex = numel(r);
if length_vertex < num_vertex_w
    error("hierarchical:MeshTooSmall", ...
        "Mesh must contain at least num_vertex_w vertices.");
end
repeat_t = floor(length_vertex / num_vertex_w);
[SD_w, A, index_sd] = SD_gen(num_vertex_w, md, len_skm);

%% Generate SKm keys, delta and vertex permutation
key_skm = randi([1, 1000000], repeat_t + 3, 1);
rng(key_skm(repeat_t + 3), "twister");
delta = Delta * rand(len_skm, repeat_t) - Delta / 2;
rng(key_skm(repeat_t + 2), "twister");
index_th = randperm(length_vertex);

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
w_suff = w_suff(:);
w_trans = w_trans(:);
w_master = w_master(:);
for extracted_watermark = {w_suff, w_trans, w_master}
    candidate = extracted_watermark{1};
    valid_watermark = isnumeric(candidate) && isreal(candidate) && ...
        numel(candidate) == L && all(isfinite(candidate)) && ...
        all(ismember(candidate, [-1, 1]));
    if ~valid_watermark
        error("hierarchical:InvalidExtractedWatermark", ...
            "Extracted watermarks must contain L finite -1/+1 values.");
    end
end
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
    runtime_seconds, lut_bytes, 'VariableNames', ...
    {'state', 'mse', 'mae', 'snr_db', 'watermark_accuracy', ...
    'runtime_seconds', 'lut_bytes'});
disp(results);

%% Save results
mesh_for_output = struct("connectivity", ConnectivityList);
trial_for_output = struct("config", config, "mesh", mesh_for_output, ...
    "points", points, "results", results, "watermark", w);
if using_output_override
    save_hierarchical_outputs(trial_for_output, output_dir, false);
else
    save_hierarchical_outputs(trial_for_output, output_dir);
end
