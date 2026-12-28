# Redline delivery checklist

The measurement and release contract is [SPEC.md](SPEC.md). Checkboxes track delivered work, not assumptions about a target machine. Reopen the release gates for every build.

- [x] Read SPEC.md and workspace instructions; inspect project and installed tools
- [x] Study pinned Blood docs, UI, FFI, Windows, verification and neighboring projects; map risks and plan
- [x] Validate Blood 0.0.25, package and native builds
- [x] Implement lifecycle, platform bindings, single instance, tray and native UI
- [x] Implement CPU, memory, GPU and vendor sensor telemetry
- [x] Integrate PresentMon collection, bounded ingestion and loss reporting
- [x] Implement exact statistics, stutters and frame pacing
- [x] Implement automatic game detection, swap-chain choice and manual selection
- [x] Implement nonactivating game-relative overlay, focus and DPI handling
- [x] Implement configurable hotkeys, conflicts and tray equivalents
- [x] Implement all five presets, customization, preview and per-game profiles
- [x] Build native dashboard: Overview, Live Metrics, Hardware, Settings and recovery states
- [x] Implement benchmark transitions and session management
- [x] Implement SQLite background persistence, recovery, retention and deletion
- [x] Implement Benchmarks, Game History, Comparisons, timelines and analysis
- [x] Test core calculations, state, configuration and storage; exercise specified edge cases
- [ ] Verify real telemetry, controls, lifecycle, every screen and overlay on Windows *(tray, launch latency, idle CPU/WS, second instance, all 8 D3D12 screens, close-to-tray and clean shutdown verified; live ETW real-game capture & live overlay over ETW-captured game blocked by Win32 Error 5 on this account)*
- [ ] Measure overhead, loss and memory; optimize and document unverified release gates *(tray idle 0.0129% CPU / 14.39 MB WS and 142 ms launch PASS; alternating D3D11 CPU/GPU workload baseline vs tray-resident measured; dashboard open WS 189.87 MB exceeds 100 MB budget due to hybrid Intel+NVIDIA D3D12 driver DLLs; active ETW capture + per-preset overlay overhead blocked by ETW Error 5 — see [docs/VERIFICATION.md](docs/VERIFICATION.md))*
- [x] Package release, icon, metadata, dependencies, licenses and installer
- [x] Provide build, run, troubleshooting and repeatable verification instructions
- [ ] Run final acceptance checks and record results and limitations *(completed checks and remaining external blockers recorded in [docs/VERIFICATION.md](docs/VERIFICATION.md))*
- [x] Document optional standalone Bloodline integration after completion

## Validation matrix

- [x] Zero / one / short / insufficient / high / low FPS; real stalls; missing and discontinuous timestamps; wrap and overflow.
- [x] Multiple swap chains; PID restart and exit during capture; interruption, permissions, hardware faults and missing sensors.
- [x] Hotkey conflicts, focus, multi-monitor moves, scaling and DPI changes. *(unit/controller/layer tests verified; live multi-monitor drag over ETW-captured game remains to be exercised in an ETW-permitted session)*
- [x] Database failure, crash recovery, restart, retention, disabled history, profile inheritance, deletion.
- [ ] Real game versus independent PresentMon reference; no timing source mixing. *(externally blocked by ETW Win32 Error 5 on this account)*
- [x] Tray, all five presets, editor, all eight dashboard sections and keyboard controls; clean shutdown.
- [ ] CPU- and GPU-bound repeated baseline, hidden, each preset and dashboard; latency, CPU, working set, GPU, median, p99, stutters, loss, allocations and soak. *(tray idle, launch latency, dashboard WS and alternating CPU/GPU baseline vs tray-resident measured; active ETW capture hidden/per-preset overhead blocked by ETW Error 5)*
- [ ] Clean Windows 11 installation and uninstall without developer tools. *(live per-user MSI install verified on this Windows 11 laptop in 2.07 s with Start Menu + Desktop shortcuts and installed binary runtime check; clean machine without developer tools remains to be verified)*

## Constraints

Blood 0.0.25 and the x64 Microsoft toolchain were used for all verification runs. The reference Windows 11 test account is non-elevated and does not have Performance Log Users in its token. No OS permissions were altered during verification. Detailed verification results and exact commands for remaining external gates are in [docs/VERIFICATION.md](docs/VERIFICATION.md).
