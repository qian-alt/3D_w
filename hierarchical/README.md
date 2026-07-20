# Hierarchical Composite LUT Prototype

This module demonstrates three traceable visual-access levels on top of the
2026 dual-protection code. The original `main*.m` scripts and supporting
baseline MATLAB functions remain unchanged.

## Configuration modes

`default_hierarchical_config()` is a non-secret parameter template. It sets
mesh, LUT, projection, seed, and output parameters, but deliberately leaves
`master_key_hex` and `master_iv_hex` blank. A robust trial requires the owner
to supply both credentials explicitly; `run_hierarchical_trial()` with no
arguments raises `hierarchical:MissingOwnerCredentials`.

Load a fresh 64-hex-character key and 32-hex-character IV from an owner-controlled
secret source before starting a robust trial. For example:

```matlab
config = default_hierarchical_config();
config.master_key_hex = string(getenv("HIERARCHICAL_MASTER_KEY_HEX"));
config.master_iv_hex = string(getenv("HIERARCHICAL_MASTER_IV_HEX"));
assert(strlength(config.master_key_hex) == 64);
assert(strlength(config.master_iv_hex) == 32);
trial = run_hierarchical_trial(config);
```

Generate and protect those values outside the repository with an appropriate
cryptographically secure credential process. Do not commit them.

`demo_hierarchical_config()` starts from the same parameter template and adds
published NIST key/IV values. Those values exist only for deterministic
teaching and reproducibility and provide no confidentiality. From the
repository root, run the demo with:

```matlab
addpath("hierarchical");
trial = run_hierarchical_demo();
```

With no argument, `run_hierarchical_demo()` uses
`demo_hierarchical_config()`. It also accepts one supplied runnable config.

## Student-facing original-style script

From the repository root, run:

```matlab
run("hierarchical/main_hierarchical.m")
```

This script follows the original `main.m` style and leaves the three ELUTs,
the root key/IV inputs, the object-bound hierarchical key ring and its visible
derived fields, `G`/`index_G`, projection materials `SD_w`/`A`/`index_sd`,
SKm keys, `delta`, the vertex permutation, the watermark and `WLUT`, three
composite DLUTs, encrypted/decrypted radii and points, extracted watermarks
and accuracies, and the metrics table in the current MATLAB workspace. Use
`main_hierarchical.m` for line-by-line study and debugging; use
`run_hierarchical_demo()` for compact, validated programmatic execution and
saving. By default, outputs go to `hierarchical/results/jixie_default`; files
are staged before the managed output set is replaced.

The demo reads `jixie.stl` and writes exactly seven files under
`hierarchical/results/jixie_default`:

- `original.stl`
- `encrypted.stl`
- `sufficient.stl`
- `transparent.stl`
- `master.stl`
- `metrics.csv`
- `trial.mat`

`trial.mat` is the shareable, redacted record. It contains only `public_config`
and `results`; it excludes the raw watermark, all seeds and keys, LUTs, client
packages, mesh coordinates, and absolute host paths. The `metrics.csv` schema
is ordered as `state`, `mse`, `mae`, `snr_db`, `watermark_accuracy`,
`runtime_seconds`, and `lut_bytes`. Its rows are ordered as `original`,
`encrypted`, `sufficient`, `transparent`, and `master`.

The final layer standard deviations are `master = 0.05`, `trans = 0.05`, and
`suff = 50`. Owner-supplied 256-bit root keys and 128-bit root IVs live in
`config.master_key_hex` and `config.master_iv_hex`; they derive an object-bound
three-level key ring after mesh preprocessing. The non-secret reproducibility
controls remain `config.shared_seed = 2101` for shared material and
`config.user_seed = 3101` for the watermark.

Each `runtime_seconds` value is one observed per-trial latency sample. These
values are not comparative benchmarks and are expected to vary between runs.
The fixed MATLAB seeds are reproducibility controls, not cryptographic keys.
Both seeds, the configured root key/IV, and the derived key ring are
deliberately omitted from the shareable result artifact. This redaction limits
artifact disclosure; it does not make the published demo key/IV secret or
provide confidentiality to demo/main runs.

Client packages contain one composite DLUT and only the projection material
needed by that access level. They omit individual ELUTs, `G`, `A`, `delta`,
and owner-side key-ring material. Secure client delivery, attack evaluation,
and a multi-object study are outside this prototype.
