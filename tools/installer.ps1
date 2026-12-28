#requires -Version 5.1
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,4})$')]
    [string] $Version
)
$ErrorActionPreference = 'Stop'
$v = [version] $Version
if ($v.Major -gt 255 -or $v.Minor -gt 255 -or $v.Build -gt 65535) {
    throw 'MSI version exceeds 255.255.65535.'
}
$root = Split-Path $PSScriptRoot
$dist = Join-Path $root 'dist'
$icon = Get-Item -LiteralPath (Join-Path $root 'assets/redline.ico')
$exe = Get-Item -LiteralPath (Join-Path $dist 'Redline.exe')
$notices = @(Get-ChildItem -LiteralPath (Join-Path $dist 'LICENSES') -File | Sort-Object Name)
if (!$notices.Count -or !$exe.Length) { throw 'Build Redline and stage its notices first.' }
$output = Join-Path $dist "Redline-$Version-x64.msi"
$work = [IO.Directory]::CreateDirectory((Join-Path $root "build/msi-$([guid]::NewGuid())")).FullName
$msi = Join-Path $work 'Redline.msi'

function Get-Code([string] $Name) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $hash.ComputeHash([Text.Encoding]::UTF8.GetBytes("Redline/x64/$Name"))
        $bytes[7] = ($bytes[7] -band 15) -bor 128
        $bytes[8] = ($bytes[8] -band 63) -bor 128
        return [guid]::new([byte[]] $bytes[0..15]).ToString('B').ToUpperInvariant()
    } finally { $hash.Dispose() }
}

# IDT column names, types, primary keys and rows, with semicolons standing in
# for tabs. All authored strings are ASCII, independent of the build locale.
function Add-Table($Name, $Columns, $Types, $Keys, [string[]] $Rows) {
    $lines = @($Columns, $Types, "$Name;$Keys") + $Rows
    $file = "$Name.idt"
    [IO.File]::WriteAllLines((Join-Path $work $file), ($lines -replace ';', [char]9 -replace '~', ';'), [Text.Encoding]::ASCII)
    $db.Import($work, $file)
}

function Add-Stream($Table, $Name, $Path) {
    $record = $engine.CreateRecord(2)
    $record.StringData(1) = $Name
    $record.SetStream(2, $Path)
    $view = $db.OpenView("INSERT INTO $Table (Name, Data) VALUES (?, ?)")
    try { $view.Execute($record) } finally {
        $view.Close()
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($view)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($record)
    }
}

