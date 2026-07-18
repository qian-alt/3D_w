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
config.sigma = struct("master", 0.005, "trans", 0.05, "suff", 50);
config.layer_seeds = struct("master", 1101, "trans", 1102, "suff", 1103);
config.shared_seed = 2101;
config.user_seed = 3101;
config.output_dir = fullfile(repo_dir, "hierarchical", "results", ...
    "jixie_default");
end
