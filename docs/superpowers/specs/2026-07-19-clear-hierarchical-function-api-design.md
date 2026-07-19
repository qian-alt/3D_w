# Original-Style Hierarchical MATLAB Demo Design

## 1. Purpose

Add a student-facing implementation of the three-level composite-LUT prototype
that follows the style of the original MATLAB research code. One script shows
the complete algorithm in execution order, while small `*_Gen.m` functions
generate individual algorithm materials such as LUTs and mapping matrices.

The new code must make intermediate variables visible in the MATLAB workspace
for line-by-line study, debugging, screenshots, and research reporting.

This is a behavior-preserving addition. It does not replace the tested
`run_hierarchical_trial.m` workflow, change the three-level formulas, retune
parameters, or modify original baseline files.

## 2. Placement

All new files live in `hierarchical/`:

```text
hierarchical/main_hierarchical.m
hierarchical/ELUT_3L_Gen.m
hierarchical/G_Gen.m
hierarchical/WLUT_Gen.m
hierarchical/DLUT_3L_Gen.m
```

The teaching script directly reuses these original root-level functions:

```text
ELUT_Gen.m
SD_gen.m
SKm_Gen.m
SKm_w_Gen.m
water_embed_c.m
detection.m
Dire_corr.m
```

The existing robust functions under `hierarchical/` remain available for
validation, automated tests, artifact saving, and result comparison.

## 3. Main Teaching Script

`main_hierarchical.m` is a MATLAB script, not a function. It starts with
`clc; clear;` and uses `%%` sections matching the original `main.m` style:

```text
%% Parameters
%% Load 3D object
%% PCA preprocessing
%% Spherical coordinates
%% Generate three E-LUTs
%% Generate G and index_G
%% Generate projection directions
%% Generate SKm keys, delta and vertex permutation
%% One-time encryption
%% Generate user watermark and W-LUT
%% Generate three composite D-LUTs
%% Sufficient-level decryption
%% Transparent-level decryption
%% Master-level decryption
%% Watermark detection
%% Quality evaluation
%% Save results
```

The script keeps research variables in the base workspace, including:

```text
ELUT_master, ELUT_trans, ELUT_suff, ELUT_sum
G, index_G, SD_w, A, index_sd
key_skm, delta, index_th
w, WLUT
DLUT_suff, DLUT_trans, DLUT_master
r_e, r_d_suff, r_d_trans, r_d_master
Points_e, Points_d_suff, Points_d_trans, Points_d_master
accuracy_suff, accuracy_trans, accuracy_master
results
```

The script uses deterministic default seeds and the same `jixie.stl`
configuration as the tested prototype. Before shared-material generation it
sets `rng(shared_seed, "twister")` once, then generates `G`, `SD_w`, and group
keys consecutively from that active stream, matching the original code and the
tested prototype exactly.

## 4. Generator Functions

### `ELUT_3L_Gen.m`

Interface:

```matlab
[ELUT_master, ELUT_trans, ELUT_suff] = ...
    ELUT_3L_Gen(sigma_master, sigma_trans, sigma_suff, T, ...
    seed_master, seed_trans, seed_suff)
```

Responsibilities:

- Validate `0 < sigma_master <= sigma_trans <= sigma_suff`.
- Validate `T` and three distinct supported RNG seeds.
- Generate each layer deterministically using an independent `RandStream`.
- Preserve the caller's global RNG state.
- Return three finite `T`-by-1 Gaussian ELUTs.

The generated values must equal the existing `generate_layer_luts` output for
the same default configuration.

### `G_Gen.m`

Interface:

```matlab
[G, index_G] = G_Gen(T, L, S)
```

Responsibilities:

- Generate the one-hot `T`-by-`L` mapping matrix used by the original code.
- Return `index_G`, where `index_G(i)` is the active column of row `i`.
- Repeat generation until every watermark bit has at least `S` assigned LUT
  positions.
- Consume the active MATLAB random stream exactly like the original inline
  loop. The teaching script is responsible for setting `shared_seed` before
  this call so the following `SD_gen` call continues the same stream.

### `WLUT_Gen.m`

Interface:

```matlab
[w, WLUT] = WLUT_Gen(L, Delta, S, G, user_seed)
```

Responsibilities:

- Generate an `L`-by-1 user watermark containing only `-1/+1`.
- Compute `WLUT = Delta/(4*S) * G * w`.
- Validate that `G` has `L` columns and return a finite WLUT.
- Generate deterministically without changing the caller's global RNG state.

### `DLUT_3L_Gen.m`

Interface:

