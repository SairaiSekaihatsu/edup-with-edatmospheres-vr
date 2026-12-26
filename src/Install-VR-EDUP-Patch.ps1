[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$GamePath = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common-VrEdupHelper.ps1')

$PackageRoot = Split-Path -Parent $PSScriptRoot

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  ED Atmospheres VR + ED-UP Compatibility Patch ($script:PatchVersion)" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

try {

Assert-EliteNotRunning

$EliteRoot = Resolve-EliteInstallRoot -InputPath $GamePath -PackageRootDir $PackageRoot
$OdysseyDir = Join-Path $EliteRoot $script:OdysseyRel

Write-Host "[1/5] Checking target installation and mod state..." -ForegroundColor Yellow
Write-Host "      Game path: $EliteRoot"

$RequiredExisting = @(
    "$script:OdysseyRel\d3d11.dll",
    "$script:OdysseyRel\d3dx.ini",
    "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.hlsl",
    "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\particles.hlsl",
    "$script:OdysseyRel\CanopyRainV1\beads.hlsl",
    "$script:OdysseyRel\CanopyRainV1\glass.hlsl"
)
foreach ($Hz in $script:HazeShaderNames) {
    $RequiredExisting += "$script:OdysseyRel\VerticalCloudV1\$Hz.hlsl"
}
foreach ($Req in $RequiredExisting) {
    $FullReq = Join-Path $EliteRoot $Req
    if (-not [EdAtmoVrEdupNativeHelper]::FileExists($FullReq)) {
        throw "Required ED Atmospheres file is missing: $FullReq`nPlease install ED Atmospheres (2026.12.23.1) first!"
    }
}

$D3d11Path   = Join-Path $OdysseyDir 'd3d11.dll'
$EdhmDllPath = Join-Path $OdysseyDir 'd3d11_edhm.dll'

$InstallMode = ''
$TargetMigotoPath = ''
$TargetMigotoBytes = $null
$TargetMigotoInfo = $null

if ([EdAtmoVrEdupNativeHelper]::FileExists($EdhmDllPath)) {
    $TargetMigotoBytes = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($EdhmDllPath)
    $TargetMigotoInfo  = Test-KillerTofuDllState -DllBytes $TargetMigotoBytes

    if ($TargetMigotoInfo.State -eq 'Edhm2dMigoto') {
        throw ("In your installation, 'd3d11_edhm.dll' was replaced by ED-UP's experimental 'EDHM_2DMigoto' DLL " +
               "(which lacks KillerTofu's EDTerrainPublisher required by ED Atmospheres!).`n" +
               "Please open 'ed-up-launcher.exe' -> Settings -> EDHM compatibility, DISABLE " +
               "'(Experimental) Use tailored 2DMigoto d3d11_edhm.dll', and run this script again.")
    }
    if ($TargetMigotoInfo.State -notin @('OriginalKillerTofu', 'PatchedKillerTofu')) {
        throw ("Unknown 'd3d11_edhm.dll' found (SHA-256: $($TargetMigotoInfo.Sha256)).`n" +
               "Expected the 3DMigoto DLL from ED Atmospheres 2026.12.23.1 ($script:EdAtmoOrigDllSha256).")
    }

    $InstallMode = 'ChainedWithEdup'
    $TargetMigotoPath = $EdhmDllPath
    Write-Host "      Detected mode: ED Atmospheres + ED-UP active (chaining via d3d11_edhm.dll)." -ForegroundColor Green
} else {
    $TargetMigotoBytes = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($D3d11Path)
    $TargetMigotoInfo  = Test-KillerTofuDllState -DllBytes $TargetMigotoBytes

    if ($TargetMigotoInfo.State -notin @('OriginalKillerTofu', 'PatchedKillerTofu')) {
        throw ("'d3d11_edhm.dll' does not exist and 'd3d11.dll' does not belong to ED Atmospheres 2026.12.23.1 " +
               "(SHA-256: $($TargetMigotoInfo.Sha256)).`n" +
               "If ED-UP was installed before ED Atmospheres, briefly uninstall ED-UP in its launcher, " +
               "install ED Atmospheres 2026.12.23.1, install ED-UP on top, and run this script again.")
    }

    $InstallMode = 'StandaloneEdAtmospheres'
    $TargetMigotoPath = $D3d11Path
    Write-Host "      Detected mode: ED Atmospheres standalone (prepared for subsequent ED-UP installation)." -ForegroundColor Green
}

$BackupDir     = Join-Path $EliteRoot $script:BackupFolderName
$ManagedFiles  = Get-ManagedAtmosphereShaderFiles
$DeltaMappings = Get-ManagedDeltaMappings
$DeltaSpecsByRel = @{}
foreach ($Dm in $DeltaMappings) {
    $DeltaPath = Join-Path $PackageRoot "patches\$($Dm.DeltaRel)"
    $DeltaSpecsByRel[$Dm.RelPath] = Read-DeltaPatchSpec -DeltaFilePath $DeltaPath
}

Write-Host "[2/5] Verifying / creating original backup in '$script:BackupFolderName'..." -ForegroundColor Yellow

$NewBackups = 0
$ExistingBackups = 0

# Back up original KillerTofu 3DMigoto DLL (EFF3132E...)
$BackupDllPath = Join-Path $BackupDir "$script:OdysseyRel\d3d11.dll"
if (-not [EdAtmoVrEdupNativeHelper]::FileExists($BackupDllPath)) {
    if ($TargetMigotoInfo.State -eq 'OriginalKillerTofu') {
        [EdAtmoVrEdupNativeHelper]::CopyFileOverwrite($TargetMigotoPath, $BackupDllPath)
    } else {
        # Reconstruct exact original bytes from verified patched DLL
        $RestoredOrig = [byte[]]$TargetMigotoBytes.Clone()
        [Array]::Copy($script:PeOrigBranchBytes, 0, $RestoredOrig, $script:PePatchOffset, $script:PeOrigBranchBytes.Length)
        [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($BackupDllPath, $RestoredOrig)
    }
    $BakDllHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($BackupDllPath)
    if ($BakDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "SHA-256 verification of original d3d11.dll backup failed ($BakDllHash != $script:EdAtmoOrigDllSha256)."
    }
    $NewBackups++
} else {
    $ExistingDllHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($BackupDllPath)
    if ($ExistingDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "Existing d3d11.dll backup does not match ED Atmospheres 2026.12.23.1 ($ExistingDllHash != $script:EdAtmoOrigDllSha256)."
    }
    $ExistingBackups++
}

# Back up and SHA-256 verify all 27 original d3dx.ini, HLSL, and .8000.bin files
foreach ($Rel in $ManagedFiles) {
    $LiveFile = Join-Path $EliteRoot $Rel
    $BakFile  = Join-Path $BackupDir $Rel
    $ExpectedOrigSha = if ($DeltaSpecsByRel.ContainsKey($Rel)) { $DeltaSpecsByRel[$Rel].OriginalSha256 } else { $null }
    $ExpectedPatchedSha = if ($DeltaSpecsByRel.ContainsKey($Rel)) { $DeltaSpecsByRel[$Rel].PatchedSha256 } else { $null }

    if (-not [EdAtmoVrEdupNativeHelper]::FileExists($BakFile)) {
        if (-not [EdAtmoVrEdupNativeHelper]::FileExists($LiveFile)) {
            throw "Original file to back up was not found: $LiveFile"
        }
        $LiveHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($LiveFile)
        if ($ExpectedOrigSha -and $LiveHash -ne $ExpectedOrigSha) {
            if ($LiveHash -eq $ExpectedPatchedSha) {
                throw "File '$Rel' is already patched to $script:PatchVersion, but no original backup exists under '$BackupDir'. Please reinstall ED Atmospheres 2026.12.23.1 cleanly first."
            }
            throw ("Existing file '$Rel' does not match unmodified ED Atmospheres 2026.12.23.1`n" +
                   "  Found   : $LiveHash`n" +
                   "  Expected: $ExpectedOrigSha`n" +
                   "Please restore unmodified ED Atmospheres 2026.12.23.1 files first.")
        }
        [EdAtmoVrEdupNativeHelper]::CopyFileOverwrite($LiveFile, $BakFile)
        $BakHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($BakFile)
        if ($LiveHash -ne $BakHash) {
            throw "SHA-256 verification of backup failed for: $BakFile"
        }
        $NewBackups++
    } else {
        if ($ExpectedOrigSha) {
            $BakHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($BakFile)
            if ($BakHash -ne $ExpectedOrigSha) {
                throw ("Original backup '$BakFile' does not match ED Atmospheres 2026.12.23.1`n" +
                       "  Found   : $BakHash`n" +
                       "  Expected: $ExpectedOrigSha")
            }
        }
        $ExistingBackups++
    }
}
Write-Host "      Original backup verified ($NewBackups newly backed up, $ExistingBackups already protected)." -ForegroundColor Green

Write-Host "[3/5] Switching ED Atmospheres 3DMigoto DLL to true chained-proxy mode..." -ForegroundColor Yellow
$DllLeafName = Split-Path $TargetMigotoPath -Leaf
if ($TargetMigotoInfo.State -eq 'OriginalKillerTofu') {
    $PatchedBytes = ConvertTo-PatchedKillerTofuDllBytes -OrigBytes $TargetMigotoBytes
    [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($TargetMigotoPath, $PatchedBytes)
    $VerifyDiskInfo = Test-KillerTofuDllState -DllBytes ([EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($TargetMigotoPath))
    if ($VerifyDiskInfo.State -ne 'PatchedKillerTofu') {
        throw "Post-write verification of patched '$DllLeafName' on disk failed."
    }
    Write-Host "      [OK] Patched $DllLeafName (6-byte proxy mode @ 0x06FCFA, EDTerrainPublisher preserved, SHA256: $($VerifyDiskInfo.Sha256.Substring(0, 12))...)." -ForegroundColor Green
} else {
    Write-Host "      [OK] $DllLeafName is already in chained-proxy mode (SHA256: $($TargetMigotoInfo.Sha256.Substring(0, 12))...)." -ForegroundColor Green
}

Write-Host "[4/5] Applying clean-room delta patches to d3dx.ini & HLSL shaders and compiling .8000.bin..." -ForegroundColor Yellow

foreach ($Dm in $DeltaMappings) {
    $OrigBakPath = Join-Path $BackupDir $Dm.RelPath
    $DstLivePath = Join-Path $EliteRoot $Dm.RelPath
    $Spec        = $DeltaSpecsByRel[$Dm.RelPath]
    $OrigBytes   = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($OrigBakPath)
    $PatchedData = Invoke-LineDeltaPatch -OrigBytes $OrigBytes -DeltaSpec $Spec -Label $Dm.Label
    [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($DstLivePath, $PatchedData)
    Write-Host "      [OK] Delta patch applied & SHA-256 verified: $($Dm.Label)" -ForegroundColor Green
}

$ShadersToCompile = @(
    @{
        Hlsl   = Join-Path $EliteRoot "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.hlsl"
        Bin    = Join-Path $EliteRoot "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.ps_5_0.8000.bin"
        Target = 'ps_5_0'
        Name   = 'camera-motion-ps.ps_5_0.8000.bin'
    },
    @{
        Hlsl   = Join-Path $EliteRoot "$script:OdysseyRel\CanopyRainV1\beads.hlsl"
        Bin    = Join-Path $EliteRoot "$script:OdysseyRel\CanopyRainV1\beads.cs_5_0.8000.bin"
        Target = 'cs_5_0'
        Name   = 'beads.cs_5_0.8000.bin'
    },
    @{
        Hlsl   = Join-Path $EliteRoot "$script:OdysseyRel\CanopyRainV1\glass.hlsl"
        Bin    = Join-Path $EliteRoot "$script:OdysseyRel\CanopyRainV1\glass.ps_5_0.8000.bin"
        Target = 'ps_5_0'
        Name   = 'glass.ps_5_0.8000.bin'
    }
)
foreach ($Hz in $script:HazeShaderNames) {
    $ShadersToCompile += @{
        Hlsl   = Join-Path $EliteRoot "$script:OdysseyRel\VerticalCloudV1\$Hz.hlsl"
        Bin    = Join-Path $EliteRoot "$script:OdysseyRel\VerticalCloudV1\$Hz.ps_5_0.8000.bin"
        Target = 'ps_5_0'
        Name   = "VerticalCloudV1\$Hz.ps_5_0.8000.bin"
    }
}

$HlslArr   = [string[]]($ShadersToCompile | ForEach-Object { $_.Hlsl })
$EntryArr  = [string[]]($ShadersToCompile | ForEach-Object { 'main' })
$TargetArr = [string[]]($ShadersToCompile | ForEach-Object { $_.Target })
$CompiledBins = [EdAtmoVrEdupNativeHelper]::CompileBatchParallel($HlslArr, $EntryArr, $TargetArr, [uint32]0x8000)

for ($idx = 0; $idx -lt $ShadersToCompile.Count; $idx++) {
    $S = $ShadersToCompile[$idx]
    $DxbcBytes = $CompiledBins[$idx]
    [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($S.Bin, $DxbcBytes)
    $Hash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($S.Bin).Substring(0, 12)
    Write-Host "      [OK] Compiled: $($S.Name) ($($DxbcBytes.Length) bytes, DXBC, SHA256: $Hash...)" -ForegroundColor Green
}

Write-Host "[5/5] Configuring ED-UP (edup.ini: chaining & 16:9 desktop window for F2 menu)..." -ForegroundColor Yellow

$MirrorDir = Resolve-EdupMirrorDirectory -OdysseyDir $OdysseyDir
$EdupIniCandidates = New-Object System.Collections.Generic.List[string]
if ($MirrorDir) {
    $MirrorIni = Join-Path $MirrorDir 'edup.ini'
    if ([EdAtmoVrEdupNativeHelper]::FileExists($MirrorIni)) {
        $EdupIniCandidates.Add($MirrorIni)
    }
    $MirrorState = Join-Path $MirrorDir 'state.ini'
    if ([EdAtmoVrEdupNativeHelper]::FileExists($MirrorState)) {
        $StateText = [System.IO.File]::ReadAllText($MirrorState, [System.Text.Encoding]::UTF8)
        if ($StateText -match '\[file\.edhm_2dmigoto\]') {
            Write-Host "      [WARNING] '$MirrorState' contains [file.edhm_2dmigoto]. Please keep 'Use tailored 2DMigoto' disabled in the ED-UP launcher!" -ForegroundColor Yellow
        }
    }
}
$LocalGameIni = Join-Path $OdysseyDir 'edup.ini'
if ([EdAtmoVrEdupNativeHelper]::FileExists($LocalGameIni) -and -not ($EdupIniCandidates -contains $LocalGameIni)) {
    $EdupIniCandidates.Add($LocalGameIni)
}

if ($EdupIniCandidates.Count -gt 0) {
    $MetaPath = Join-Path $BackupDir $script:MetaFileName
    $PrimaryIni = $EdupIniCandidates[0]
    $PrimaryBytes = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($PrimaryIni)
    $HasUtf8Bom = ($PrimaryBytes.Length -ge 3 -and $PrimaryBytes[0] -eq 0xEF -and $PrimaryBytes[1] -eq 0xBB -and $PrimaryBytes[2] -eq 0xBF)
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $Utf8WithBom = New-Object System.Text.UTF8Encoding($true)
    $PrimaryText = if ($HasUtf8Bom) { $Utf8WithBom.GetString($PrimaryBytes, 3, $PrimaryBytes.Length - 3) } else { $Utf8NoBom.GetString($PrimaryBytes) }

    if (-not [EdAtmoVrEdupNativeHelper]::FileExists($MetaPath)) {
        $PrevDesktopWin = Get-IniKeyValue -IniText $PrimaryText -Section 'visual' -Key 'desktop_window'
        $PrevRealDll    = Get-IniKeyValue -IniText $PrimaryText -Section 'advanced' -Key 'real_dll'
        $MetaObj = [ordered]@{
            PatchVersion          = $script:PatchVersion
            EdupIniPath           = $PrimaryIni
            PreviousDesktopWindow = if ($null -ne $PrevDesktopWin) { $PrevDesktopWin } else { '' }
            PreviousRealDll       = if ($null -ne $PrevRealDll) { $PrevRealDll } else { '' }
        }
        $MetaJson = ($MetaObj | ConvertTo-Json -Depth 3)
        [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($MetaPath, $Utf8NoBom.GetBytes($MetaJson))
    }

    foreach ($IniFile in $EdupIniCandidates) {
        $RawBytes = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($IniFile)
        $Bom = ($RawBytes.Length -ge 3 -and $RawBytes[0] -eq 0xEF -and $RawBytes[1] -eq 0xBB -and $RawBytes[2] -eq 0xBF)
        $Enc = if ($Bom) { $Utf8WithBom } else { $Utf8NoBom }
        $IniText = if ($Bom) { $Utf8WithBom.GetString($RawBytes, 3, $RawBytes.Length - 3) } else { $Utf8NoBom.GetString($RawBytes) }

        $UpdatedText = Set-EdupIniKeySurgical -IniText $IniText -Section 'visual' -Key 'desktop_window' -Value 'game'
        if ($InstallMode -eq 'ChainedWithEdup') {
            $UpdatedText = Set-EdupIniKeySurgical -IniText $UpdatedText -Section 'advanced' -Key 'real_dll' -Value 'd3d11_edhm.dll'
        }

        if ($UpdatedText -cne $IniText) {
            [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($IniFile, $Enc.GetBytes($UpdatedText))
            Write-Host "      [OK] Updated: $IniFile (desktop_window = game$(if ($InstallMode -eq 'ChainedWithEdup') { ', real_dll = d3d11_edhm.dll' }))" -ForegroundColor Green
        } else {
            Write-Host "      [OK] Already configured: $IniFile" -ForegroundColor Green
        }
    }
} else {
    Write-Host "      [NOTE] No edup.ini found yet. If you install ED-UP after this step, simply run 'Apply-VR-EDUP-Patch.bat' once more so 'desktop_window = game' is configured automatically." -ForegroundColor Yellow
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  Compatibility Patch ($script:PatchVersion) applied successfully!" -ForegroundColor Green
Write-Host "  - VR Headset: Stereoscopic atmospheres (v3) + ED-UP DLAA/DLSS & On-Foot VR" -ForegroundColor Green
Write-Host "  - Monitor:    16:9 game view + ED Atmospheres F2 menu with mouse cursor" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

} catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
