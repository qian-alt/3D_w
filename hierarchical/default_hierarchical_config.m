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
config.sigma = struct("master", 0.05, "trans", 0.05, "suff", 50);
config.master_key_hex = ...
    "603deb1015ca71be2b73aef0857d7781" + ...
    "1f352c073b6108d72d9810a30914dff4";
config.master_iv_hex = "000102030405060708090a0b0c0d0e0f";
config.shared_seed = 2101;
config.user_seed = 3101;
config.output_dir = fullfile(repo_dir, "hierarchical", "results", ...
    "jixie_default");
end
