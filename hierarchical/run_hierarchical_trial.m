function trial = run_hierarchical_trial(config)
if nargin == 0
    error("hierarchical:MissingOwnerCredentials", ...
        "Provide one config with an explicit owner key and IV.");
elseif nargin ~= 1
    error("hierarchical:InvalidConfig", ...
        "Expected exactly one config struct.");
end

previous_rng = rng;
rng_cleanup = onCleanup(@() rng(previous_rng));

validate_hierarchical_config(config);

mesh = preprocess_mesh(config.mesh_path);
key_ring = Key_3L_Gen(mesh.r, config.master_key_hex, ...
    config.master_iv_hex);
layers = generate_layer_luts(config.T, config.sigma, key_ring);
shared = generate_shared_material(numel(mesh.r), config);
encryption_lut = layers.master + layers.trans + layers.suff;

encryption_timer = tic;
try
    r_encrypted = apply_grouped_lut( ...
        mesh.r, encryption_lut, shared, config, true);
catch exception
    if exception.identifier == "hierarchical:InvalidProjectionInput"
        error("hierarchical:InvalidTrialState", ...
            "Encryption produced a nonfinite trial state.");
    end
    rethrow(exception);
end
encryption_runtime = toc(encryption_timer);
if any(~isfinite(r_encrypted))
    error("hierarchical:InvalidTrialState", ...
        "Encrypted radii must be finite.");
end
if any(r_encrypted <= 0)
    error("hierarchical:NonPositiveEncryptedRadius", ...
        "Encrypted radii must be positive.");
end

points = struct();
radii = struct();
radii.original = mesh.r;
radii.encrypted = r_encrypted;
points.original = mesh.points;
points.encrypted = spherical_to_points( ...
    r_encrypted, mesh.theta, mesh.phi);

watermark_stream = RandStream( ...
    "mt19937ar", "Seed", config.user_seed);
watermark = 2 * randi( ...
    watermark_stream, [0, 1], config.L, 1) - 1;
WLUT = config.Delta / (4 * config.S) * shared.G * watermark;

levels = ["sufficient", "transparent", "master"];
client_packages = struct();
runtime_seconds = [0; encryption_runtime; zeros(3, 1)];
watermark_accuracy = [NaN; NaN; zeros(3, 1)];
for level_index = 1:numel(levels)
    level = levels(level_index);
    package = build_client_package( ...
        level, layers, WLUT, shared, config);

    decryption_timer = tic;
    try
        r_decrypted = apply_grouped_lut( ...
            r_encrypted, package.composite_DLUT, ...
            package.projection, package.parameters, false);
    catch exception
        if exception.identifier == "hierarchical:InvalidProjectionInput"
            error("hierarchical:InvalidTrialState", ...
                "Decryption produced a nonfinite trial state.");
        end
        rethrow(exception);
    end
    runtime_seconds(level_index + 2) = toc(decryption_timer);

    if any(~isfinite(r_decrypted))
        error("hierarchical:InvalidTrialState", ...
            "Decrypted radii must be finite.");
    end
    if any(r_decrypted <= 0)
        error("hierarchical:NonPositiveDecryptedRadius", ...
            "Decrypted radii must be positive.");
    end
    radii.(level) = r_decrypted;
    points.(level) = spherical_to_points( ...
        r_decrypted, mesh.theta, mesh.phi);
    [~, extracted] = detection(points.(level), ...
        config.Delta_num, shared.key_skm, shared.A, ...
        shared.index_G, shared.G, config.md, config.len_skm, ...
        config.S, config.T, shared.index_sd, config.L, ...
        mesh.connectivity, config.num_vertex_w);
    watermark_accuracy(level_index + 2) = ...
        1 - nnz(watermark ~= extracted) / config.L;
    client_packages.(level) = package;
end

states = ["original"; "encrypted"; levels'];
mse = zeros(5, 1);
mae = zeros(5, 1);
snr_db = zeros(5, 1);
for state_index = 1:numel(states)
    metrics = mesh_quality_metrics( ...
        points.original, points.(states(state_index)));
    mse(state_index) = metrics.mse;
    mae(state_index) = metrics.mae;
    snr_db(state_index) = metrics.snr_db;
end
bytes_per_lut = double(config.T) * 8;
lut_bytes = zeros(5, 1);
lut_bytes([1, 3:5]) = [3 * bytes_per_lut; ...
    repmat(bytes_per_lut, 3, 1)];
results = table(states, mse, mae, snr_db, watermark_accuracy, ...
    runtime_seconds, lut_bytes, 'VariableNames', ...
    {'state', 'mse', 'mae', 'snr_db', 'watermark_accuracy', ...
    'runtime_seconds', 'lut_bytes'});

trial = struct("config", config, "mesh", mesh, "key_ring", key_ring, ...
    "layers", layers, "shared", shared, "watermark", watermark, "WLUT", WLUT, ...
    "radii", radii, "points", points, ...
    "client_packages", client_packages, ...
    "results", results);
clear rng_cleanup
end
