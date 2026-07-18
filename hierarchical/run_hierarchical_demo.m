function trial = run_hierarchical_demo(config)
hierarchical_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(hierarchical_dir);
caller_path = path;
path_cleanup = onCleanup(@() path(caller_path));
addpath(repo_dir, hierarchical_dir);

if nargin == 0
    config = default_hierarchical_config();
elseif nargin ~= 1
    error("hierarchical:InvalidConfig", ...
        "Expected zero arguments or one config struct.");
end
trial = run_hierarchical_trial(config);
save_hierarchical_outputs(trial, config.output_dir);
disp(trial.results);
fprintf("Saved hierarchical prototype outputs to %s\n", ...
    config.output_dir);
clear path_cleanup
end
