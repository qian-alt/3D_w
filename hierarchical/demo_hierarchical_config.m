function config = demo_hierarchical_config()
%DEMO_HIERARCHICAL_CONFIG Public inputs for teaching and reproducibility.
% These published NIST values provide no confidentiality. Do not use them
% as owner credentials in a robust trial.
config = default_hierarchical_config();
config.master_key_hex = ...
    "603deb1015ca71be2b73aef0857d7781" + ...
    "1f352c073b6108d72d9810a30914dff4";
config.master_iv_hex = "000102030405060708090a0b0c0d0e0f";
end
