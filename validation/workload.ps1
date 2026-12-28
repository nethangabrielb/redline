[CmdletBinding()]
param(
    [ValidateSet('cpu','gpu')][string]$Mode = 'cpu',
    [ValidateRange(0,120)][int]$Warmup = 5,
    [ValidateRange(1,300)][int]$Seconds = 15,
    [ValidateRange(160,3840)][int]$Width = 1280,
    [ValidateRange(120,2160)][int]$Height = 720,
    [string]$Output = 'build\validation\run.csv',
    [switch]$NoActivate,
    [switch]$BuildOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$dir = Join-Path $root 'build\validation'
New-Item -ItemType Directory -Force $dir | Out-Null
$exe = Join-Path $dir 'RedlineWorkload.exe'
$compile = 'cl.exe /nologo /std:c++17 /O2 /EHsc /W4 /WX /MT /DUNICODE /D_UNICODE /Fo:workload.obj /Fe:RedlineWorkload.exe "..\..\validation\workload.cpp" user32.lib d3d11.lib dxgi.lib d3dcompiler.lib'
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'x64 MSVC tools not found.' }
    $compile = 'call "' + $vs + '\Common7\Tools\VsDevCmd.bat" -no_logo -arch=x64 -host_arch=x64 && ' + $compile
}
Push-Location $dir
try {
    & $env:ComSpec /d /c $compile
    if ($LASTEXITCODE) { throw "MSVC exited $LASTEXITCODE" }
} finally { Pop-Location }
if (!$BuildOnly) {
    $options = @('--mode',$Mode.ToLowerInvariant(),'--warmup',$Warmup,'--seconds',$Seconds,'--width',$Width,'--height',$Height,'--output',$Output)
    if ($NoActivate) { $options += '--no-activate' }
    & $exe @options
    if ($LASTEXITCODE) { throw "Workload exited $LASTEXITCODE" }
}
