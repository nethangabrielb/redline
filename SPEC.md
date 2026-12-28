# Redline — Gaming Performance Monitor

**Product specification · Windows x64 · Blood 0.0.25**

Install once, launch a game, press **Alt+F**. See how smoothly the game runs without setting up sensors, installing a second overlay app, or leaving the game. Afterward, find the worst stutters and compare the run with a previous session.

**First priority: protect the game's frame pacing.** Keep the resident monitor small and quiet. A feature that adds measurable stutter stays off the gameplay path until it meets the overhead budget.

Redline is standalone. Bloodline can launch a game and open its Redline report later, but neither application requires the other.

## The first session

1. One installer includes the capture components and their licenses. No separate RTSS, Afterburner, Blood toolchain, account, subscription, or cloud connection. Explain any Windows permission request before prompting.
2. Redline runs in the tray. Detect available sensors and the active game's rendering process, not its launcher. If detection is ambiguous, let the player select the process from the tray and remember it for that game.
3. Begin a local session when the game starts presenting frames. Keep the overlay hidden until requested. Toggling it never starts or stops capture.
4. **Alt+B** starts a benchmark inside the session. Press again to save just that interval. Confirm both actions without stealing focus. On game exit, finalize the session and mark any unfinished benchmark as interrupted.
5. Open the report from the tray or game history. The player can disable automatic history, delete saved runs, or quit Redline completely. Record metrics, not gameplay video, audio, or keystrokes.

## Overlay

Default: **Minimal**, upper left, one readable FPS value. No logo, decorative gauges, or permanent dashboard over the game. Use aligned digits, explicit units, a subtle contrast backing, and DPI-aware scaling. Never capture mouse clicks or keyboard focus.

| Shortcut | Preset | Visible information |
| --- | --- | --- |
| Alt+1 | Minimal | FPS only |
| Alt+2 | Compact | FPS, frame time, GPU temperature in one line |
| Alt+3 | Performance | FPS, frame-time graph, GPU and CPU load, RAM usage |
| Alt+4 | Hardware | CPU and GPU names, load, clocks, temperatures, power, VRAM and RAM |
| Alt+5 | Benchmark | Recording state, elapsed time, average FPS, 1% and 0.1% lows, frame-time graph |

**Alt+P** cycles corners. **Alt+Up / Alt+Down** changes scale. Allow rebinding; show shortcut conflicts and keep equivalent tray actions available. A preset changes the view, not what gets recorded.

Optional editor: live preview, metric ordering, horizontal or vertical layout, position, scale, colors and background opacity. Each game inherits global defaults unless overridden. Reset restores inheritance. Hide unsupported sensors; mark temporarily stale values unavailable rather than showing zero or a frozen reading.

## Live view and reports

Lead with the frame-time timeline, not a wall of gauges. Selecting a spike aligns the hardware readings to the same moment. Show the sampling interval and gaps so a one-second sensor sample never looks like per-frame evidence.

- **Live:** game, capture state, FPS, frame time, overall and per-core CPU load, GPU utilization, RAM and VRAM. Add temperature, clock and power readings only where supported.
- **History:** group sessions and benchmarks by game. Save duration, hardware, driver version and resolution when available. Revisit the timeline without relaunching the game.
- **Compare:** choose two runs side by side. Show changes in average FPS, lows, frame pacing and stutter counts. Flag different drivers, resolutions, durations or incomplete data. Treat bottlenecks as hypotheses, not diagnoses. A coincident spike does not prove a cause.

### Measurement contract

- Use PresentMon's time between Present calls for the selected process and primary swap chain. Label this **present FPS** in details. It is not a count of unique frames seen on the display. Never sum multiple swap chains or silently mix in another timing source.
- Average FPS = 1,000 divided by the mean valid frame interval in milliseconds. Live FPS uses a rolling one-second window. For each low, use the same calculation on the slowest 1% or 0.1% of intervals, rounding the sample count up. Show “Collecting” until at least 100 or 1,000 intervals respectively.
- Keep real long frames. Exclude missing, invalid and discontinuous intervals; mark capture gaps explicitly. Never bridge a pause, process change or swap-chain switch with a synthetic long frame.
- Flag candidate stutters against recent frame times. Document and version the threshold and grouping rule before shipping comparisons. Let the player inspect the raw timing behind each marker.

## Windows implementation