```matlab
[DLUT_suff, DLUT_trans, DLUT_master] = ...
    DLUT_3L_Gen(ELUT_master, ELUT_trans, ELUT_suff, WLUT)
```

Responsibilities:

- Validate four equal-length finite column vectors.
- Generate the three approved personalized composite DLUTs:

```text
DLUT_suff   = -ELUT_suff + WLUT
DLUT_trans  = -(ELUT_suff + ELUT_trans) + WLUT
DLUT_master = -(ELUT_suff + ELUT_trans + ELUT_master) + WLUT
```

## 5. Explicit Projection and Index Steps

Projection-direction generation appears directly in the script:

```matlab
[SD_w, A, index_sd] = SD_gen(num_vertex_w, md, len_skm);
```

Its outputs retain the original meaning:

- `SD_w`: complete orthogonal projection-direction matrix;
- `A`: selected watermark projection directions;
- `index_sd`: columns of `SD_w` used by `A`.

Every full encryption and decryption group calls the unchanged original index
generator explicitly:

```matlab
SKm = SKm_Gen(index_G, md, len_skm, S, T, L, key_skm(group));
```

The unchanged `detection.m` continues to call `SKm_w_Gen.m` for the selected
watermark directions. The teaching script does not duplicate these algorithms.

## 6. Encryption and Decryption Flow

The script computes:

```matlab
ELUT_sum = ELUT_master + ELUT_trans + ELUT_suff;
```

It then follows the original nested-loop structure for full vertex groups and
the remainder group. During encryption only, each full group adds the
zero-message ST-DM correction returned by `water_embed_c`.

The same encrypted radius vector `r_e` is reused for all three access levels.
Each access level applies exactly one corresponding composite DLUT. Decryption
does not call `water_embed_c`.

For clarity, repeated group loops may use a short local script section or the
existing tested projection helper only if the visible script still shows the
inputs `DLUT`, `SKm`, `SD_w`, and target radius vector for each access level.
The preferred implementation mirrors the original loops directly.

## 7. Detection, Metrics, and Outputs

After reconstructing the three point sets, the script calls unchanged
`detection.m` three times and computes:

```matlab
accuracy = 1 - nnz(w ~= extracted) / L;
```

The script calculates MSE, MAE, SNR, runtime, and LUT bytes using the existing
metric definition. It creates a `results` table with rows:

```text
original, encrypted, sufficient, transparent, master
```

The script saves the same seven managed artifacts through the existing safe
output path or an equivalent call to `save_hierarchical_outputs`:

```text
original.stl
encrypted.stl
sufficient.stl
transparent.stl
master.stl
metrics.csv
trial.mat
```

Generated result files remain ignored by Git.

## 8. Error Handling

- Generator functions reject malformed dimensions, nonfinite values, invalid
  sigma ordering, unsupported seeds, and inconsistent LUT lengths.
- The script stops if any encrypted or decrypted radius is nonfinite or
  nonpositive.
- Extracted watermarks with the wrong length are treated as malformed output.
- A well-formed but incorrect extracted watermark produces a lower accuracy,
  not an exception.
- Output validation and rollback remain delegated to the tested saving layer.

## 9. Testing Strategy

Add `hierarchical/tests/test_original_style_demo.m` to prove:

1. `ELUT_3L_Gen` equals the existing three-layer ELUT generator.
2. `G_Gen` creates a valid one-hot matrix with at least `S` assignments per bit.
3. `WLUT_Gen` returns deterministic `-1/+1` watermarks and the exact formula.
4. `DLUT_3L_Gen` returns all three exact formulas.
5. `ELUT_3L_Gen` and `WLUT_Gen` preserve caller RNG state, while `G_Gen`
   advances the explicitly seeded shared stream as the original algorithm does.
6. Running `main_hierarchical.m` leaves the documented intermediate variables
   in its workspace.
7. Script geometry and non-runtime metrics equal `run_hierarchical_trial` within
   the existing numerical tolerance.
8. All three clean watermark accuracies remain exactly `1.0`.

Final regression requirements:

- all existing and new MATLAB tests pass from a clean MATLAB path;
- MATLAB Code Analyzer reports no issues in the new generator functions;
- original root-level baseline source files have no diff;
- unchanged `main_clip.m` retains its established stochastic success rate.

## 10. Out of Scope

- Replacing fixed seeds with SHA-3 or a formal KDF.
- Changing the three-level formulas or sigma values.
- Moving new files into the repository root.
- Removing or weakening the existing robust hierarchical implementation.
- New attack experiments, meshes, comparisons, or publication claims.
