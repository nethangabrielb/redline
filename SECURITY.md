# Security Policy

## Security Posture

Redline is intentionally designed with a minimal attack surface:

- **No custom kernel drivers** (no `RTCore64`, `WinRing0`, or third-party kernel modules).
- **No DLL injection, API hooking, or game process memory reads.** Frame capture uses standard Windows Event Tracing (ETW) via PresentMon's in-process collector, and the overlay uses a standard non-activating Win32 layered window.
- **No network telemetry, cloud accounts, or auto-updater services.** All data stays locally in `%LOCALAPPDATA%\Redline\redline.sqlite`.
- **Per-user installation (`asInvoker`).** Redline installs under `%LOCALAPPDATA%\Programs\Redline\` without requiring administrator privileges. Real-time ETW capture on Windows only requires standard **Performance Log Users** group membership (or optional elevation).
- **Windows inbox DLLs only.** Release binaries link against 30 inbox Windows 11 DLLs with zero third-party runtime redistributables.

## Reporting a Vulnerability

If you discover a security issue in Redline (for example, in FFI boundaries, SQLite query handling, installer scripts, or native C/C++ adapters), please report it privately via GitHub Security Advisories or by opening a minimal issue requesting a private contact channel before posting exploit details publicly.

Please include:

- Affected version / commit hash and Windows 11 build
- Steps to reproduce or minimal proof of concept
- Potential impact and suggested fix (if known)
