<div align="center">

# Redline

[![BloodPkg](https://bloodpkg.org/badge/nethangabrielb/redline.svg)](https://bloodpkg.org/pkg/nethangabrielb/redline/)

**Ultra-lightweight, zero-injection Windows 11 x64 gaming performance monitor written in [Blood](https://github.com/anomalyco/blood).**

[![Platform](https://img.shields.io/badge/platform-Windows%2011%20x64-0078D6?style=flat-square)](SPEC.md)
[![Blood Toolchain](https://img.shields.io/badge/Blood-0.0.25%20(pre--1.0)-B91C1C?style=flat-square)](#toolchain-compatibility-notice)
[![Installed Size](https://img.shields.io/badge/installed%20size-2.89%20MB-16A34A?style=flat-square)](#measured-benchmarks--competitor-comparison)
[![Tray Idle RAM](https://img.shields.io/badge/tray%20idle-14.3%20MB%20%7C%200.00%25%20CPU-16A34A?style=flat-square)](#measured-benchmarks--competitor-comparison)
[![Zero Injection](https://img.shields.io/badge/game%20injection-none-111827?style=flat-square)](#why-redline)
[![Zero Kernel Drivers](https://img.shields.io/badge/kernel%20drivers-none-111827?style=flat-square)](#why-redline)
[![License: MIT](https://img.shields.io/badge/license-MIT-2563EB?style=flat-square)](LICENSE)

*Install once (1.61 MB MSI, no admin required), launch a game, press **Alt+F** for one readable real Present FPS number.*  
*Inspect frame-time spikes with aligned 1 Hz sensors, record **Alt+B** benchmarks with exact 1% / 0.1% lows, and compare runs side by side — without RTSS, Afterburner, game hooking, custom kernel drivers, or cloud accounts.*

https://github.com/user-attachments/assets/0799e667-b4b0-4411-9495-d593dc547e61

[Higher-quality MP4](video/redline-showcase.mp4) · [Where every figure comes from](video/README.md)

</div>

---

> [!WARNING]
> **Toolchain Compatibility Notice (Blood `0.0.25`):**  
> Redline is built, tested, and verified specifically with **Blood `0.0.25`** (an early pre-1.0 compiler, runtime, and UI stack, pinned in [`package.blood`](package.blood) and [`package.lock`](package.lock)). Because Blood is pre-1.0 and actively evolving, **this codebase is not guaranteed to be forward- or backward-compatible with other pre-1.0 or post-1.0 Blood releases** without updating language syntax, FFI declarations, or `ui` package APIs.

---

## Visual Tour

All screenshots below are real frames rendered directly by Redline's native Direct3D 12 + DirectWrite UI (`blood test --engine native` offscreen D3D12 verification harness using synthetic `ValidationScene.exe` telemetry fixtures):

![Redline Overview Dashboard](docs/screenshots/overview.png)

<details>
<summary><strong>More screens: Frozen Spike Inspection, Run Comparisons, Overlay Editor & Hardware Telemetry</strong></summary>

#### Live Metrics & Frozen Frame-Time Spike Inspection
Step frame by frame (`Left`/`Right`), jump to the worst frame (`W`) or next Stutter v1 event (`N`), inspect raw microsecond timing alongside swap-chain/gap context, and view the nearest 1 Hz hardware reading with its exact offset (never faking causation).
![Redline Live Metrics](docs/screenshots/live-metrics.png)

#### Side-by-Side Run Comparisons
Exact finalized Average FPS, 1% / 0.1% lows, median/p95/p99/p99.9 frame times, jitter, Stutter v1 counts, absolute & percentage deltas, and automatic driver / resolution / duration / gap caveat banners.
![Redline Run Comparisons](docs/screenshots/comparisons.png)

#### Live Overlay Editor & Per-Game Inheritance
Customize any of the 5 presets globally or per game — vertical/horizontal layout, scale (50%–250%), font size (10–40 pt), colors, opacity/transparent backing, corner or custom anchor, and metric order.
![Redline Overlay Editor](docs/screenshots/overlay-editor.png)

#### Hardware & 1 Hz Sensor Availability
Direct Windows, DXGI/WDDM, NVML, ADLX, and IGCL telemetry polled at 1 Hz only when needed. Unsupported sensors are explicitly marked **Unavailable** — never substituted with `0`.
![Redline Hardware View](docs/screenshots/hardware.png)

</details>

---

## Measured Benchmarks & Competitor Comparison

Measured directly on **Windows 11 Build 26300 x64** (`Intel Core i5-13420H` 12 threads · `Intel UHD Graphics` + `NVIDIA GeForce RTX 4050 Laptop GPU`). Full methodology, trial-by-trial tables, and reproducible commands are in [docs/COMPARISON.md](docs/COMPARISON.md) and [docs/VERIFICATION.md](docs/VERIFICATION.md).

### 1. Installed Disk Footprint & Privilege Model

| Monitor | Installed Disk Size | Installed Files | UAC Manifest | Relative Size |
| --- | ---: | ---: | --- | ---: |
| **Redline 1.0.0** | **2.89 MB** *(1.61 MB MSI)* | **7** | `asInvoker` (no admin) | **1×** |
| **MSI Afterburner + RTSS** | **123.28 MB** *(63.63 + 59.65 MB)* | **4,612** | `requireAdministrator` | **42.7× larger** *(658× files)* |
| **NVIDIA App** | **608.98 MB** | **538** | `asInvoker` | **210.7× larger** |

### 2. Resident Idle Footprint (8-Second Window, All Processes Counted)

| Tool / State | Processes | Idle CPU % | Avg Working Set | Peak Working Set | vs Redline Tray |
| --- | ---: | ---: | ---: | ---: | --- |
| **Redline 1.0 (Tray idle)** | **1** | **0.0000%** | **14.30 MB** | **14.30 MB** | **1×** |
| **MSI Afterburner + RTSS (3 core procs, excl. `EncoderServer`)** | **3** | *in 4-proc row* | **108.24 MB** | — | **7.6× RAM** |
| **Redline 1.0 (D3D12 Dashboard open + 1 Hz sensors)** | **1** | **0.1762%** | **190.28 MB** | **190.41 MB** | 13.3× *(see note below)* |
| **MSI Afterburner + RTSS (full 4-proc suite)** | **4** | **0.2900%** | **245.17 MB** | **245.19 MB** | **17.1× RAM** |
| **NVIDIA Overlay (5 CEF procs)** | **5** | **4.9237%** | **360.39 MB** | **456.88 MB** | **25.2× avg / 31.9× peak RAM** |
| **NVIDIA Overlay + `nvcontainer`/`NVDisplay`** | **10** | **4.9237%** | **559.51 MB** | **559.51 MB** | **39.1× RAM** |
| **NVIDIA App UI (6 CEF procs)** | **6** | **2.2163%** | **519.68 MB** | **530.62 MB** | **36.3× RAM** *(2.7× Redline UI)* |
| **NVIDIA App UI + `nvcontainer`/`NVDisplay`** | **10** | **2.2163%** | **642.77 MB** | **642.77 MB** | **44.9× RAM** *(3.4× Redline UI)* |

### 3. Head-to-Head Resource Overhead Under Active D3D11 Load

Measured across 20 trials using Redline's open-source D3D11 validation workload (`RedlineWorkload.exe`, `1280 × 720`, both GPU-bound and CPU-bound modes, 0 capture gaps and 0.0 stutters/min across all 20 trials):

| Monitor Arm | Processes | GPU-Bound Load CPU % | GPU-Bound RAM | CPU-Bound Load CPU % | CPU-Bound RAM |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Redline 1.0 (Tray)** | **1** | **0.0000%** | **14.35 MB** | **0.0045%** | **14.36 MB** |
| **Redline 1.0 (Dashboard Open)** | **1** | **0.0854%** | **190.24 MB** | **0.0718%** | **190.32 MB** |
| **MSI Afterburner + RTSS (4 procs)** | **4** | **0.3162%** | **243.40 MB** | **0.3490%** | **243.12 MB** |
| **NVIDIA Overlay (5 CEF procs)** | **5** | **2.2732%** | **441.26 MB** | **2.3518%** | **443.95 MB** |

- **vs MSI Afterburner + RTSS:** Redline Tray uses **17× less RAM** (**7.6× less** even excluding `EncoderServer`'s `136.9 MB`) and **~70×+ less CPU** under load. Even with Redline's full D3D12 dashboard open and polling 1 Hz hardware sensors, Redline uses **~4× less CPU** and **~53 MB less RAM**.
- **vs NVIDIA Overlay:** Redline Tray uses **30.8× less RAM** (CEF only; **39× less** with `nvcontainer`) and **>500× less CPU**.

### 4. Redline Lifecycle & Runtime Budget Checks (`SPEC.md`)

| Metric | Target | Release (`dist\Redline.exe`) | Installed (`%LOCALAPPDATA%\Programs\Redline\Redline.exe`) | Status |
| --- | --- | --- | --- | --- |
| Per-user MSI install (`Redline-1.0.0-x64.msi`) | Single MSI, no admin | — | **2.07 s** (`exitCode=0`, Start Menu + Desktop shortcuts) | **PASS** |
| Cold launch to tray ready (`--tray`) | `< 1,000 ms` | **142 ms** | **164 ms** | **PASS** |
| Tray idle CPU (10 s window) | `< 0.1%` | **0.0129%** | **0.0000%** | **PASS** |
| Tray idle Working Set (10 s window) | `< 30 MB` | **14.39 MB avg / 14.40 MB max** | **14.42 MB avg / 14.42 MB max** | **PASS** |
| Second-instance activation & dashboard open | Reuse single instance | 2nd exit `0` in **76 ms**; UI open **457 ms** | 2nd exit `0` in **40 ms**; UI open **534 ms** | **PASS** |
| Clean shutdown (`WM_CLOSE`) | Ordered worker & DB teardown | Exit `0` in **36 ms** | Exit `0` in **86 ms** | **PASS** |
| Native automated test suite | Full unit + D3D12 + SQLite | **45 / 45 passed** (`blood check`, `blood lint` exit `0`) | — | **PASS** |
| Direct DLL imports (`dumpbin /imports`) | Windows inbox DLLs only | **30 inbox Windows DLLs**, zero VC++ redistributables | — | **PASS** |
| Dashboard open Working Set | `< 100 MB` | **189.87 MB** *(drops to 108.76 MB on close-to-tray)* | **190.07 MB** *(drops to 108.89 MB on close-to-tray)* | **FAIL** *(see note)* |

> [!NOTE]
> **Honest Benchmark Disclosures:**
> 1. **Dashboard open memory (`~190 MB`):** On hybrid Intel UHD + NVIDIA RTX 4050 laptops, opening Blood's Direct3D 12 window causes Windows to load both vendor shader compilers/drivers (`igc64.dll`, `nvgpucomp64.dll`, `nvwgf2umx.dll` ≈ `175 MB`) into the process. Tray-only launch never loads D3D12 (`14.3–14.4 MB`), and closing the dashboard to tray immediately drops working set by `~81 MB`.
> 2. **ETW verification scope:** On the non-elevated reference account (without `Performance Log Users`), PresentMon ETW returns Win32 Error 5, so the live workload numbers above measure Redline's tray, hooks, 1 Hz sensors, and D3D12 UI without active ETW ingestion or live game overlay rasterization. Exact commands to run the PresentMon cross-check and per-preset active-capture sweep in a `Performance Log Users` session are provided in [docs/VERIFICATION.md](docs/VERIFICATION.md#6-unverified--externally-blocked-release-gates--reproducible-commands).
> 3. **RTSS FPS cap note:** During the head-to-head workload run, RTSS had an active `144 FPS` global framerate limiter hooked into D3D11 (`6.944 ms` intervals), so workload FPS is not compared against capped RTSS runs — only monitor CPU% and Working Set are compared.

---

## Why Redline?

- **Zero Game Injection & Zero Kernel Drivers:** Embeds Intel **PresentMon `v2.6.1`** (`PresentData`) statically in-process over Windows Event Tracing (ETW) and draws its overlay via a non-activating, click-through Win32 layered window (`WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW`). No DLL injection, no game memory reads, no `RTCore64`/`WinRing0` drivers, and no anti-cheat friction.
- **Native Single Binary, Zero Redistributables:** Compiles to a single `2.86 MB` x64 PE binary linking strictly against 30 inbox Windows 11 DLLs (including `winsqlite3.dll`, `d3d12.dll`, `DWrite.dll`, `dxgi.dll`, `tdh.dll`). No `.NET`, no Electron/Chromium/CEF, no Visual C++ Redistributable installer.
- **Allocation-Free Hot Path & Exact Finalized Stats:** Live stats run in a fixed 8,192-frame ring buffer + bounded 82,944-bin histogram (explicitly flagging `~` approximations above 32.767 ms); finalizing a session or benchmark computes **exact** Average FPS, 1% / 0.1% lows, median, p95, p99, and p99.9 on a background SQLite writer (using exact multi-pass 2,048-way radix selection for runs above 131,072 frames).
- **Primary Swap-Chain Election & Stutter v1:** Automatically ignores splash/launcher companion swap chains, preserves genuine stalls, marks ETW gaps separately as amber rails, and classifies Stutter v1 spikes (`>= 2×` AND `>= +8 ms` over the rolling 9-frame median, grouped within `250 ms`, reset on gaps).
- **Built-in SQLite History & Run Comparisons:** Persists sessions, benchmarks, frame chunks, and 1 Hz hardware samples locally in `%LOCALAPPDATA%\Redline\redline.sqlite` with crash recovery, retention pruning, two-step destructive confirmation, and A-vs-B delta reports.

---

## Quick Start

### Running Redline

- Launch `Redline.exe` from the Start menu, Desktop shortcut, or `%LOCALAPPDATA%\Programs\Redline\Redline.exe`.
- Leave Redline running and open a game. It is detected automatically and the overlay appears; `Alt+F` hides it, and Redline remembers that choice.
- If an app is picked up by mistake, click **Not a Game** and it stays ignored. Undo this in **Settings**.
- Redline checks GitHub once a day for a newer version and shows a notice; it never installs anything itself. Turn this off in **Settings**.
- `--tray` — Start quietly in the system tray without loading D3D12 or opening the dashboard.
- `--report <id>` / `--open-report <id>` — Open a saved session or benchmark directly (activating the existing single instance if running).
- `--db <path>` (or `REDLINE_DB` env var) — Use a custom SQLite database path instead of `%LOCALAPPDATA%\Redline\redline.sqlite`.

### Default Global Shortcuts

All 10 shortcuts can be rebound in **Settings** (with conflict detection) and have equivalent tray menu actions:

| Shortcut | Action |
| --- | --- |
| `Alt+F` | Toggle overlay visibility *(never starts or stops capture)* |
| `Alt+1` | **Minimal** preset — Present FPS only |
| `Alt+2` | **Compact** preset — FPS, frame time, GPU temp on one line |
| `Alt+3` | **Performance** preset — FPS, frame-time graph, GPU/CPU load, RAM |
| `Alt+4` | **Hardware** preset — CPU/GPU names, load, clocks, temps, power, VRAM, RAM |
| `Alt+5` | **Benchmark** preset — REC state, elapsed time, avg FPS, 1%/0.1% lows, graph |
| `Alt+B` | Start / stop benchmark inside the current game session |
| `Alt+P` | Cycle overlay corner (`Upper left` → `Upper right` → `Lower right` → `Lower left`) |
| `Alt+Up` / `Alt+Down` | Increase / decrease overlay scale (`±10%`, `50%–250%`) |

### Dashboard Navigation

- `Ctrl+1` .. `Ctrl+8` — Switch screens (*Overview, Live Metrics, Benchmarks, Game History, Comparisons, Overlay Editor, Hardware, Settings*)
- `Left` / `Right` — Step frame-by-frame on the timeline
- `W` / `N` / `R` — Jump to **W**orst frame / **N**ext stutter spike / **R**esume live feed
- `Esc` — Close game picker or return from report detail

---

## Architecture Overview

```text
Redline/
├── package.blood & package.lock   # Blood 0.0.25 manifest, FFI link libs, Win32 PE metadata
├── src/
│   ├── main.blood & app.blood     # Entry point, CLI, single-instance pump, PoolTasks workers
│   ├── present.blood              # In-process PresentMon FFI bindings
│   ├── timing.blood               # QPC microseconds, swap-chain election, gaps, benchmarks
│   ├── statistics.blood           # Fixed-memory histogram, Stutter v1, exact lows/percentiles
│   ├── capture.blood              # Bounded capture worker & dual-rate overlay snapshots
│   ├── sensors.blood & probe.blood# 1 Hz hardware worker (CPU, RAM, DXGI, NVML, ADLX, IGCL)
│   ├── storage.blood & journal.blood # Windows winsqlite3 persistence, crash recovery, writer loop
│   ├── reports.blood              # Exact multi-pass radix replay, history paging, A-vs-B compare
│   ├── tray.blood & games.blood   # Win32 tray, hotkeys, foreground game detection & targeting
│   ├── layer.blood                # Non-activating click-through Win32 layered overlay + DPI
│   ├── config.blood & format.blood# Profile inheritance, 5 presets, telemetry formatting
│   ├── desktop.blood, charts.blood, ui.blood, ui_tools.blood # Native D3D12 8-screen UI
│   └── *_tests.blood              # 57 native unit, SQLite, concurrency & D3D12 render tests
├── native/
│   ├── present.cpp & present.h    # Narrow C ABI wrapper over PresentMon v2.6.1 PresentData
│   ├── access.c                   # One-time FPS permission (UAC) and elevated hand-over
│   ├── update.c                   # Optional once-a-day check for a newer release
│   ├── sensors.c                  # Narrow C adapter for NVML/ADLX/IGCL/DXGI/PDH
│   └── build-present.ps1          # Compiles static /MT build/lib/redline_present.lib
├── tools/
│   ├── build.ps1                  # Reproducible Debug/Release build, check/lint/test, import audit
│   ├── installer.ps1              # Per-user Windows Installer (.msi) generator
│   ├── licenses.ps1               # Verifies & stages verbatim upstream notices
│   └── icon.ps1                   # Generates assets/redline.ico
├── validation/                    # Developer-only D3D11 GPU/CPU workload & trace comparator
└── docs/                          # Benchmarks, algorithms, verification evidence & Bloodline contract
```

---

## Building from Source

### Prerequisites (Windows 11 x64)

- **Blood `0.0.25`** installed on `PATH` (`blood --version` must report `blood 0.0.25`)
- **Visual Studio C++ Build Tools (x64)** + **Windows 11 SDK**
- **Clang 16+ / LLD** (per Blood Windows bootstrap)
- Pinned upstream sources under `build/vendor/` (ignored by Git):

```powershell
New-Item -ItemType Directory -Force -Path build\vendor | Out-Null

# Pinned PresentMon v2.6.1 (in-process ETW capture adapter + license notices)
git clone --depth 1 --branch v2.6.1 https://github.com/GameTechDev/PresentMon.git build\vendor\PresentMon

# Pinned Blood v0.0.25 (upstream license notice verification for MSI packaging)
git clone --depth 1 --branch v0.0.25 https://github.com/anomalyco/blood.git build\vendor\blood
```

### Reproducible Build & Package Commands

Run from 64-bit Windows PowerShell 5.1 at the repository root:

```powershell
# 1. Debug build + blood check + blood lint + 45-test native suite -> build\Redline.exe
.\tools\build.ps1 -Config Debug -Test

# 2. Release build + PE metadata & inbox-DLL import audit -> dist\Redline.exe
.\tools\build.ps1 -Config Release

# 3. Full Release build + notices + MSI + portable ZIP + SHA256SUMS -> dist\
.\tools\build.ps1 -Config Release -Version 1.0.3 -Package
```

*(If MSVC Build Tools live outside default `Program Files` paths and are not indexed by `vswhere.exe`, set `$env:VCVARS64` or `$env:VS_BUILD_TOOLS` before running `.\tools\build.ps1`.)*

---

## Troubleshooting & Known Limitations

- **ETW Capture Access Denied (Win32 Error 5):** Starting a real-time Windows ETW Present trace requires membership in the local **Performance Log Users** group (recommended — no UAC elevation needed at runtime) or running elevated. Click **Enable FPS** in Redline and choose **Yes**. Redline restarts with access and adds only your account to that group; after your next Windows sign-in it no longer needs administrator access. To do it by hand, run this as administrator, then sign out and back in:
  ```cmd
  net localgroup "Performance Log Users" "%USERNAME%" /add
  ```
- **Exclusive Fullscreen:** Non-activating layered Win32 overlays work on windowed and borderless fullscreen games; legacy exclusive fullscreen may prevent desktop layered composition over the swap chain. Background capture and benchmarking continue unaffected.
- **CPU Package Temperature / Power:** Unprivileged user-mode Windows does not expose a universal CPU package temperature/power API across chipsets without a kernel driver. Redline intentionally omits kernel drivers and marks unavailable channels explicitly as **Unavailable**.
- **AMD GPU Testing:** ADLX bindings are implemented, though live hardware testing to date has been performed on Intel UHD + NVIDIA RTX 4050 hardware.
- **No Overclocking / Fan Control / FPS Cap:** Redline is strictly a performance monitor and benchmarking tool — use MSI Afterburner or vendor software if you need hardware tuning.

---

## Documentation

- [SPEC.md](SPEC.md) — Authoritative product, timing, and release specification
- [docs/COMPARISON.md](docs/COMPARISON.md) — Detailed benchmark & architecture comparison vs MSI Afterburner + RTSS, NVIDIA Overlay, Intel PresentMon, AMD Adrenalin, and CapFrameX
- [docs/MEASUREMENT.md](docs/MEASUREMENT.md) — QPC timing math, swap-chain election, Stutter v1 rules, and exact radix replay
- [docs/VERIFICATION.md](docs/VERIFICATION.md) — Full test matrix, runtime measurements, PE import audit, and unverified external gates
- [docs/BLOODLINE.md](docs/BLOODLINE.md) — Optional standalone launch / `--open-report` integration contract
- [CHECKLIST.md](CHECKLIST.md) — Delivery & validation gate tracker
- [CONTRIBUTING.md](CONTRIBUTING.md) · [SECURITY.md](SECURITY.md) · [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) · [LICENSE](LICENSE)
