# Contributing to Redline

Thank you for your interest in contributing to Redline!

## Toolchain Compatibility Notice

Redline is currently built and verified against **Blood `0.0.25`** (pinned in `package.blood` and `package.lock`). Blood is an evolving pre-1.0 language and standard library; syntax, FFI, UI APIs, and package manifests in this repository may not be forward- or backward-compatible with other pre-1.0 or post-1.0 Blood toolchains without explicit migration.

## Prerequisites (Windows 11 x64)

1. **Blood `0.0.25`** installed on `PATH` (`blood --version` must start with `blood 0.0.25`).
2. **Visual Studio C++ Build Tools (x64)** and **Windows 11 SDK** (`cl.exe`, `lib.exe`, `dumpbin.exe`).
3. **Pinned upstream vendor sources** checked out under `build/vendor/` (ignored by Git):

```powershell
mkdir build\vendor -Force

# Pinned Intel PresentMon v2.6.1 (used by native/build-present.ps1 and tools/licenses.ps1)
git clone --depth 1 --branch v2.6.1 https://github.com/GameTechDev/PresentMon.git build\vendor\PresentMon

# Pinned Blood v0.0.25 (used by tools/licenses.ps1 to verify upstream notices)
git clone --depth 1 --branch v0.0.25 https://github.com/anomalyco/blood.git build\vendor\blood
```

## Building & Testing

Run from 64-bit Windows PowerShell 5.1 at the repository root:

```powershell
# Full Debug build + blood check + blood lint + 45-test native suite
.\tools\build.ps1 -Config Debug -Test

# Full Release build + notices + per-user MSI
.\tools\build.ps1 -Config Release -Version 1.0.0 -Package
```

If Visual Studio Build Tools are installed in a non-standard directory not discovered by `vswhere.exe`, set `$env:VCVARS64` or `$env:VS_BUILD_TOOLS` before running `.\tools\build.ps1`.

## Engineering & Measurement Principles

Before submitting changes, please review [SPEC.md](SPEC.md) and [docs/MEASUREMENT.md](docs/MEASUREMENT.md):

- **No game injection, no custom kernel drivers, no anti-cheat workarounds.** Redline captures via ETW and renders via a non-activating layered Win32 window.
- **No fabricated or substituted metrics.** Unsupported sensors must remain explicitly unavailable (never substituted with `0`). Do not claim causation from 1 Hz hardware readings.
- **Keep hot paths allocation-free and bounded.** Capture and overlay updates must never block on SQLite disk I/O or UI rendering.
- **Zero non-inbox runtime DLLs.** `.\tools\build.ps1` verifies PE imports via `dumpbin /imports`; do not introduce dynamic VC++ redistributable (`vcruntime140.dll`, `msvcp140.dll`) or external runtime dependencies.
- **Honest verification.** Run `blood check`, `blood lint`, and `blood test --engine native` before opening a pull request, and clearly state what was measured vs. what could not be verified in your environment.
