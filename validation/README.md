# Redline developer validation

This is an external D3D11 test process and offline reader. Neither is part of the app or its runtime. Use **64-bit Windows PowerShell 5.1** from the repository root on an interactive Windows 11 desktop, with x64 MSVC, a Windows SDK and a hardware D3D11 feature-level 11 device. The build uses the current x64 developer shell or locates the installed toolset via vswhere. No installer, elevation, injection, input monitoring or screen capture is needed by the workload.

## Run

~~~powershell
.\validation\workload.ps1 -BuildOnly
$exe = '.\build\validation\RedlineWorkload.exe'
& $exe --mode cpu --warmup 5 --seconds 15 --width 1280 --height 720 --output build/validation/cpu.csv
& $exe --mode gpu --warmup 5 --seconds 15 --width 1280 --height 720 --output build/validation/gpu.csv
.\validation\compare.ps1 -Trace build/validation/cpu.csv
~~~

Or build and run in one step: `.\validation\workload.ps1 -Mode gpu -Seconds 10 -Output build/validation/scene.csv`. Defaults: cpu, 5 s warm-up (0–120), 15 s measurement (1–300), 1280 × 720 client pixels (160–3840 × 120–2160), output `build/validation/run.csv`. Existing output is overwritten after measurement; use a fresh filename in an existing directory and check the exit code before reading it. Use `--no-activate` or `-NoActivate` to show without requesting initial focus. The window remains focusable, movable, resizable and closable. Select **Redline validation workload** manually in Redline; the window class is `RedlineValidationClass`. Allow enough warm-up to select and start recording **before** measurement. Leave the app recording until the workload stops.

Both modes draw a rotating 3D lattice into one windowed flip-discard chain, calling Present(0,0) without a frame limiter. CPU mode submits 960 small draws with individual dynamic updates per frame. GPU mode submits 180 larger shapes with a 384-iteration pixel shader. These are load **targets**, not proof of a bottleneck. Confirm with independent occupancy and resolution scaling; small windows can be CPU-limited in either mode. Compositor pacing, occlusion, driver caps, hybrid routing, software/remote desktops and power policy can defeat the intended load. No WARP fallback. Unsupported hardware, unavailable driver telemetry or denied ETW access is not a zero measurement.

## Compare the same process and interval

In a second PowerShell window start the official 2.6.1 x64 console first. Use a distinct session name and leave margin for startup, warm-up, measurement and draining. Run **one** workload as above in the original shell. Let the reference terminate and flush before reading.

~~~powershell
& .\build\vendor\PresentMon-2.6.1-x64.exe --process_name RedlineWorkload.exe --session_name RedlineValidationReference --no_track_input --no_console_stats --v1_metrics --qpc_time --output_file build/validation/ref.csv --timed 40 --terminate_after_timed
~~~

Keep dropped presents. Do not restart as admin, stop another trace or alter system permissions. Without ETW rights, required providers or compatible drivers, record the reference as unavailable. Do not substitute a different clock or use display refresh as ground truth. The reference writes its own CSV and can add overhead. Use the same independent setup in each arm, including baseline.

~~~powershell
.\validation\compare.ps1 -Trace build/validation/cpu.csv -PresentMon build/validation/ref.csv
# Optionally supply the actual closed Redline database and numeric run ID as well or instead:
.\validation\compare.ps1 -Trace build/validation/cpu.csv -Database $databasePath -RunId $recordedRunId
~~~

The optional database reader uses Windows winsqlite3 read-only, schema 1, ordered 32-byte Frame records from chunks of up to 128. Choose a finished, uninterrupted recording spanning the test. It adds runs.origin_us to Frame.at_us, never runs.started (wall time). Use only simultaneous recordings from the **same machine and boot**. PID, swap-chain address and QPC can be reused. A zero-match result is not an acceptable cross-check.

### Interpreting the output

- Workload CSV contains measured calls only. The fixed 524,288-entry array is allocated before warm-up; no workload trace I/O occurs during sampling. A row identifies mode, decimal PID, hexadecimal chain pointer, QPC Hz, configured seconds, intended begin/end ticks, incomplete flag, zero-based index, entry/return ticks, hexadecimal HRESULT, client width/height in pixels and gap_before. Exit 0 means the timer elapsed without a fatal error or trace cap; 2 marks early close, capacity, Present failure or fewer than two samples; 1 indicates setup, rendering or I/O failure. A failure may leave no usable CSV. Reject incomplete or interrupted trials and check for minimized, resized or obscured windows even when exit is 0.
- PresentMon v1 uses integer QPCTime or TimeInQPC, not v2 CPUStartQPC, milliseconds or display times. Restrict both external streams to the first measured call entry through the last return inclusive, then filter by PID and chain. For SQLite, floor each endpoint to absolute QPC microseconds. Match events one-to-one in order inside each call's inclusive entry/return bracket. CountDelta is source calls minus workload calls; Missing and Extra are unmatched calls and events even when totals agree. OtherIdentity counts excluded in-window rows. A clipped recording can look like loss. Event stamping outside a call, pointer aliases, rounding and ETW loss can also prevent pairing. An absence of matches in the selected window or identity raises an error if no rows qualify.
- Statistics are **independent** for each source, not just matched pairs. Workload uses entry-to-entry QPC, PresentMon successive event QPC, Redline stored dt_us. No interval crosses into the window from outside. The workload and ETW stamps need not coincide within Present. Missing events can merge intervals in the reference; mismatches are reported separately, not automatically labeled data loss. Gaps counts marked boundaries and invalid intervals, including resize/move/minimize discontinuities, non-S_OK workload calls and their successor, Redline gap/loss flags, identity breaks or nonpositive time. LostMarkers is the number of selected Redline LOST flags, not an estimate of dropped frames. PresentMon CSV alone cannot identify all ETW loss. Do not treat mismatch-contaminated pacing as a clean benchmark.
- Median uses the two central intervals' midpoint; p99 is nearest rank. Average FPS is 1,000 / mean interval in ms; Low1FPS and Low01FPS use the mean of the slowest ceil(N/100) and ceil(N/1000) valid intervals respectively. Blank until 100 or 1,000 intervals. Stutter v1 compares each valid interval to the previous nine uninterrupted valid intervals' median: at least twice that median **and** at least 8 ms higher. Include stalls in the rolling baseline. Chain candidates at most 250 ms apart, reset on gaps, divide group count by valid elapsed minutes. Short runs are smoke checks only.

For overhead trials, alternate and repeat Redline off, recording hidden and each visible preset. Keep resolution, scene, driver, power settings and measurement method fixed. Report hardware, workload settings, CPU and working set separately alongside timing and gaps. Repeat noisy comparisons; if noise masks either budget, the result is inconclusive.
