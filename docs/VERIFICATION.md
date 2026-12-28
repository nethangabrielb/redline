# Redline Verification, Evidence & Release Gates

This document records verified build, test, runtime, packaging, and workload results on Windows 11 x64, along with externally blocked or failing gates and reproducible commands.

## 1. Test Machine & Toolchain

- **OS:** Microsoft Windows 11 Home Single Language, Build 26300 (x64)
- **CPU:** 13th Gen Intel Core i5-13420H (12 logical cores)
- **GPUs:**
  - Intel UHD Graphics (Driver `32.0.101.6556`)
  - NVIDIA GeForce RTX 4050 Laptop GPU (Driver `32.0.16.1742`)
- **Account context:** Non-elevated standard user without **Performance Log Users** group membership (no system permissions were altered).
- **Toolchain:** Blood `0.0.25` (`#02fef4fd`, store vintage `#e480e909`), MSVC x64 Build Tools (`14.44.35207`), Windows 11 SDK, PresentMon `v2.6.1` (`95d0312ab564d89f4b98278a3501ba347259f6cb`).

## 2. Static, Unit, Integration & GPU UI Verification

| Check | Command | Result |
| --- | --- | --- |
| Typecheck & ownership | `blood check` | **PASS** (`ok: check`) |
| Soundness & dead-code lint | `blood lint` | **PASS** (exit 0; 0 warnings, 0 errors; 4 `large_copy_struct` advice entries on intentional `@derive(Copy)` C-ABI/profile structs `Layout`, `Profile`, `Sensor`, `Summary`) |
| Full native test suite | `blood test --engine native` (in x64 VS dev env) | **PASS** (**45 / 45** passed, 0 failed, 0 skipped, 0 refused) |
| Real D3D12 offscreen UI render | Included in `blood test --engine native` (`dashboard renders real D3D12 offscreen frames across all eight screens`) | **PASS** (all 8 screens rendered through Direct3D 12 + DirectWrite with pixel readback verification and visual inspection of PNG captures) |
| Debug build | `.\tools\build.ps1 -Config Debug -SkipPresentMon -Test` | **PASS** (`build\Redline.exe`) |
| Release build & packaging | `.\tools\build.ps1 -Config Release -Version 1.0.0 -Package` | **PASS** (`dist\Redline.exe` 2,994,176 bytes; `dist\Redline-1.0.0-x64.msi` 1,667,072 bytes) |

### Covered native test areas (45 tests)

- **Timing & swap-chain election (`src/timing_tests.blood`):** QPC microsecond conversion, real long stalls, missing/reversed/discontinuous timestamps, primary swap-chain election with discarded companion chain, sustained replacement, benchmark boundary inclusion/overlap rejection, chain saturation overflow.
- **Statistics & Stutter v1 (`src/statistics_tests.blood`):** Empty/single/short/collecting thresholds (100 / 1,000), exact 1% / 0.1% ceiling sample counts, Stutter v1 warmup/equality/250 ms grouping/gap resets, ring wrap, approximate histogram flag, seeded differential distribution replay (8 cases).
- **Capture & session/benchmark lifecycle (`src/capture_tests.blood`):** Exit during recording (marks interrupted, preserves valid intervals), disabled history keeping bounded live data while manual benchmark still saves, process restart / lone timestamp / empty benchmark never producing false success.
- **SQLite storage, journal & exact replay (`src/storage_tests.blood`, `src/journal_tests.blood`, `src/reports_tests.blood`):** Unicode paths and quotes, 64-bit QPC timing, 128-core sensor blobs, startup recovery sealing `finished=0` rows as interrupted, channel backpressure/overflow without blocking ingestion, read-only DB error handling, finished history pagination/pruning/deletion/clear, compact and 132,001-frame multi-pass radix exact replay.
- **Configuration, hotkeys & overlay (`src/config_tests.blood`, `src/layer_tests.blood`, `src/games_tests.blood`, `src/sensors_tests.blood`):** Profile save/load round-trips, per-game inheritance and reset, all 5 presets hiding missing readings (never inventing zero), hotkey validation and conflict detection, DPI + zoom scaling, negative-coordinate multi-monitor corner/custom positioning, premultiplied backing alpha, gap breaks on trace, game detection heuristics and launcher/helper exclusions, CPU weighted delta and counter reset handling.
- **Integrated app, UI & structured concurrency (`src/app_tests.blood`):** All 8 screens + report detail + target chooser + denied/DB-error/shortcut-editor layout, real D3D12 offscreen rendering across all 8 screens, CLI flag parsing (`--tray`, `--report`, `--db`), `desktop.adjust` clamping (font `10..40`, scale `50..250`, opacity `0..100`) and round-trip, live timeline inspection with session-origin sensor alignment, controller report paging / compare / two-step delete & clear confirmation / profile inheritance / shortcut conflict rejection / persistence across DB reopen, and `PoolTasks` structured worker startup & clean shutdown.

