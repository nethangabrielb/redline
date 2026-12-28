[CmdletBinding()]
param([ValidateSet('Debug','Release')][string]$Config = 'Release')
$ErrorActionPreference = 'Stop'
if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64') { throw 'Run in an x64 Visual Studio developer environment.' }
$root = Split-Path $PSScriptRoot -Parent
$vendor = Join-Path $root 'build\vendor\PresentMon'
$obj = Join-Path $root "build\PresentData\$Config"
$stage = Join-Path $obj 'PresentData'
$common = Join-Path $obj 'IntelPresentMon\CommonUtilities'
$lib = Join-Path $root 'build\lib'
New-Item -ItemType Directory -Force -Path $stage,$common,$lib | Out-Null

# v2.6.1: PresentData includes the full console's cereal logger and replay
# timer unconditionally. Specialize only build-local copies for live ETW:
# omit logging statements, latency diagnostics and ETL replay pacing. Keep
# provider, event decoding, correlation and session control code upstream.
Copy-Item "$vendor\PresentData\ETW" $stage -Recurse -Force
foreach ($name in 'Hash.h','Meta.h') {
    Copy-Item "$vendor\IntelPresentMon\CommonUtilities\$name" $common -Force
}
$units = Get-ChildItem "$vendor\PresentData\*" -File -Include *.h,*.hpp,*.cpp
foreach ($unit in $units) {
    $text = [IO.File]::ReadAllText($unit.FullName)
    $text = $text -replace '(?m)^#include "../IntelPresentMon/CommonUtilities/(log/Log|Exception|PrecisionWaiter|SampleStatistics)\.h"', ''
    $text = $text -replace '(?ms)^\s*pmlog_(warn|error|info|dbg)\(.*?\);', ''
    $text = $text.Replace('using pmon::util::Except;', '').Replace('Except<TraceLoggingError>', 'std::runtime_error').Replace('PM_DEFINE_EX(TraceLoggingError);', '')
    switch ($unit.Name) {
        'Debug.hpp' {
            $text = $text -replace '(?m)^#define DebugAssert\(condition\) !!\(condition\) \|\| pmlog_warn.*', '#define DebugAssert(condition) ((void)0)'
        }
        'PresentMonTraceSession.hpp' {
            $text = $text -replace '(?s)// event pacing-specific members.*?LARGE_INTEGER mStartTimestamp', 'LARGE_INTEGER mStartTimestamp'
            $text = $text.Replace('bool mIsRealtimeSession = false;', "bool mIsRealtimeSession = false;`n    std::atomic<uint64_t> mWatermark{0}; // Redline: newest event time handed to the consumer").Replace('struct PMTraceSession {', "#include <atomic>`nstruct PMTraceSession {")
            if ($text -notmatch 'mWatermark') { throw 'PMTraceSession changed upstream; review the watermark patch.' }
            $text = $text -replace '(?m)^.*(mEtwEventLatencyStats|void (Process|Reset)EtwEventLatencyStats).*$', ''
        }
        'PresentMonTraceSession.cpp' {
            $text = $text -replace '(?s)if constexpr \(IS_REALTIME_SESSION\) \{\s*session->ProcessEtwEventLatencyStats.*?VerboseTraceEvent\(', 'VerboseTraceEvent('
            $text = $text -replace '(?s)void PMTraceSession::ProcessEtwEventLatencyStats.*?ULONG PMTraceSession::StartProviders', 'ULONG PMTraceSession::StartProviders'
            $text = $text.Replace('ResetEtwEventLatencyStats();', '')
            $callback = 'auto session = (PMTraceSession*) pEventRecord->UserContext;'
            $text = $text.Replace($callback, "$callback`n    session->mWatermark.store(uint64_t(pEventRecord->EventHeader.TimeStamp.QuadPart), std::memory_order_release);")
            if ($text -notmatch 'mWatermark') { throw 'EventRecordCallback changed upstream; review the watermark patch.' }
        }
    }
    [IO.File]::WriteAllText((Join-Path $stage $unit.Name), $text)
}

# Keep /MT for both builds. List libvcruntime immediately after redline_present
# in Blood's Link.libs to precede its explicit dynamic vcruntime import library.
$flags = @('/nologo','/std:c++20','/EHsc','/MT','/DNDEBUG','/DUNICODE','/D_UNICODE','/DWIN32_LEAN_AND_MEAN=','/DNOMINMAX=','/Gy','/MP','/c',"/I$stage")
if ($Config -eq 'Debug') { $flags += '/Od','/Z7' } else { $flags += '/O2' }
$sources = @($units | Where-Object Extension -eq '.cpp' | ForEach-Object { Join-Path $stage $_.Name }) +
    "$PSScriptRoot\present.cpp" + "$vendor\IntelPresentMon\CommonUtilities\Hash.cpp"
$objects = foreach ($source in $sources) { [IO.Path]::GetFileNameWithoutExtension($source) + '.obj' }
Push-Location $obj
try {
    & cl.exe @flags @sources
    if ($LASTEXITCODE) { throw "PresentData compilation failed ($LASTEXITCODE)" }
    & lib.exe /nologo /machine:x64 "/out:$lib\redline_present.lib" @objects
    if ($LASTEXITCODE) { throw "PresentData archive failed ($LASTEXITCODE)" }
} finally { Pop-Location }