- **Target:** Windows 11 x64 first, native MSVC target. Pin Blood 0.0.25 in the package manifest. Development requires Clang 16+, LLD, MSVC C++ Build Tools and the Windows SDK. Windows and Blood UI support are experimental; verify on real hardware before expanding scope.
- **Blood first:** write the tray, game detection, capture coordination, sample buffers, statistics, overlay, dashboard and history in Blood. Use direct bindings to Windows and vendor APIs. Keep any required C/C++ adapter limited to calls and data exchange; no second application runtime.
- **Capture:** use the PresentMon console and CSV for prototyping and reference measurements only. For shipping, use the PresentMon collection library behind a small native interface that passes batched, fixed-size frame records to Blood. Preserve timestamps, process and swap-chain identity, and loss indicators. Validate against the reference before replacing the prototype. No per-frame text parsing or separate console process during play.
- **Display:** Blood native UI for the dashboard. Prototype a separate transparent, non-activating Win32/DirectComposition overlay for windowed and borderless games. Follow the game across monitors and hide when it loses focus. No game injection, memory modification, custom kernel driver or anti-cheat bypass.
- **Recovery:** if the overlay cannot display, keep monitoring where supported and explain the limitation in the tray. If capture access is denied, show the permission needed and a retry action. Never report a successful benchmark without valid frame data. If storage fails, keep live readings available and mark the recording unsaved.

### While a game is running

- **Idle:** wait for game or user activity. No busy polling, continuous GPU rendering or sensor sampling when no game or live view needs it. Load the dashboard on demand; release its rendering resources when closed to the tray.
- **Capture every frame, paint only changes.** In Blood, reuse preallocated ring buffers and update rolling counters. After warm-up, no per-frame heap allocations, sorting, string formatting, disk writes or waits for the UI in the frame ingestion path. Never block capture on a slow consumer. Report overflow as a gap, not a stutter or a silently complete benchmark.
- **Separate update rates.** Refresh overlay numbers at most 4 times per second and visible graphs at most 15 times per second. Redraw immediately on user actions. Hide the overlay without rendering it. Poll hardware at 1 Hz by default, only for visible or recorded metrics. A slower display must never downsample benchmark data.
- **Defer expensive work.** Batch compact timeline writes to local SQLite on a background task, off the capture path. Calculate final lows, stutter groups and comparisons outside ingestion. With history disabled and no active benchmark, keep only bounded live data in memory. Under load, skip graph refreshes before sacrificing frame records.

## Delivery order and release checks

1. **Prove the core loop first.** On Windows 11, build a native Blood window, read real hardware counters, capture a running game, and toggle a click-through FPS overlay. Compare the same capture interval with PresentMon. Test focus changes, game exit, denied access and missing sensors.
2. **Make it usable without setup.** Ship one installation path, automatic game targeting, all five presets, shortcuts, per-game preferences and the live dashboard. Test on a clean machine without developer tools or RTSS.
3. **Make performance changes explainable.** Add one-hotkey benchmarks, session history, stutter markers and run comparisons. Validate calculations against recorded traces including short runs, gaps and real stalls. Confirm interrupted runs survive restart and are labeled correctly.
4. **Integrate optionally with Bloodline** after the standalone workflow works. Keep telemetry reusable without requiring Bloodline or Task Manager to be installed.

## Performance release gates

These are targets, not measured results. Count the whole installation, including helpers, not just the visible window.

| State | Budget |
| --- | --- |
| Tray idle | Under 0.1% total CPU and 30 MB working set |
| Monitoring, dashboard closed, including Minimal overlay | Under 1% total CPU and 30 MB working set |
| Dashboard open | Under 100 MB working set |
| Launch to tray ready | Under one second |
| Gameplay | Added median frame time under both 0.2 ms and 1% of baseline; no repeatable regression in p99 frame time or stutter rate beyond baseline variation |

On the same machine, replay the same warmed-up scene with Redline off, recording with the overlay hidden, and recording with an overlay visible. Alternate the order and repeat each condition. Use the same independent measurement setup throughout, including the off baseline. Test both a GPU-bound scene and a high-refresh CPU-bound scene. Check every preset, not just Minimal. Report hardware, driver, settings, CPU, working set, median and p99 frame times, stutters per minute and capture gaps. If run-to-run noise masks the budget, report the result as inconclusive, not a pass.

**Outside the first release:** overclocking, voltage or fan control, FPS limiting, guaranteed exclusive-fullscreen support and non-Windows ports. Never promise universal game or anti-cheat compatibility.

## Technical references

[Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25) · [Windows toolchain](https://github.com/anomalyco/blood/blob/v0.0.25/docs/windows-bootstrap.md) · [Blood UI](https://github.com/anomalyco/blood/tree/v0.0.25/pkg/ui) · [PresentMon capture and permissions](https://github.com/GameTechDev/PresentMon) · [Console metrics](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md)