## 3. Packaging, Metadata & DLL Import Verification

- **Release binary:** `dist\Redline.exe` (`2,994,176` bytes, SHA-256 `DE02FFE6DAC8778600AEAAAD30D5521B2AA0E040F33F1069AD56E889E352AADF`)
- **PE Version Metadata:** `ProductName='Redline'`, `FileDescription='Redline Gaming Performance Monitor'`, `ProductVersion='1.0.0'`
- **Direct DLL Imports (30 inbox Windows DLLs only):** `ADVAPI32.dll`, `api-ms-win-core-synch-l1-2-0.dll`, `api-ms-win-crt-*` (9 UCRT API sets), `api-ms-win-shcore-scaling-l1-1-1.dll`, `COMCTL32.dll`, `d3d12.dll`, `dcomp.dll`, `dwmapi.dll`, `DWrite.dll`, `dxgi.dll`, `GDI32.dll`, `IMM32.dll`, `KERNEL32.dll`, `ntdll.dll`, `ole32.dll`, `OLEAUT32.dll`, `POWRPROF.dll`, `SHELL32.dll`, `tdh.dll`, `USER32.dll`, `winsqlite3.dll`, `WS2_32.dll`. Zero VC++ redistributable (`vcruntime140.dll`, `msvcp140.dll`) or Blood toolchain DLLs.
- **Third-Party Notices (`dist\LICENSES\`):** `Blood-LICENSE.txt`, `Blood-THIRD-PARTY-NOTICES.md`, `UNICODE-LICENSE.txt`, `PresentMon-LICENSE.txt`, `PresentMon-THIRD_PARTY.txt`, `NOTICES.txt`.
- **Installer MSI:** `dist\Redline-1.0.0-x64.msi` (`1,667,072` bytes, SHA-256 `6EEA2A3A5EE90F6F4EBE9C0CFB211C5FB3955C4BAEB68F74D3117F3AE08BD6B3`). Verified both read-only via Windows Installer COM and via live quiet per-user installation (`msiexec /i dist\Redline-1.0.0-x64.msi /qn` -> `exitCode=0` in **2,069 ms**, installing `%LOCALAPPDATA%\Programs\Redline\Redline.exe`, all 6 notices under `LICENSES\`, Start Menu shortcut, and Desktop shortcut). *(Note: live `msiexec` verification caught and fixed a missing `Signature` table required by `AppSearch` in `tools/installer.ps1`.)*

## 4. Live Windows Runtime Verification (Release & Installed Binary)

Tested with an isolated `--db` SQLite database (zero modification to user data or startup registry):

| Gate | Target (`SPEC.md`) | `dist\Redline.exe` | Installed `%LOCALAPPDATA%\Programs\Redline\Redline.exe` | Status |
| --- | --- | --- | --- | --- |
| Launch to tray ready (`--tray`) | `< 1,000 ms` | **142 ms** | **164 ms** | **PASS** |
| Tray idle CPU (10 s window) | `< 0.1%` total CPU | **0.0129%** | **0.0000%** | **PASS** |
| Tray idle Working Set (10 s window) | `< 30 MB` | **14.39 MB avg / 14.40 MB max** | **14.42 MB avg / 14.42 MB max** | **PASS** |
| Second-instance dashboard activation | Opens existing instance cleanly | 2nd exit `0` in **76 ms**; dashboard open in **457 ms** | 2nd exit `0` in **40 ms**; dashboard open in **534 ms** | **PASS** |
| Dashboard open Working Set | `< 100 MB` | **189.87 MB** (drops to **108.76 MB** on close-to-tray) | **190.07 MB** (drops to **108.89 MB** on close-to-tray) | **FAIL (driver footprint)** |
| Clean shutdown (`WM_CLOSE`) | Clean exit, workers joined, DB closed | Exit `0` in **36 ms** | Exit `0` in **86 ms** | **PASS** |
| Monitoring + Minimal overlay overhead | `< 1%` CPU, `< 30 MB` WS, `< 0.2 ms` & `< 1%` median, no p99/stutter regression | See Section 5 & Section 6 below | Same | **BLOCKED (ETW Error 5)** |

> Why Dashboard open Working Set exceeds 100 MB on this laptop: opening Blood's D3D12 window loads both Intel (`igc64.dll`) and NVIDIA (`nvgpucomp64.dll`, `nvwgf2umx.dll`) vendor shader compilers/drivers into the process (~175 MB combined). Tray idle stays at **14.4 MB** because D3D12 is never loaded until the user opens the dashboard, and closing the dashboard to tray immediately drops working set by ~81 MB.

## 5. Alternating D3D11 Validation Workload Trials (Baseline OFF vs Redline Tray-Resident)

Workload settings: `build\validation\RedlineWorkload.exe`, `1280 × 720`, 3 s warm-up, 8 s measurement, `--no-activate`, alternating order (`off, on, on, off`) in both `cpu` and `gpu` modes, analyzed with `validation\compare.ps1`. Because ETW returns Win32 Error 5 on this account, the `on` arm measures Redline resident in the tray with foreground hook + hotkeys active (not active ETW ingestion or visible overlay rendering):

| Trial | Calls | Avg FPS | Median (ms) | p99 (ms) | 1% Low | 0.1% Low | Stutters | Stutters/min | Gaps | Redline CPU | Redline WS |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `cpu_off_r1` | 70,021 | 8752.6 | 0.0838 | 0.7181 | 751.2 | 228.4 | 1 | 7.5 | 0 | — | — |
| `cpu_on_r1` | 60,897 | 7612.1 | 0.0928 | 0.8431 | 810.2 | 420.1 | 2 | 15.0 | 0 | 0.0113% | 14.41 MB |
| `cpu_on_r2` | 66,443 | 8305.4 | 0.0902 | 0.6863 | 1167.9 | 832.6 | 0 | 0.0 | 0 | 0.0000% | 14.31 MB |
| `cpu_off_r2` | 45,217 | 5652.1 | 0.1505 | 0.8655 | 890.3 | 591.8 | 0 | 0.0 | 0 | — | — |
| `gpu_off_r1` | 11,804 | 1475.8 | 0.5487 | 2.3425 | 289.3 | 135.3 | 1 | 7.5 | 0 | — | — |
| `gpu_on_r1` | 12,363 | 1545.4 | 0.5234 | 2.4775 | 250.2 | 103.8 | 3 | 22.5 | 0 | 0.0000% | 14.38 MB |
| `gpu_on_r2` | 12,985 | 1623.2 | 0.5177 | 1.9014 | 431.0 | 284.1 | 1 | 7.5 | 0 | 0.0000% | 14.29 MB |
| `gpu_off_r2` | 11,968 | 1496.0 | 0.5517 | 2.1704 | 404.3 | 318.1 | 0 | 0.0 | 0 | — | — |

**Assessment:**
- Redline process overhead during workload execution remained at **0.0000%–0.0113% CPU** and **14.29–14.41 MB Working Set**.
- A follow-up 20-trial head-to-head comparison (`baseline`, `redline_tray`, `redline_dash`, `afterburner+rtss`, `nvidia_overlay`, 4 s warm-up + 10 s measurement, GPU-bound and CPU-bound) measured:
  - **Idle:** Redline Tray (`1 proc`, `0.0000% CPU`, `14.30 MB`), Redline Dashboard (`1 proc`, `0.1762% CPU`, `190.28 MB`), MSI Afterburner + RTSS (`4 procs` incl. `EncoderServer`, `0.2900% CPU`, `245.17 MB`; `108.24 MB` across 3 core procs excluding `EncoderServer`), NVIDIA Overlay (`5 CEF procs`, `4.9237% CPU`, `360.39 MB` avg / `456.88 MB` peak; `559.51 MB` across `10 procs` with `nvcontainer`/`NVDisplay`), NVIDIA App UI (`6 CEF procs`, `2.2163% CPU`, `519.68 MB`; `642.77 MB` across `10 procs`).
  - **Under D3D11 load (0.0 stutters/min across all 20 trials):** Redline Tray (`0.0000%–0.0045% CPU`, `14.35–14.36 MB`), Redline Dashboard Open (`0.0718%–0.0854% CPU`, `190.24–190.32 MB`), MSI Afterburner + RTSS (`0.3162%–0.3490% CPU`, `243.12–243.40 MB`; RTSS's active 144 FPS global limiter capped workload FPS at `143.9 FPS / 6.944 ms`), NVIDIA Overlay CEF (`2.2732%–2.3518% CPU`, `441.26–443.95 MB`). Full table in [docs/COMPARISON.md](COMPARISON.md).
- On this laptop, run-to-run thermal/boost noise (e.g. `cpu baseline r1` 0.1292 ms vs `r2` 0.1873 ms; `gpu baseline r1` 0.5209 ms vs `r2` 0.5563 ms) exceeds the 1% median budget at >1,400–5,900 FPS. Per `SPEC.md`, the gameplay frame-time delta gate is recorded as **inconclusive** here (and active ETW capture + hidden + presets 1–5 remain **blocked** by Win32 Error 5 until run in an ETW-permitted session with longer, thermally-stabilized repeats).

## 6. Unverified / Externally Blocked Release Gates & Reproducible Commands

The following gates could not be completed on this account without altering system permissions or installing onto a clean machine (prohibited without explicit authorization):

1. **Real-game ETW PresentMon capture, reference cross-check, and per-preset active-capture overhead (Win32 Error 5 — Access Denied):**
   - **Why blocked:** Current account is neither elevated nor in `Performance Log Users`. PresentMon ETW `StartTrace` returns Win32 Error 5. No permissions were modified.
   - **How to verify in a permitted environment** (after an administrator adds the user to `Performance Log Users` and the user signs out/in):
     ```powershell
     # 1. Start independent PresentMon v2.6.1 reference in Window 1:
     .\build\vendor\PresentMon-2.6.1-x64.exe --process_name RedlineWorkload.exe --session_name RedlineValidationReference --no_track_input --no_console_stats --v1_metrics --qpc_time --output_file build\validation\ref.csv --timed 40 --terminate_after_timed

     # 2. Start Redline with isolated DB in Window 2, select RedlineWorkload.exe, record Alt+B benchmark:
     .\dist\Redline.exe --db build\validation\redline_verify.sqlite

     # 3. Run workload (repeat alternating baseline off, hidden, and presets 1-5 in both cpu and gpu modes):
     .\build\validation\RedlineWorkload.exe --mode gpu --warmup 5 --seconds 15 --width 1280 --height 720 --output build\validation\gpu.csv

     # 4. Cross-check workload, PresentMon reference, and Redline SQLite run:
     .\validation\compare.ps1 -Trace build\validation\gpu.csv -PresentMon build\validation\ref.csv -Database build\validation\redline_verify.sqlite -RunId 1
     ```
2. **AMD GPU vendor telemetry (ADLX):** Machine has NVIDIA RTX 4050 + Intel UHD; no AMD GPU present for live hardware verification.
3. **Clean Windows 11 install & uninstall without developer tools:** Per-user MSI installation succeeded live on this Windows 11 x64 machine (`exitCode=0` in 2.07 s, installing `Redline.exe`, `LICENSES\*`, Start Menu shortcut, and Desktop shortcut), and the installed binary passed live launch/idle/dashboard/shutdown verification. A separate install/uninstall check on a clean Windows 11 machine without developer tools installed remains recommended before external distribution.
4. **Dashboard open Working Set (< 100 MB budget):** Currently measured at 189.87 MB on hybrid Intel+NVIDIA due to Blood's D3D12 renderer loading both vendor shader compilers (`igc64.dll` + `nvgpucomp64.dll` + `nvwgf2umx.dll`). Tray idle stays at 14.39 MB because D3D12 is never loaded until the user explicitly opens the dashboard.
