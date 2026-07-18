# Hierarchical Prototype Acceptance Record

- Mesh: `jixie.stl`
- Vertex count: `8614`
- Layer sigma: `master = 0.05`, `trans = 0.05`, `suff = 50`
- Layer seeds: `master = 1101`, `trans = 1102`, `suff = 1103`
- Shared-material seed: `2101`
- User/watermark seed: `3101`
- Unchanged baseline observation: one stochastic `main_clip.m` execution on
  `caotai.stl` produced success rate `0.9995` across `50` trials with clipping
  ratio `0.5`. This is not a result from the deterministic `jixie.stl` demo.

## Observed Demo Results

| state | mse | mae | snr_db | watermark_accuracy | runtime_seconds | lut_bytes |
|---|---:|---:|---:|---:|---:|---:|
| original | 0 | 0 | Inf | NaN | 0 | 72000 |
| encrypted | 1310.4545692677 | 28.1507370562421 | 24.1466968988322 | NaN | 0.1156243 | 0 |
| sufficient | 0.0167288814203552 | 0.100126840731454 | 73.0862475658599 | 1 | 0.0634029 | 24000 |
| transparent | 0.0152316686837164 | 0.0956326381065875 | 73.4934417488672 | 1 | 0.0483079 | 24000 |
| master | 0.0139565220262206 | 0.0913278117913673 | 73.8731445402022 | 1 | 0.0432595 | 24000 |

The `runtime_seconds` entries are single observed latency samples from this
trial. They are recorded for reproducibility context only and are not
comparative benchmarks.

**PASS:** All three access levels achieved watermark accuracy `1`; SNR is
strictly ordered as master > transparent > sufficient > encrypted with every
required adjacent margin above `0.3 dB`; and MSE/MAE show the reverse quality
ordering with every required adjacent MSE reduction above `0.001`.
