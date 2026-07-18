function trial = run_hierarchical_demo()
hierarchical_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(hierarchical_dir);
caller_path = path;
path_cleanup = onCleanup(@() path(caller_path));
addpath(repo_dir, hierarchical_dir);

config = default_hierarchical_config();
trial = run_hierarchical_trial(config);
save_hierarchical_outputs(trial, config.output_dir);
disp(trial.results);
fprintf("Saved hierarchical prototype outputs to %s\n", ...
    config.output_dir);
clear path_cleanup
end
