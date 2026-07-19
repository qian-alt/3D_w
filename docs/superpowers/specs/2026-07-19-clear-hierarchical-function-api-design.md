# Clear Hierarchical Function API Design

## 1. Purpose

Refactor the hierarchical composite-LUT prototype so its MATLAB file layout
resembles the original research code: one clearly named function per algorithm
step. A student should be able to understand the full workflow by reading the
function names and the short orchestration in `run_hierarchical_trial.m`.

This is a behavior-preserving refactor. It does not change the three-layer LUT
algebra, random seeds, sigma values, client boundary, metrics, generated files,
or original baseline code.

## 2. Placement and Compatibility

All new functions live in `hierarchical/` and use a common `Hier_` prefix so
they appear together in MATLAB's file browser. Original files such as
`SD_gen.m`, `SKm_Gen.m`, `water_embed_c.m`, and `detection.m` remain unchanged.

Existing validated lower-level functions remain in place. The new functions
form a readable algorithm-facing API over those lower-level operations instead
of duplicating their matrix calculations or validation logic.

## 3. New Algorithm-Facing Functions

### `Hier_ELUT_Gen.m`

Interface:

```matlab
[layers, encryption_lut] = Hier_ELUT_Gen(config)
```

Responsibilities:

- Generate deterministic `E_master`, `E_trans`, and `E_suff` through
  `generate_layer_luts`.
- Return their sum as `encryption_lut`.
- Reject malformed layer parameters through the existing validation path.

### `Hier_Shared_Gen.m`

Interface:

```matlab
shared = Hier_Shared_Gen(num_vertices, config)
```

Responsibilities:

- Generate the common `G`, `index_G`, `SD_w`, `A`, `index_sd`, `key_skm`,
  `delta`, `index_th`, and grouping counts.
- Preserve the requirement that all three ELUT layers use the same projection
  and SKm structure.
- Delegate generation to `generate_shared_material`.

### `Hier_Encrypt.m`

Interface:

```matlab
[r_encrypted, runtime_seconds] = ...
    Hier_Encrypt(r_original, encryption_lut, shared, config)
```

Responsibilities:

- Apply the summed encryption LUT once through `apply_grouped_lut`.
- Enable zero-message ST-DM correction only for this encryption call.
- Measure encryption latency.
- Reject nonfinite or nonpositive encrypted radii.

### `Hier_WLUT_Gen.m`

Interface:

```matlab
[watermark, WLUT] = Hier_WLUT_Gen(shared, config)
```

Responsibilities:

- Generate a deterministic `L`-element `-1/+1` user watermark from
  `config.user_seed` without changing the caller's global RNG state.
- Compute `WLUT = Delta/(4*S) * G * watermark`.
- Validate the watermark alphabet and WLUT dimensions.

### `Hier_DLUT_Gen.m`

Interface:

```matlab
package = Hier_DLUT_Gen(access_level, layers, WLUT, shared, config)
```

Responsibilities:

- Generate the approved personalized composite DLUT for `sufficient`,
  `transparent`, or `master` access.
- Return the existing minimal client package produced by
  `build_client_package`.
- Never expose individual ELUTs, layer seeds, owner-only dither, detector
  matrices, or terminal owner keys.

The formulas remain:

```text
D_suff   = -E_suff + W_user
D_trans  = -(E_suff + E_trans) + W_user
D_master = -(E_suff + E_trans + E_master) + W_user
```

### `Hier_Decrypt.m`

Interface:

```matlab
[r_decrypted, runtime_seconds] = ...
    Hier_Decrypt(r_encrypted, package)
```

Responsibilities:

- Apply exactly one composite DLUT using only material contained in the client
  package.
- Disable zero-message ST-DM correction during decryption.
- Measure decryption latency.
- Reject nonfinite or nonpositive decrypted radii.

### `Hier_Detect.m`

Interface:

```matlab
[accuracy, extracted] = ...
    Hier_Detect(points, watermark, shared, mesh, config)
```

Responsibilities:

- Call the unchanged baseline `detection.m` with owner-side detection material.
- Validate the extracted watermark length and alphabet.
- Return `1 - nnz(watermark ~= extracted)/L`.

## 4. Orchestration After Refactoring

`run_hierarchical_trial.m` remains the complete experiment entry point, but its
main body reads as the algorithm sequence:

```matlab
mesh = preprocess_mesh(config.mesh_path);
[layers, encryption_lut] = Hier_ELUT_Gen(config);
shared = Hier_Shared_Gen(numel(mesh.r), config);
[r_encrypted, encryption_runtime] = ...
    Hier_Encrypt(mesh.r, encryption_lut, shared, config);
[watermark, WLUT] = Hier_WLUT_Gen(shared, config);

for level = ["sufficient", "transparent", "master"]
    package = Hier_DLUT_Gen(level, layers, WLUT, shared, config);
    [r_decrypted, decryption_runtime] = ...
        Hier_Decrypt(r_encrypted, package);
    accuracy = Hier_Detect(points, watermark, shared, mesh, config);
end
```

Geometry reconstruction, result-table assembly, output saving, and public
return fields remain in the existing orchestration because they summarize the
whole trial rather than one cryptographic step.

## 5. Function Documentation Style

Each new file starts with a concise MATLAB help block containing:

- one sentence describing the algorithm step;
- named input descriptions;
- named output descriptions;
- the relevant formula when the function implements one.

Comments explain research-specific behavior such as shared SKm or one-time
zero-message correction. They do not repeat self-explanatory assignments.

## 6. Error Handling

- Wrapper functions preserve named errors from existing lower-level functions.
- Encryption and decryption explicitly reject nonfinite and nonpositive radii.
- `Hier_WLUT_Gen` accepts only a complete shared `G` matrix and valid positive
  `L`, `T`, `S`, `Delta`, and user seed values.
- `Hier_DLUT_Gen` accepts only the three defined access levels.
- `Hier_Decrypt` must not silently read owner-side fields outside the client
  package.
- `Hier_Detect` treats a wrong but well-formed extracted watermark as an
  accuracy result, while malformed detector output is an error.

## 7. Testing Strategy

Add `hierarchical/tests/test_clear_hierarchical_api.m` with focused tests that
prove:

1. `Hier_ELUT_Gen` equals the existing deterministic layer generation and sum.
2. `Hier_Shared_Gen` equals the existing shared-material generation and
   preserves caller RNG state.
3. `Hier_Encrypt` equals the current owner encryption path.
4. `Hier_WLUT_Gen` is deterministic, returns only `-1/+1`, and preserves caller
   RNG state.
5. `Hier_DLUT_Gen` returns each exact approved formula and retains the client
   secrecy boundary.
6. `Hier_Decrypt` reproduces the current single-pass client result without
   owner ELUT fields.
7. `Hier_Detect` reproduces baseline extraction accuracy.
8. Changing only `user_seed` leaves encrypted geometry unchanged but changes
   the user watermark.

Run the existing test suite unchanged as a regression gate. The final gate is:

- all old and new MATLAB tests pass from a clean MATLAB path;
- all three default clean watermark accuracies remain exactly `1.0`;
- default geometry and non-runtime metrics remain unchanged;
- MATLAB Code Analyzer reports no issues in the new files;
- original baseline source files have no diff;
- `main_clip.m` retains its established stochastic success rate.

## 8. Out of Scope

- SHA-3 or KDF-based replacement of the fixed reproducibility seeds.
- Changes to the three-level formulas or sigma tuning.
- New attacks, meshes, baselines, or publication claims.
- Moving hierarchical files into the repository root.
- Removing the existing robust lower-level functions.
