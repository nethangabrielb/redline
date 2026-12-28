#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$vendor = Join-Path $root 'build/vendor'
$compiler = (Get-Command blood.exe -CommandType Application).Source
$installed = Split-Path (Split-Path $compiler)
if ((& $compiler --version) -notmatch '^blood 0\.0\.25\b') {
    throw 'Redline requires Blood 0.0.25.'
}

# The UI and the linked runtime share the Blood distribution notices. Check
# both distributions before shipping a single verbatim copy of each file.
$sources = [ordered]@{
    'PresentMon-LICENSE.txt' = 'PresentMon/LICENSE.txt'
    'PresentMon-THIRD_PARTY.txt' = 'PresentMon/THIRD_PARTY.txt'
    'Blood-LICENSE.txt' = 'blood/LICENSE'
    'Blood-THIRD-PARTY-NOTICES.md' = 'blood/THIRD-PARTY-NOTICES.md'
    'UNICODE-LICENSE.txt' = 'blood/UNICODE-LICENSE.txt'
}
foreach ($path in $sources.Values) {
    $source = Get-Item -LiteralPath (Join-Path $vendor $path)
    if (!$source.Length) { throw "Empty notice: $path" }
    if ($path.StartsWith('blood/')) {
        $local = Join-Path $installed $source.Name
        if ((Get-FileHash -LiteralPath $local).Hash -ne (Get-FileHash -LiteralPath $source.FullName).Hash) {
            throw "Installed and pinned Blood notices differ: $path"
        }
    }
}
$out = [IO.Directory]::CreateDirectory((Join-Path $root 'dist/LICENSES')).FullName
foreach ($entry in $sources.GetEnumerator()) {
    Copy-Item -LiteralPath (Join-Path $vendor $entry.Value) -Destination (Join-Path $out $entry.Key) -Force
}
@'
Redline Gaming Performance Monitor - third-party software

PresentMon v2.6.1 capture code (MIT), Intel Corporation
https://github.com/GameTechDev/PresentMon/tree/v2.6.1
See PresentMon-LICENSE.txt and PresentMon-THIRD_PARTY.txt.

Blood 0.0.25 UI, UI tokens, standard library and runtime (MIT), Anomaly
https://github.com/anomalyco/blood/tree/v0.0.25
See Blood-LICENSE.txt, Blood-THIRD-PARTY-NOTICES.md and UNICODE-LICENSE.txt.

These upstream notices describe entire projects. Inclusion of a notice does
not mean every upstream component ships in Redline.

Redline uses system APIs provided by Windows 11, including Windows SQLite.
Windows system DLLs are not redistributed. They remain part of Windows and
are subject to the license terms of the installed operating system.
'@ | Set-Content -LiteralPath (Join-Path $out 'NOTICES.txt') -Encoding Ascii
