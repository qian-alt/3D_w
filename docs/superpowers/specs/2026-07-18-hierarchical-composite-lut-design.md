# Hierarchical Composite LUT Prototype Design

## 1. Purpose

Extend the 2026 3D dual-protection MATLAB code with a functional three-level visual-access prototype. One encrypted 3D object must support three personalized decryption results:

- `sufficient`: recognizable but strongly distorted;
- `transparent`: clearer but still visually protected;
- `master`: visually close to the original object.

Every decrypted result must contain exactly one instance of the authorized user's ST-DM watermark. The prototype validates the coupling between hierarchical visual access and traceable decryption before cryptographic key-chain integration.

## 2. Scope

### In Scope

- Three independent encryption LUTs controlled by three `sigma_E` values.
- One common projection and indexing structure across the three layers.
- One encrypted 3D object shared by all access levels.
- One composite, user-specific decryption LUT for each access level.
- Clean-condition watermark extraction for all three access levels.
- Deterministic seeds and reproducible outputs.
- Visual-quality, watermark-accuracy, runtime, and storage measurements.

### Out of Scope

- SHA-3 implementation of the 2023 key ring.
- AES or protected delivery of personalized decryption LUTs.
- Claims of cryptographic security for fixed MATLAB random seeds.
- Attack sweeps, multi-object evaluation, and publication-scale statistics.
- Changes to the original `main*.m` baseline scripts.

The 2023 key ring will be designed separately after this prototype passes. This prevents key-distribution choices from hiding errors in the three-layer LUT algebra.

## 3. Existing Baseline Mapping

The prototype preserves the following 2026-paper relationships:

```text
ELUT_Gen(sigma_E, T)            -> encryption LUT E
SKm_Gen(...)                    -> indices selecting LUT entries
water_embed_c(r, A, Delta, d)   -> zero-message ST-DM pre-quantization
WLUT = Delta/(4*S) * G * w      -> user watermark LUT W_u
DLUT = -ELUT + WLUT             -> personalized decryption LUT D_u
detection(...)                  -> watermark extraction
```

`sigma_E` controls encryption distortion. `Delta = 10 / Delta_num` controls watermark embedding strength and remains common to all access levels.

## 4. Mathematical Design

Let the three independent encryption LUTs be:

```text
E_master, E_trans, E_suff
```

Their configured strengths satisfy:

```text
0 < sigma_master <= sigma_trans <= sigma_suff
```

The three LUTs use the same `G`, `SD_w`, `A`, `index_sd`, vertex permutation, and `SKm` indices. This common linear operator allows multiple LUTs to be summed before embedding.

For a radial-coordinate group `r`, define `P(E)` as the existing LUT projection operation performed by `SKm_Gen`, `SD_w`, and the inner `S`-entry sum. Define `Q0(r)` as the correction returned by `water_embed_c`.

The owner encrypts once:

```text
r_encrypted = r + P(E_master + E_trans + E_suff) + Q0(r)
```

For user `u`, generate one watermark sequence `w_u` and one watermark LUT:

```text
W_u = Delta/(4*S) * G * w_u
```

The access-level composite decryption LUTs are:

```text
D_suff_u   = -E_suff                         + W_u
D_trans_u  = -(E_suff + E_trans)             + W_u
D_master_u = -(E_suff + E_trans + E_master)  + W_u
```

Applying exactly one composite LUT produces:

```text
r_suff_u   = r + P(E_master + E_trans) + P(W_u)
r_trans_u  = r + P(E_master)           + P(W_u)
r_master_u = r                         + P(W_u)
```

`Q0(r)` and `P(W_u)` together realize the original ST-DM relationship. `water_embed_c` is therefore executed once during encryption, and only one `W_u` is present in any decrypted output.

## 5. Layer Material and Ownership

The prototype uses an owner-only structure:

```text
owner_state
  E_master
  E_trans
  E_suff
  sigma_master
  sigma_trans
  sigma_suff
  layer_seeds
```

The user-facing package for one requested level contains:

```text
client_package
  access_level
  composite_DLUT
  key_skm
  public projection parameters required by the 2026 method
```

It must not contain the individual encryption LUTs or a pure cancellation LUT such as `-E_suff`. The user's watermark sequence remains owner-side for later tracing; it is not required for decryption.

