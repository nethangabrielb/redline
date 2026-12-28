#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')]
    [string] $Config = 'Release',
    [string] $Version = '1.0.1',
    [switch] $SkipPresentMon,
    [switch] $Test,
    [switch] $Package
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

function Import-VsDevEnv {
    if ($env:VSCMD_ARG_TGT_ARCH -eq 'x64') { return }
    $vcvars = $null
    if ($env:VCVARS64 -and (Test-Path -LiteralPath $env:VCVARS64)) {
        $vcvars = $env:VCVARS64
    }
    if (!$vcvars -and $env:VS_BUILD_TOOLS) {
        $cand = Join-Path $env:VS_BUILD_TOOLS 'VC\Auxiliary\Build\vcvars64.bat'
        if (Test-Path -LiteralPath $cand) { $vcvars = $cand }
    }
    if (!$vcvars) {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        if (Test-Path -LiteralPath $vswhere) {
            $install = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
            if ($install) {
                $cand = Join-Path $install 'VC\Auxiliary\Build\vcvars64.bat'
                if (Test-Path -LiteralPath $cand) { $vcvars = $cand }
            }
        }
    }
    if (!$vcvars) {
        $probes = @(
            'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat',
            'C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat',
            'C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat',
            'C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat'
        )
        foreach ($drv in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
            $probes += Join-Path $drv.RootDirectory.FullName 'VSBuildTools\VC\Auxiliary\Build\vcvars64.bat'
        }
        foreach ($probe in $probes) {
            if (Test-Path -LiteralPath $probe) { $vcvars = $probe; break }
        }
    }
    if (!$vcvars) {
        throw 'Visual Studio C++ Build Tools (x64) not found. Run from an x64 Native Tools developer shell, install MSVC x64 Build Tools, or set VCVARS64 / VS_BUILD_TOOLS.'
    }
    $lines = & cmd.exe /d /s /c "`"$vcvars`" >nul && set"
    if ($LASTEXITCODE -ne 0) { throw "Failed to initialize x64 developer environment ($LASTEXITCODE)" }
    foreach ($line in $lines) {
        $eq = $line.IndexOf('=')
        if ($eq -gt 0) {
            $k = $line.Substring(0, $eq)
            $v = $line.Substring($eq + 1)
            [Environment]::SetEnvironmentVariable($k, $v, 'Process')
        }
    }
}

Push-Location -LiteralPath $root
try {
    Import-VsDevEnv
    $blood = (Get-Command blood.exe -CommandType Application).Source
    $bver = (& $blood --version)
    if ($bver -notmatch '^blood 0\.0\.25\b') {
        throw "Redline requires Blood 0.0.25 (found: $bver)."
    }
    Write-Host "[Redline] Toolchain: $bver"

    if (!$SkipPresentMon) {
        Write-Host "[Redline] Building PresentMon adapter ($Config)..."
        & (Join-Path $root 'native\build-present.ps1') -Config $Config
    }
    if (!(Test-Path -LiteralPath (Join-Path $root 'build\lib\redline_present.lib'))) {
        throw 'Missing build/lib/redline_present.lib. Run without -SkipPresentMon first.'
    }

    Write-Host '[Redline] Running blood check & blood lint...'
    & $blood check
    if ($LASTEXITCODE -ne 0) { throw "blood check failed ($LASTEXITCODE)" }
    & $blood lint
    if ($LASTEXITCODE -ne 0) { throw "blood lint failed ($LASTEXITCODE)" }

    if ($Test) {
        Write-Host '[Redline] Running native test suite...'
        & $blood test --engine native
        if ($LASTEXITCODE -ne 0) { throw "blood test failed ($LASTEXITCODE)" }
    }

    if ($Config -eq 'Debug') {
        New-Item -ItemType Directory -Force -Path (Join-Path $root 'build') | Out-Null
        $out = Join-Path $root 'build\Redline.exe'
        Write-Host "[Redline] Building Debug executable: $out"
        & $blood build --dev -o $out
        if ($LASTEXITCODE -ne 0) { throw "Debug build failed ($LASTEXITCODE)" }
    } else {
        New-Item -ItemType Directory -Force -Path (Join-Path $root 'dist') | Out-Null
        $out = Join-Path $root 'dist\Redline.exe'
        Write-Host "[Redline] Building Release executable: $out"
        & $blood build --release -o $out
        if ($LASTEXITCODE -ne 0) { throw "Release build failed ($LASTEXITCODE)" }
    }

    # Verify PE metadata
    $vi = (Get-Item -LiteralPath $out).VersionInfo
    Write-Host "[Redline] Built $out ($((Get-Item -LiteralPath $out).Length) bytes)"
    Write-Host "[Redline] Metadata: Product='$($vi.ProductName)' Description='$($vi.FileDescription)' Version='$($vi.ProductVersion)'"
    if ($vi.ProductName -ne 'Redline') { throw "Unexpected PE ProductName: $($vi.ProductName)" }

    # Verify imports contain only Windows inbox DLLs (no vcruntime140 / msvcp140 / non-inbox deps)
    Import-VsDevEnv
    $dumpbin = Get-Command dumpbin.exe -ErrorAction SilentlyContinue
    if ($dumpbin) {
        $imports = & $dumpbin.Source /nologo /imports $out | Where-Object { $_ -match '^\s+[A-Za-z0-9_.-]+\.dll\s*$' } | ForEach-Object { $_.Trim() } | Sort-Object -Unique
        Write-Host "[Redline] Direct DLL imports ($($imports.Count)): $($imports -join ', ')"
        $forbidden = $imports | Where-Object { $_ -match '^(vcruntime|msvcp|concrt|vcomp|ucrtbased|libclang|blood)' }
        if ($forbidden) {
            throw "Forbidden non-inbox runtime DLL import detected: $($forbidden -join ', ')"
        }
    }

    if ($Package) {
        if ($Config -ne 'Release') { throw '-Package requires -Config Release.' }
        Write-Host '[Redline] Staging third-party notices...'
        & (Join-Path $root 'tools\licenses.ps1')
        Write-Host "[Redline] Building Windows Installer MSI (v$Version)..."
        & (Join-Path $root 'tools\installer.ps1') -Version $Version | Out-Null
        $msi = Join-Path $root "dist\Redline-$Version-x64.msi"
        if (!(Test-Path -LiteralPath $msi)) { throw "Expected MSI not found: $msi" }
        Write-Host "[Redline] Packaged MSI: $msi ($((Get-Item -LiteralPath $msi).Length) bytes)"

        $stage = Join-Path $root 'build\portable-stage'
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        Copy-Item -LiteralPath $out -Destination (Join-Path $stage 'Redline.exe') -Force
        foreach ($doc in @('LICENSE', 'THIRD_PARTY_NOTICES.md')) {
            $docPath = Join-Path $root $doc
            if (Test-Path -LiteralPath $docPath) {
                Copy-Item -LiteralPath $docPath -Destination (Join-Path $stage $doc) -Force
            }
        }
        Copy-Item -LiteralPath (Join-Path $root 'dist\LICENSES') -Destination (Join-Path $stage 'LICENSES') -Recurse -Force

        $zip = Join-Path $root "dist\Redline-$Version-x64-portable.zip"
        if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
        Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal -Force
        Remove-Item -LiteralPath $stage -Recurse -Force
        Write-Host "[Redline] Packaged Portable ZIP: $zip ($((Get-Item -LiteralPath $zip).Length) bytes)"

        $sumsPath = Join-Path $root 'dist\SHA256SUMS.txt'
        $sumLines = foreach ($artifact in @($msi, $zip, $out)) {
            $item = Get-Item -LiteralPath $artifact
            $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            "$hash  $($item.Name)"
        }
        [IO.File]::WriteAllText($sumsPath, (($sumLines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
        Write-Host "[Redline] Wrote checksums: $sumsPath"
    }
} finally {
    Pop-Location
}
