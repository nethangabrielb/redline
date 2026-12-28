[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Trace,
    [string]$PresentMon,
    [string]$Database,
    [long]$RunId
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (($Database -and $RunId -le 0) -or (!$Database -and $RunId)) { throw 'Specify both -Database and a positive -RunId.' }

function Read-Recording {
    if (!('ValidationSql' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ValidationSql {
    const string Lib = "winsqlite3.dll";
    [DllImport(Lib)] public static extern int sqlite3_open_v2(byte[] file, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(Lib, CharSet=CharSet.Unicode, ExactSpelling=true)] public static extern int sqlite3_prepare16_v2(IntPtr db, string sql, int bytes, out IntPtr stmt, IntPtr tail);
    [DllImport(Lib)] public static extern int sqlite3_step(IntPtr stmt);
    [DllImport(Lib)] public static extern long sqlite3_column_int64(IntPtr stmt, int col);
    [DllImport(Lib)] public static extern IntPtr sqlite3_column_blob(IntPtr stmt, int col);
    [DllImport(Lib)] public static extern int sqlite3_column_bytes(IntPtr stmt, int col);
    [DllImport(Lib)] public static extern int sqlite3_finalize(IntPtr stmt);
    [DllImport(Lib)] public static extern int sqlite3_close(IntPtr db);
    [DllImport(Lib)] static extern IntPtr sqlite3_errmsg16(IntPtr db);
    public static string Error(IntPtr db) { return Marshal.PtrToStringUni(sqlite3_errmsg16(db)); }
}
'@
    }
    $db = $stmt = [IntPtr]::Zero
    $file = [Text.Encoding]::UTF8.GetBytes((Resolve-Path -LiteralPath $Database).ProviderPath + [char]0)
    try {
        if ([ValidationSql]::sqlite3_open_v2($file,[ref]$db,1,[IntPtr]::Zero)) { throw 'Cannot open recording read-only.' }
        $sql = "SELECT r.origin_us,r.frames,r.finished,r.interrupted,c.first,c.data,(SELECT user_version FROM pragma_user_version) FROM runs r JOIN chunks c ON c.run=r.id WHERE r.id=$RunId ORDER BY c.first"
        if ([ValidationSql]::sqlite3_prepare16_v2($db,$sql,-1,[ref]$stmt,[IntPtr]::Zero)) { throw [ValidationSql]::Error($db) }
        $seen = 0
        $bytes = New-Object byte[] 4096
        while (($rc = [ValidationSql]::sqlite3_step($stmt)) -eq 100) {
            if (!$seen) {
                if ([ValidationSql]::sqlite3_column_int64($stmt,6) -ne 1) { throw 'Expected Redline schema 1.' }
                $origin = [ValidationSql]::sqlite3_column_int64($stmt,0)
                $expected = [ValidationSql]::sqlite3_column_int64($stmt,1)
                if ($origin -le 0) { throw 'No QPC origin.' }
                if (![ValidationSql]::sqlite3_column_int64($stmt,2) -or [ValidationSql]::sqlite3_column_int64($stmt,3)) { throw 'Choose a finished, uninterrupted run.' }
            }
            $n = [ValidationSql]::sqlite3_column_bytes($stmt,5)
            if ([ValidationSql]::sqlite3_column_int64($stmt,4) -ne $seen -or $n -lt 32 -or $n -gt 4096 -or $n % 32) { throw 'Invalid or missing frame chunk.' }
            [Runtime.InteropServices.Marshal]::Copy([ValidationSql]::sqlite3_column_blob($stmt,5),$bytes,0,$n)
            for ($p=0; $p -lt $n; $p+=32) {
                $seen++
                $at = $origin + [BitConverter]::ToInt64($bytes,$p)
                if ($at -lt $firstUs -or $at -gt $lastUs) { continue }
                $flags = [BitConverter]::ToUInt32($bytes,$p+24)
                if ([BitConverter]::ToUInt32($bytes,$p+28) -ne $targetPid -or [BitConverter]::ToUInt64($bytes,$p+16) -ne $chain) {
                    $reference.BreakNext = $true
                    $reference.Other++
                    continue
                }
                $reference.Time.Add($at)
                $reference.Delta.Add([BitConverter]::ToInt64($bytes,$p+8))
                $reference.Gap.Add($reference.BreakNext -or ($flags -band 9) -ne 0)
                $reference.BreakNext = $false
                if ($flags -band 8) { $reference.Lost++ }
            }
        }
        if ($rc -ne 101) { throw [ValidationSql]::Error($db) }
        if (!$seen -or $expected -ne $seen) { throw 'Missing run or inconsistent frame count.' }
    } finally {
        if ($stmt -ne [IntPtr]::Zero) { [void][ValidationSql]::sqlite3_finalize($stmt) }
        if ($db -ne [IntPtr]::Zero) { [void][ValidationSql]::sqlite3_close($db) }
    }
}

function New-Series($name) {
    @{
        Name=$name; Time=[Collections.Generic.List[long]]::new(); Delta=[Collections.Generic.List[long]]::new()
        Gap=[Collections.Generic.List[bool]]::new(); Other=0; Lost=0; BreakNext=$false
    }
}

function Measure-Series($series) {
    $times = $series.Time
    if (!$times.Count) { throw "No $($series.Name) events for this PID, chain and QPC window." }
    $dbSource = $series.Name -eq 'Redline'
    $scale = if ($dbSource) { 1.0 } else { 1000000.0 / $hz }
    $valid = [Collections.Generic.List[double]]::new($times.Count)
    $baseline = [double[]]::new(9)
    $window = [double[]]::new(9)
    $matched = $cursor = $gaps = $stutters = $streak = 0
    $lastSpike = [double]::NegativeInfinity
    $elapsed = 0.0
    $lo = if ($dbSource) { $entryUs } else { $calls.Time }
    $hi = if ($dbSource) { $exitUs } else { $exitTicks }
    for ($i=0; $i -lt $times.Count; $i++) {
        $at = $times[$i]
        while ($cursor -lt $lo.Count -and $hi[$cursor] -lt $at) { $cursor++ }
        if ($cursor -lt $lo.Count -and $lo[$cursor] -le $at) { $matched++; $cursor++ }
        $gap = $series.Gap[$i]
        if ($i -eq 0) { if ($gap) { $gaps++ }; continue }
        $dt = if ($dbSource) { $series.Delta[$i] } else { ($at - $times[$i-1]) * $scale }
        if ($gap -or $dt -le 0 -or $at -le $times[$i-1]) {
            $gaps++; $streak = 0; $lastSpike = [double]::NegativeInfinity
            continue
        }
        $valid.Add($dt)
        $elapsed += $dt
        if ($streak -ge 9 -and $dt -gt 8000) {
            $baseline.CopyTo($window,0)
            [Array]::Sort($window)
            if ($dt -ge 2*$window[4] -and $dt -ge $window[4]+8000) {
                if (($at-$lastSpike)*$scale -gt 250000) { $stutters++ }
                $lastSpike = $at
            }
        }
        $baseline[$streak % 9] = $dt
        $streak++
    }
    $n = $valid.Count
    $valid.Sort()
    $avg = $median = $p99 = $perMin = $low1 = $low01 = $null
    if ($n) {
        $avg = 1e6*$n/$elapsed
        $median = ($valid[($n-1) -shr 1]+$valid[$n -shr 1])/2000.0
        $p99 = $valid[$n-1-[math]::Floor($n/100.0)]/1000.0
        $perMin = 6e7*$stutters/$elapsed
        $sum = 0.0
        for ($k=1; $k -le [math]::Ceiling($n/100.0); $k++) {
            $sum += $valid[$n-$k]
            if ($n -ge 1000 -and $k -eq [math]::Ceiling($n/1000.0)) { $low01 = 1e6*$k/$sum }
        }
        if ($n -ge 100) { $low1 = 1e6*($k-1)/$sum }
    }
    [pscustomobject]@{
        Source=$series.Name; Mode=$meta.mode; ProcessId=$targetPid; Chain=$meta.chain; Incomplete=[bool][int]$meta.incomplete
        Calls=$times.Count; CountDelta=$times.Count-$calls.Time.Count; Missing=$calls.Time.Count-$matched; Extra=$times.Count-$matched
        OtherIdentity=$series.Other; Intervals=$n; Gaps=$gaps; LostMarkers=$series.Lost; ValidSeconds=$elapsed/1e6
        AverageFPS=$avg; MedianMs=$median; P99Ms=$p99; Low1FPS=$low1; Low01FPS=$low01; Stutters=$stutters; StuttersPerMinute=$perMin
    }
}

$calls = New-Series 'Workload'
$exitTicks = [Collections.Generic.List[long]]::new()
$entryUs = [Collections.Generic.List[long]]::new()
$exitUs = [Collections.Generic.List[long]]::new()
$previousBad = $false
Import-Csv -LiteralPath $Trace | ForEach-Object {
    if (!$calls.Time.Count) {
        $meta = $_
        $hz = [long]$meta.hz
        $targetPid = [int]$meta.pid
        $chain = [uint64]$meta.chain
        if ($hz -le 0 -or !$targetPid -or !$chain) { throw 'Invalid workload metadata.' }
    }
    $a = [long]$_.enter_qpc
    $b = [long]$_.leave_qpc
    if ([long]$_.index -ne $calls.Time.Count -or $_.pid -ne $meta.pid -or $_.chain -ne $meta.chain -or $_.hz -ne $meta.hz -or
        $a -lt [long]$meta.begin_qpc -or $a -ge [long]$meta.end_qpc -or $b -lt $a -or ($exitTicks.Count -and $a -lt $exitTicks[-1])) { throw 'Inconsistent workload trace.' }
    $bad = $_.hresult -ne '0x00000000'
    $calls.Gap.Add($bad -or $previousBad -or [int]$_.gap_before)
    $previousBad = $bad
    $calls.Time.Add($a)
    $exitTicks.Add($b)
    if ($Database) {
        $entryUs.Add([decimal]::Floor([decimal]$a*1000000/$hz))
        $exitUs.Add([decimal]::Floor([decimal]$b*1000000/$hz))
    }
}
Measure-Series $calls
if ($PresentMon) {
    $reference = New-Series 'PresentMon'
    Import-Csv -LiteralPath $PresentMon | ForEach-Object {
        if ($_.PSObject.Properties['TimeInQPC']) { $at = [long]$_.TimeInQPC }
        elseif ($_.PSObject.Properties['QPCTime'] -and $_.QPCTime -match '^\d+$') { $at = [long]$_.QPCTime }
        else { throw 'Expected PresentMon --v1_metrics --qpc_time CSV.' }
        if ($at -ge $calls.Time[0] -and $at -le $exitTicks[-1]) {
            if ([int]$_.ProcessID -eq $targetPid -and [uint64]$_.SwapChainAddress -eq $chain) {
                $reference.Time.Add($at)
                $reference.Gap.Add($false)
            } else { $reference.Other++ }
        }
    }
    Measure-Series $reference
}
if ($Database) {
    $firstUs = $entryUs[0]; $lastUs = $exitUs[-1]
    $reference = New-Series 'Redline'
    Read-Recording
    Measure-Series $reference
}