The prototype's fixed layer seeds are reproducibility controls, not cryptographic user keys.

## 6. Components

### Configuration

Holds the baseline parameters plus `sigma_master`, `sigma_trans`, `sigma_suff`, three deterministic layer seeds, mesh path, user watermark seed, and requested access level. It rejects invalid level names, nonpositive strengths, unordered strengths, and meshes with fewer vertices than `num_vertex_w`.

### Baseline Preprocessing

Reuses the current PCA, direction correction, translation, spherical-coordinate conversion, and radius normalization without behavioral changes.

### Layer LUT Generation

Generates three independent length-`T` Gaussian LUTs without changing the caller's random state. Repeating the same configuration must regenerate byte-for-byte identical LUT values.

### Three-Layer Encryption

Computes the sum of the three ELUTs, then runs the existing projection loop once per vertex group. `water_embed_c` is called once per full group, matching the original code.

### Composite Decryption LUT Generation

Accepts an access level and a user watermark, then returns exactly one length-`T` DLUT using the formulas in Section 4. It never returns individual ELUT values to the decryption path.

### Decryption and Detection

Runs the original decryption projection loop once with the composite DLUT. Detection uses the original terminal `key_skm`, `A`, `G`, `index_sd`, and `delta` values.

### Evaluation

Produces original, encrypted, sufficient, transparent, and master mesh states. It records watermark accuracy, MSE, MAE, SNR, encryption runtime, per-level decryption runtime, and LUT storage size.

## 7. Data Flow

```text
mesh
  -> baseline preprocessing
  -> shared G / SD_w / A / SKm / delta
  -> E_master + E_trans + E_suff
  -> one encryption pass + one Q0 pre-quantization
  -> encrypted mesh

user identity
  -> watermark w_u
  -> W_u
  -> access-level composite DLUT
  -> one decryption pass
  -> one watermarked access-level mesh
  -> existing detector
```

## 8. Failure Handling

- Stop before encryption if an STL file is missing or unreadable.
- Stop if `L <= len_skm <= md < num_vertex_w` does not hold.
- Stop if `T < L*S`, because `G` cannot guarantee at least `S` assignments per watermark bit.
- Stop if an access level is not `sufficient`, `transparent`, or `master`.
- Stop if any generated LUT contains `NaN` or `Inf`.
- Treat watermark extraction failure as an experiment result, not as a runtime exception.
- Save no result row unless all five mesh states and all metrics for that trial are available.

## 9. Verification Strategy

### Unit Tests

- Three layer LUTs have length `T`, are mutually different, and reproduce from their seeds.
- Composite DLUT formulas equal their direct vector definitions.
- Invalid sigma ordering and invalid access levels are rejected.
- The encryption and decryption functions preserve vector dimensions.
- The caller's global random state is restored after deterministic material generation.

### Algebra Tests

Using a small synthetic projection matrix, verify numerically that:

```text
encrypted + D_suff   = original + E_master + E_trans + W
encrypted + D_trans  = original + E_master + W
encrypted + D_master = original + W
```

The tolerance for double-precision intermediate values is `1e-10` before STL conversion.

### End-to-End Tests

Use `jixie.stl` for the first real-mesh test because it is the smallest paper-matched object in the repository. Run all three levels with the same user watermark and verify:

- clean watermark accuracy is `1.0` for each level;
- all output vertices are finite;
- identical seeds reproduce identical vertices and metrics;
- the master result is visually closest to the original;
- quality follows `master > transparent > sufficient > encrypted` according to SNR, with the reverse ordering for MSE and MAE.

If the metric ordering fails, preserve the results and tune sigma values; do not change the LUT equations to force the expected order.

## 10. Prototype Acceptance Gate

The prototype passes only when all conditions hold:

1. One encrypted mesh produces three distinct visual-access results.
2. Each result is produced by one composite DLUT application.
3. Clean watermark accuracy is `100%` at all three levels on `jixie.stl`.
4. The master result remains close to the original baseline watermarked mesh.
5. Visual-quality metrics show a consistent hierarchy after sigma tuning.
6. Runs are deterministic for a fixed configuration.
7. Original baseline scripts remain unchanged and `main_clip.m` still reports its baseline success rate.

Passing this gate authorizes a separate design for adapting the 2023 SHA-3 key-generation chain and its security model. It does not by itself establish publication novelty or cryptographic security.
