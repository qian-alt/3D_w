# Hierarchical Prototype Acceptance Record

- Mesh: `jixie.stl`
- Vertex count: `8614`
- Layer sigma: `master = 0.05`, `trans = 0.05`, `suff = 50`
- Root inputs: the configured 256-bit master key and 128-bit master IV are
  public demonstration inputs for deterministic teaching runs. They are not
  secure defaults and must be replaced and protected in any deployment.
- Shared-material seed: `2101`
- User/watermark seed: `3101`
- Unchanged baseline observation: one stochastic `main_clip.m` execution on
  `caotai.stl` produced success rate `0.9995` across `50` trials with clipping
  ratio `0.5`. This is not a result from the deterministic `jixie.stl` demo.

## Observed Demo Results

| state | mse | mae | snr_db | watermark_accuracy | runtime_seconds | lut_bytes |
|---|---:|---:|---:|---:|---:|---:|
| original | 0 | 0 | Inf | NaN | 0 | 72000 |
| encrypted | 1358.49034749799 | 28.6308789847386 | 23.9903510237536 | NaN | 0.0977731 | 0 |
| sufficient | 0.0164620139998629 | 0.0996621238264586 | 73.156086926495 | 1 | 0.0516255 | 24000 |
| transparent | 0.0152045523304133 | 0.0956354442838383 | 73.5011802166089 | 1 | 0.0349736 | 24000 |
| master | 0.0139565220262209 | 0.0913278117913679 | 73.8731445402021 | 1 | 0.0335762 | 24000 |

The `runtime_seconds` entries are single observed latency samples from this
trial. They are recorded for reproducibility context only and are not
comparative benchmarks.

**PASS:** All three access levels achieved watermark accuracy `1`; SNR is
strictly ordered as master > transparent > sufficient > encrypted with every
required adjacent margin above `0.3 dB`; and MSE/MAE show the reverse quality
ordering with every required adjacent MSE reduction above `0.001`.