function New-Database {
    $engine = New-Object -ComObject WindowsInstaller.Installer
    $db = $engine.OpenDatabase($msi, 3)
    try {
        $upgrade = Get-Code 'upgrade'
        $product = Get-Code "product/$Version"
        $components = @()
        $features = @()
        $files = @()
        $directive = @(
            '.OPTION EXPLICIT', '.Set Cabinet=on', '.Set Compress=on', '.Set CompressionType=MSZIP',
            '.Set CabinetNameTemplate=payload.cab', '.Set DiskDirectoryTemplate=.',
            '.Set MaxDiskSize=0', '.Set MaxCabinetSize=0', '.Set FolderSizeThreshold=0')
        $n = 0
        foreach ($item in @($exe) + $notices) {
            $n++
            $name = $item.Name
            if ($name -notmatch '^[A-Za-z0-9_.-]+$') { throw "Unsupported payload name: $name" }
            $file = "F$n"
            $component = "C$n"
            $directory = 'Notices'
            $target = "NOTE$n.TXT|$name"
            $fileVersion = $language = ''
            if ($n -eq 1) {
                $directory = 'App'
                $target = $name
                $fileVersion = $engine.FileVersion($item.FullName, $false)
                if ($fileVersion) { $language = $engine.FileVersion($item.FullName, $true) }
            }
            $id = Get-Code "component/$directory/$name"
            $components += "$component;$id;$directory;256;;$file"
            $features += "Redline;$component"
            $files += "$file;$component;$target;$($item.Length);$fileVersion;$language;512;$n"
            # Keep DDF paths ASCII and normalize the DOS timestamps in the CAB.
            $staged = $item.CopyTo((Join-Path $work $file))
            $staged.Attributes = 'Archive'
            $staged.LastWriteTime = [datetime]::new(2020, 1, 1)
            $directive += $file
        }
        $directive | Set-Content -LiteralPath (Join-Path $work 'payload.ddf') -Encoding Ascii
        Push-Location -LiteralPath $work
        try {
            $log = & makecab.exe /F payload.ddf
            if ($LASTEXITCODE -ne 0) { throw ($log -join [Environment]::NewLine) }
        } finally { Pop-Location }
        $cab = Join-Path $work 'payload.cab'
        $hashes = (Get-FileHash -LiteralPath $cab, $icon.FullName, $PSCommandPath).Hash -join '/'
        $package = Get-Code "package/$Version/$hashes/$($files -join '/')"
        $summary = $db.SummaryInformation(10)
        try {
            $summary.Property(2) = 'Installation Database'
            $summary.Property(3) = 'Redline Gaming Performance Monitor'
            $summary.Property(4) = 'Redline'
            $summary.Property(7) = 'x64;1033'
            $summary.Property(9) = $package
            $summary.Property(14) = 500
            # Compressed, long filenames, no elevated privileges required.
            $summary.Property(15) = 10
            $summary.Property(18) = 'Redline'
            $summary.Property(19) = 2
            $summary.Persist()
        } finally { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($summary) }

        # ALLUSERS absent: strictly per-user. Keep binaries separate from history.
        Add-Table Property 'Property;Value' 's72;l0' Property @(
            'ProductName;Redline', 'Manufacturer;Redline', 'ProductLanguage;1033',
            "ProductVersion;$Version", "ProductCode;$product", "UpgradeCode;$upgrade",
            'ARPPRODUCTICON;Redline.ico', 'ARPNOMODIFY;1', 'INSTALLLEVEL;1',
            'SecureCustomProperties;OLDERPRODUCTS~NEWERPRODUCTS')
        Add-Table Directory 'Directory;Directory_Parent;DefaultDir' 's72;S72;l255' Directory @(
            'TARGETDIR;;SourceDir', 'LocalAppDataFolder;TARGETDIR;.', 'Programs;LocalAppDataFolder;Programs',
            'App;Programs;Redline', 'Notices;App;LICENSES', 'ProgramMenuFolder;TARGETDIR;.', 'DesktopFolder;TARGETDIR;.')
        Add-Table Feature 'Feature;Feature_Parent;Title;Description;Display;Level;Directory_;Attributes' 's38;S38;L64;L255;I2;i2;S72;i2' Feature @(
            'Redline;;Redline;Gaming Performance Monitor;1;1;App;8')
        Add-Table Component 'Component;ComponentId;Directory_;Attributes;Condition;KeyPath' 's72;S38;s72;i2;S255;S72' Component $components
        Add-Table FeatureComponents 'Feature_;Component_' 's38;s72' 'Feature_;Component_' $features
        Add-Table File 'File;Component_;FileName;FileSize;Version;Language;Attributes;Sequence' 's72;s72;l255;i4;S72;S20;I2;i2' File $files
        Add-Table Media 'DiskId;LastSequence;DiskPrompt;Cabinet;VolumeLabel;Source' 'i2;i4;L64;S255;S32;S72' DiskId @("1;$n;;#payload.cab;;")
        Add-Table Shortcut 'Shortcut;Directory_;Name;Component_;Target;Arguments;Description;Hotkey;Icon_;IconIndex;ShowCmd;WkDir' 's72;s72;l128;s72;s72;S255;L255;I2;S72;I2;I2;S72' Shortcut @(
            'Start;ProgramMenuFolder;Redline;C1;[#F1];;Redline Gaming Performance Monitor;;Redline.ico;0;1;App',
            'Desktop;DesktopFolder;Redline;C1;[#F1];;Redline Gaming Performance Monitor;;Redline.ico;0;1;App')
        Add-Table Icon 'Name;Data' 's72;v0' Name @()
        Add-Stream Icon 'Redline.ico' $icon.FullName
        Add-Stream _Streams 'payload.cab' $cab

        # Removal only: intentionally never sequence WriteRegistryValues. The app
        # owns opt-in startup; the MSI neither creates nor overwrites that value.
        Add-Table Registry 'Registry;Root;Key;Name;Value;Component_' 's72;i2;l255;L255;L0;s72' Registry @(
            'Startup;1;Software\Microsoft\Windows\CurrentVersion\Run;Redline;;C1')
        Add-Table Upgrade 'UpgradeCode;VersionMin;VersionMax;Language;Attributes;Remove;ActionProperty' 's38;S20;S20;S255;i4;S255;s72' 'UpgradeCode;VersionMin;VersionMax;Language;Attributes' @(
            "$upgrade;;$Version;;1;;OLDERPRODUCTS", "$upgrade;$Version;;;2;;NEWERPRODUCTS")
        Add-Table Signature 'Signature;FileName;MinVersion;MaxVersion;MinSize;MaxSize;MinDate;MaxDate;Languages' 's72;s255;S20;S20;I4;I4;I4;I4;S255' Signature @()
        Add-Table RegLocator 'Signature_;Root;Key;Name;Type' 's72;i2;s255;S255;I2' Signature_ @(
            'BuildNumber;2;SOFTWARE\Microsoft\Windows NT\CurrentVersion;CurrentBuildNumber;18')
        Add-Table AppSearch 'Property;Signature_' 's72;s72' 'Property;Signature_' @('WINDOWSBUILD;BuildNumber')
        Add-Table LaunchCondition 'Condition;Description' 's255;l255' Condition @(
            'Installed OR (Msix64 AND (MsiNTProductType = 1) AND (22000 <= WINDOWSBUILD));Redline requires Windows 11 x64.',
            'Installed OR NOT NEWERPRODUCTS;A newer version of Redline is already installed.')
        $initial = @('FindRelatedProducts;;25', 'AppSearch;;50', 'LaunchConditions;;100',
            'CostInitialize;;800', 'FileCost;;900', 'CostFinalize;;1000', 'MigrateFeatureStates;;1200')
        Add-Table InstallUISequence 'Action;Condition;Sequence' 's72;S255;I2' Action ($initial + 'ExecuteAction;;1300')
        Add-Table InstallExecuteSequence 'Action;Condition;Sequence' 's72;S255;I2' Action ($initial + @(
            'InstallValidate;;1400', 'InstallInitialize;;1500', 'RemoveExistingProducts;OLDERPRODUCTS;1501',
            'ProcessComponents;;1600', 'UnpublishFeatures;;1800', 'RemoveRegistryValues;NOT UPGRADINGPRODUCTCODE;2600',
            'RemoveShortcuts;;3200', 'RemoveFiles;;3500', 'InstallFiles;;4000', 'CreateShortcuts;;4500',
            'RegisterUser;;6000', 'RegisterProduct;;6100', 'PublishFeatures;;6300',
            'PublishProduct;;6400', 'InstallFinalize;;6600'))
        $db.Commit()
    } finally {
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($db)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($engine)
    }
}

try {
    New-Database
    # Windows Installer stamps the CFB root directory entry at Commit. Derive
    # its offset from the file header and clear only its modification FILETIME.
    $stream = [IO.File]::Open($msi, 'Open', 'ReadWrite', 'None')
    try {
        $reader = [IO.BinaryReader]::new($stream)
        $stream.Position = 30
        $sectorSize = 1L -shl $reader.ReadUInt16()
        $stream.Position = 48
        $entry = (1L + $reader.ReadUInt32()) * $sectorSize
        $stream.Position = $entry + 66
        if ($reader.ReadByte() -ne 5) { throw 'Invalid MSI root storage entry.' }
        $stream.Position = $entry + 108
        $stream.Write([byte[]]::new(8), 0, 8)
    } finally { $stream.Dispose() }
    [IO.File]::Copy($msi, $output, $true)
    Write-Output $output
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
