# Third-Party Notices

Redline is licensed under the [MIT License](LICENSE) and integrates the following upstream open-source components:

## Intel PresentMon (`v2.6.1`)

- **License:** MIT License
- **Copyright:** Intel Corporation
- **Source:** https://github.com/GameTechDev/PresentMon/tree/v2.6.1
- **Pinned commit:** `95d0312ab564d89f4b98278a3501ba347259f6cb`
- **Usage:** In-process `PresentData` ETW capture library compiled statically into `redline_present.lib` (no separate service or CLI wrapper).

## Blood (`0.0.25`)

- **License:** MIT License
- **Copyright:** Anomaly
- **Source:** https://github.com/anomalyco/blood/tree/v0.0.25
- **Pinned commit:** `427981f4d5a53da52eaa1f70b75170bd23c2de46`
- **Usage:** Blood compiler, standard library, runtime, `ui`, and `ui.tokens` packages.

## Windows System APIs

Redline links strictly against inbox Windows 11 system DLLs (including `winsqlite3.dll`, `d3d12.dll`, `DWrite.dll`, `dxgi.dll`, `tdh.dll`, and Win32/UCRT APIs). Windows system libraries are not redistributed and remain subject to the license terms of the installed operating system.

When building the MSI release package (`.\tools\build.ps1 -Config Release -Package`), `.\tools\licenses.ps1` automatically verifies and bundles verbatim upstream license and notice files into `dist/LICENSES/`.
