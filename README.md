# Three-Level 3D Object Protection

MATLAB implementation of three-level format-compliant encryption and
watermark embedding during decryption for 3D objects.

The repository contains only the core algorithm and one small STL model.
Parameter sweeps, robustness benchmarks, efficiency benchmarks, comparison
experiments, generated figures, and result tables are intentionally excluded.

## Requirements

- MATLAB R2023a or later
- `stlread` support

## Run

Open this directory in MATLAB and run:

```matlab
main
```

The default input is `Robot.stl`. To process another model, place its STL file
in this directory and change `model_file` near the beginning of `main.m`.

The script performs:

1. PCA-based preprocessing and scale normalization.
2. Three independent ELUT generation steps.
3. One-pass encryption using the combined ELUT.
4. Construction of sufficient, transparent, and full decryption LUTs.
5. Three-level decryption with user-specific watermark embedding.
6. Watermark extraction and RMSE/PSNR quality evaluation.

Quality metrics are written to `results/quality_metrics/`.

## Core Files

| File | Purpose |
|---|---|
| `main.m` | Complete three-level encryption, decryption, and detection flow |
| `ELUT_Gen.m` | Generate a Gaussian encryption LUT |
| `SD_gen.m` | Generate orthogonal projection directions |
| `SKm_Gen.m` | Generate LUT indices for encryption/decryption |
| `SKm_w_Gen.m` | Regenerate watermark-related LUT indices |
| `water_embed_c.m` | Compute the QIM watermark modification |
| `detection_new.m` | Extract a watermark while resolving PCA sign ambiguity |
| `Bm_Gen.m` | Build the sparse LUT-selection matrix |
| `Dire_corr.m` | Correct PCA-axis directions |
| `quality_metrics.m` | Compute MSE, RMSE, MAE, SNR, and PSNR |
| `save_metrics.m` | Save quality and BER results |

## Main Parameters

The main parameters are defined near the beginning of `main.m`:

```matlab
L = 128;
Delta_num = 10;
T = 3000;
S = 4;
md = 256;
len_skm = 128;
num_vertex_w = 640;

sigma_E_master = 1.5;
sigma_E_trans = 10;
sigma_E_suff = 100;
```

The three noise parameters satisfy:

```text
sigma_E_master < sigma_E_trans < sigma_E_suff
```
