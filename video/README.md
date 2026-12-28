# Redline showcase film

54 seconds, 1920 x 1080, 60 fps. Picture and soundtrack both come from code: [redline.blood](redline.blood),
built with [Bloodshot](https://github.com/anomalyco/bloodshot) at `cb8310be0143`.

## Where each figure comes from

| On screen | Exact value | Source |
|---|---|---|
| 4,612 files | 2,981 + 1,631 | docs/COMPARISON.md |
| 2.89 MB, 123 MB, 609 MB installed | 2.89, 123.28, 608.98 MB | docs/COMPARISON.md |
| 43x smaller | 123.28 / 2.89 = 42.7 | Afterburner + RTSS against Redline |
| 245 MB, 4 processes | 245.17 MB | docs/COMPARISON.md, full suite including EncoderServer |
| 15.4 MB idle in the tray | 15.36 MB | Measured 28 December 2026, 10 samples. The README's 14.4 MB is lower; the film uses the higher reading. |
| 16x less RAM | 245.17 / 15.36 = 15.96 | From the two rows above |
| 4.92%, 0.29%, 0.01% idle CPU | 4.9237%, 0.2900%, 0.0129% | docs/COMPARISON.md |
| 142 ms launch to tray | 142 ms | docs/COMPARISON.md. Five launches on 28 December 2026 took 280, 47, 71, 82 and 53 ms. |
| 2.86 MB exe, 45 native tests | | README.md |

The tray figures are for the tray only. With the dashboard open, Redline uses about 190 MB.
App screens are the real interface with demo telemetry, from docs/screenshots, and are labelled that way.
The code on screen is `stats_spike` from src/statistics.blood, unedited.

## Rebuild

1. Clone Bloodshot outside AppData and run `scripts/windows-setup.ps1`.
2. Copy `redline.blood` to `src/examples/studies/`.
3. Copy `overview.png`, `live-metrics.png` and `comparisons.png` from docs/screenshots, plus `assets/files.png`, to `assets/redline/`.
4. Run `./scripts/bloodshot build redline`, then `./target/redline -o redline.mp4 --no-verify --shutter-samples 2`.

`--no-verify` is needed because the checker flags the impact shakes and typed code, which are deliberate.
