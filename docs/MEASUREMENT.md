# Redline Measurement Algorithms & Limitations

This document specifies how Redline collects, filters, aggregates, and stores performance telemetry.

## 1. Clock & Timing Source

- **Clock:** Windows `QueryPerformanceCounter` (QPC), converted once per event to integer microseconds (`(qpc / hz) * 1_000_000 + (qpc % hz) * 1_000_000 / hz`). Subtracting adjacent converted timestamps telescopes cleanly without cumulative rounding drift.
- **Present FPS:** Redline measures the elapsed time between successive `Present` calls on the target process's elected primary swap chain, collected in-process via PresentMon v2.6.1 (`PresentData`). It is explicitly labeled **Present FPS** in the dashboard — it is not a count of unique frames scanned out to the display, and Redline never mixes in another timing source or sums multiple swap chains.
- **Timestamps in SQLite:** `runs.started` stores wall-clock Unix UTC seconds (for display and retention only). `runs.origin_us` stores the absolute QPC microsecond origin of the run. All persisted `Frame.at_us` and `Sensor.at_us` values are relative microsecond offsets from `origin_us`.

## 2. Primary Swap-Chain Election

Games may create auxiliary swap chains (launchers, splash windows, UI overlays, or video decoders).

- During the initial 250 ms (or first 256 events, buffered in a fixed prefix), Redline tallies completed vs discarded `Present` events per `(pid, swap_chain)` address.
- Completed `Present` events take precedence over discarded-only chains; ties break by total count.
- Once elected, switching to a replacement swap chain requires a challenger to win by more than 2× across **two consecutive 500 ms windows**.
- A swap-chain switch inserts an explicit `GAP` marker so intervals are never bridged across chains.

## 3. Gaps, Loss & Discontinuities

- Genuine long frames (real stalls) are preserved verbatim.
- Intervals are excluded from statistics and explicitly marked `GAP` (and `LOST` where ETW reports dropped events) on:
  - Missing or non-monotonic timestamps (`at <= last`)
  - Process or swap-chain identity changes
  - Focus/window discontinuities
  - PresentMon ETW loss indicators or picker/channel overflow
- Capture gaps are displayed as vertical amber rails on timelines and counted separately from stutters.

## 4. Frame Rate & Percentile Statistics

- **Average FPS:** `1,000,000 * valid_count / valid_elapsed_us` (= `1,000 / mean_valid_ms`).
- **Live FPS:** Computed from all valid intervals ending inside the last second of the **capture clock**, within the 8,192-frame preallocated ring buffer. The capture clock is the timestamp of the newest ETW event of any process that Windows has delivered. Windows hands events over in batches, so measuring against the wall clock would mistake late delivery for missing frames. Redline also flushes its own session every 100 ms to keep that clock close to real time.
- **Live frame time:** `1,000 / live FPS`, so both numbers always agree.
- **0 FPS vs unavailable:** If the capture clock moves on for at least one second with no new frame, the game really stopped presenting: Redline shows `0 FPS` and the time since the last frame. If the capture clock itself stops for three seconds, FPS is unavailable (`—`).
- **Frame-time graph:** Time is divided into equal slots aligned to the session clock (100 ms in the overlay). The line is the mean frame time per slot. Each counted stutter is drawn in red up to its real peak, so averaging never hides it. The scale moves in fixed steps, and at most 2% of frames may exceed it.
- **1% Low and 0.1% Low:** Computed as `1,000 / mean_ms` of the slowest `ceil(N / 100)` and `ceil(N / 1000)` valid intervals respectively. Reported as **Collecting** (`0.0`) until at least 100 valid intervals (for 1% low) or 1,000 valid intervals (for 0.1% low) exist.
- **Percentiles:** Median uses the midpoint of the two central valid intervals; `p95`, `p99`, and `p99.9` use nearest-rank indexing on valid intervals.
- **Live vs Saved Precision:**
  - During live capture, Redline uses a fixed-memory 82,944-bin histogram (1 µs resolution up to 32.767 ms, then 1,024 bins per octave) with zero per-frame heap allocations or sorting. If any bin above 32.767 ms holds distinct durations, live lows/percentiles are explicitly prefixed with `~` (approximate).
  - On session or benchmark finalization, the background writer computes **exact** final lows and percentiles outside the capture path (via in-memory sort for `N <= 131,072` or exact multi-pass 2,048-way radix selection over stored frame chunks for larger runs).

## 5. Stutter Detection (Stutter v1)

- **Warm-up:** Requires 9 consecutive uninterrupted valid intervals before classifying.
- **Candidate Spike (`SPIKE`):** A valid interval `dt` that is BOTH:
  1. At least **2×** the median of the immediately preceding 9 valid intervals, **AND**
  2. At least **8 ms (8,000 µs)** higher than that median.
  (Implemented without sorting by counting how many of the 9 predecessors are `<= min(dt / 2, dt - 8000)` and testing `hits >= 5`.)
- **Baseline Adaptation:** All valid intervals (including stalls) enter the rolling 9-frame baseline. Sustained slowdowns adapt into the baseline rather than flagging every frame forever.
- **Grouping (`STUTTER`):** Candidate spikes separated by `<= 250 ms` (`250,000 µs`) chain into a single stutter event; the first sample carries `STUTTER` and increments the event count.
- **Reset:** Any `GAP` or `LOST` boundary resets the warm-up streak and active stutter group. Benchmarks never inherit stutter state across a benchmark start boundary.
- **Interpretation:** Stutter v1 detects timing anomalies only. Cadence changes (e.g. menu-to-gameplay frame cap switches) can trigger a marker, and coincident 1 Hz hardware readings never prove causation.

## 6. Hardware Sensor Polling & Alignment

- Hardware metrics are polled on a separate worker thread at **1 Hz** only when an active recording, visible overlay, or open dashboard needs them. When idle in the tray with no active game, hardware handles are closed.
- Unknown or unsupported readings are represented as negative values (`-1.0` / `-1`), never `0`.
- Readings older than 3 seconds without a fresh sample expire to unavailable.
- When inspecting a frame spike on a timeline, Redline looks up the nearest 1 Hz hardware sample within ±1.0 s and explicitly displays the timestamp offset and 1-second resolution notice.

## 7. Known Limitations

- **ETW Permissions:** Requires Performance Log Users group membership or elevation; without it, PresentMon returns Win32 Error 5.
- **Exclusive Fullscreen:** Non-activating layered Win32 overlays are guaranteed for windowed and borderless fullscreen games, not legacy exclusive fullscreen.
- **Hardware Coverage:** CPU utilization, CPU clock, RAM, process working set, and DXGI/WDDM GPU metrics work across Windows 11 systems; extended GPU metrics depend on NVML (NVIDIA), ADLX (AMD), or IGCL (Intel). Unprivileged user-mode Windows does not expose universal CPU package temperature/power across all chipsets without kernel drivers, so Redline intentionally omits them rather than shipping a driver.
- **No Anti-Cheat Workarounds:** Redline performs zero DLL injection, zero hooking, and zero game memory reads.
