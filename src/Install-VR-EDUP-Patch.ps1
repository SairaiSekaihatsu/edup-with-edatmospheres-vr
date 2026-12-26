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
Write-Host "  ED Atmospheres + EDHM + ED-UP VR & Flat Compatibility ($script:PatchVersion)" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

try {

Assert-EliteNotRunning

$EliteRoot   = Resolve-EliteInstallRoot -InputPath $GamePath -PackageRootDir $PackageRoot
$OdysseyDir  = Join-Path $EliteRoot $script:OdysseyRel
$FlavorState = Get-EliteModFlavorState -EliteRoot $EliteRoot

if ($FlavorState.Flavor -eq 'MissingMods') {
    throw ("Elite Dangerous was found at '$EliteRoot', but no supported mod installation was detected.`n" +
           "Supported workflows:`n" +
           "  A) EDHM + ED Atmospheres EDHM Experimental (2026.12.23.2) + ED-UP:`n" +
           "     1. Install EDHM Odyssey 23.00 (via EDHM_UI or GitHub) and apply your HUD theme.`n" +
           "     2. Run 'Apply-VR-EDUP-Patch.bat' (Stage 1 prepares EDHM_UI junctions for Setup.exe).`n" +
           "     3. Install 'ED Atmospheres EDHM Setup.exe' (2026.12.23.2), then install ED-UP.`n" +
           "     4. Run 'Apply-VR-EDUP-Patch.bat' again (Stage 2 applies VR/ED-UP fixes & restores EDHM_UI junctions).`n" +
           "  B) Standalone ED Atmospheres (2026.12.23.1) + ED-UP:`n" +
           "     1. Install 'ED Atmospheres Setup.exe' (2026.12.23.1), then install ED-UP.`n" +
           "     2. Run 'Apply-VR-EDUP-Patch.bat'.")
}

# =============================================================================
# STAGE 1 (EDHM Pre-Setup): Materialize EDHM_UI NTFS Junctions for Setup.exe
# =============================================================================
if ($FlavorState.Flavor -eq 'EdhmStage1') {
    $EdhmBackupDir = Join-Path $EliteRoot $script:BackupFolderEdhm

    Write-Host "[Stage 1/2] Detected EDHM Odyssey 23.00 installation (before ED Atmospheres EDHM 2026.12.23.2)." -ForegroundColor Yellow
    Write-Host "            Game path: $EliteRoot"

    $D3d11Path   = Join-Path $OdysseyDir 'd3d11.dll'
    $EdhmDllPath = Join-Path $OdysseyDir 'd3d11_edhm.dll'
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($EdhmDllPath)) {
        Write-Host ""
        Write-Host "      [WARNING] 'd3d11_edhm.dll' is already present (ED-UP appears to be installed ahead of ED Atmospheres!)." -ForegroundColor Yellow
        Write-Host "                'ED Atmospheres EDHM Setup.exe' requires the unmodified EDHM 23.00 'd3d11.dll'." -ForegroundColor Yellow
        Write-Host "                Please open 'ed-up-launcher.exe' and click 'Uninstall' BEFORE running 'ED Atmospheres EDHM Setup.exe'." -ForegroundColor Yellow
        Write-Host ""
    } elseif ([EdAtmoVrEdupNativeHelperV5]::FileExists($D3d11Path)) {
        $CurDllSha = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($D3d11Path)
        if ($CurDllSha -eq $script:EdhmOrigDllSha256) {
            Write-Host "      [OK] Verified original EDHM Odyssey 23.00 d3d11.dll (SHA256: $($CurDllSha.Substring(0, 12))...)." -ForegroundColor Green
        } else {
            Write-Host "      [WARNING] Current d3d11.dll (SHA256: $($CurDllSha.Substring(0, 12))...) does not match stock EDHM 23.00." -ForegroundColor Yellow
            Write-Host "                If 'ED Atmospheres EDHM Setup.exe' refuses it, repair/re-apply EDHM 23.00 first." -ForegroundColor Yellow
        }
    }

    Write-Host "      Inspecting EDHM-ini & ShaderFixes for NTFS junctions (Setup.exe ReparsePoint workaround)..." -ForegroundColor Yellow
    $MatResult = Convert-EdhmJunctionsToPhysical -OdysseyDir $OdysseyDir -EdhmBackupDir $EdhmBackupDir

    Write-Host ""
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "  STAGE 1 COMPLETE: Game directory is ready for ED Atmospheres EDHM!" -ForegroundColor Green
    Write-Host "----------------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Host "  Next steps:" -ForegroundColor White
    Write-Host "    1. Close EDHM UI (if open) and run 'ED Atmospheres EDHM Setup.exe'" -ForegroundColor White
    Write-Host "       (version 2026.12.23.2), selecting:" -ForegroundColor White
    Write-Host "       $OdysseyDir\EliteDangerous64.exe" -ForegroundColor Cyan
    Write-Host "    2. Run 'ed-up-launcher.exe' and install ED-UP" -ForegroundColor White
    Write-Host "       (keep 'Use tailored 2DMigoto d3d11_edhm.dll' DISABLED in Settings)." -ForegroundColor White
    Write-Host "    3. Run 'Apply-VR-EDUP-Patch.bat' a SECOND time to apply all VR &" -ForegroundColor White
    Write-Host "       ED-UP compatibility patches and restore your live EDHM_UI links!" -ForegroundColor White
    Write-Host "======================================================================" -ForegroundColor Cyan
    exit 0
}

# =============================================================================
# STAGE 2 (EDHM + Atmospheres 2026.12.23.2) OR STANDALONE (2026.12.23.1)
# =============================================================================
$IsEdhmMode = ($FlavorState.Flavor -eq 'EdhmStage2')
$ModeName   = if ($IsEdhmMode) { 'Edhm' } else { 'Standalone' }
$BackupFolder = if ($IsEdhmMode) { $script:BackupFolderEdhm } else { $script:BackupFolderStandalone }
$BackupDir    = Join-Path $EliteRoot $BackupFolder
$TotalSteps   = if ($IsEdhmMode) { 6 } else { 5 }

Assert-ModManagersClosed

Write-Host "[1/$TotalSteps] Checking target installation and mod state..." -ForegroundColor Yellow
Write-Host "      Game path : $EliteRoot"
if ($IsEdhmMode) {
    Write-Host "      Mod flavor: EDHM Odyssey 23.00 + ED Atmospheres EDHM Experimental (2026.12.23.2)" -ForegroundColor Green
    $PreStateFile = Join-Path $BackupDir $script:JunctionStateFileName
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($PreStateFile)) {
        $PreUtf8  = New-Object System.Text.UTF8Encoding($false)
        $PreState = $PreUtf8.GetString([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($PreStateFile)) | ConvertFrom-Json
        foreach ($Rec in @($PreState.Junctions)) {
            if ($Rec -and $Rec.TargetPath) {
                [void][EdAtmoVrEdupNativeHelperV5]::DirectoryExists([string]$Rec.TargetPath)
            }
        }
    }
} else {
    Write-Host "      Mod flavor: ED Atmospheres Standalone (2026.12.23.1)" -ForegroundColor Green
}
[void](Resolve-EdupMirrorDirectory -OdysseyDir $OdysseyDir)

$RequiredExisting = @(
    "$script:OdysseyRel\d3d11.dll",
    "$script:OdysseyRel\d3dx.ini",
    "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.hlsl",
    "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\particles.hlsl",
    "$script:OdysseyRel\CanopyRainV1\beads.hlsl",
    "$script:OdysseyRel\CanopyRainV1\glass.hlsl"
)
if ($IsEdhmMode) {
    $RequiredExisting += "$script:OdysseyRel\EDHM-ini\3rdPartyMods\Atmospheres.ini"
}
foreach ($Hz in $script:HazeShaderNames) {
    $RequiredExisting += "$script:OdysseyRel\VerticalCloudV1\$Hz.hlsl"
}
foreach ($Req in $RequiredExisting) {
    $FullReq = Join-Path $EliteRoot $Req
    if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($FullReq)) {
        $VerHint = if ($IsEdhmMode) { 'ED Atmospheres EDHM (2026.12.23.2)' } else { 'ED Atmospheres (2026.12.23.1)' }
        throw "Required ED Atmospheres file is missing: $FullReq`nPlease install $VerHint cleanly first!"
    }
}

$D3d11Path   = Join-Path $OdysseyDir 'd3d11.dll'
$EdhmDllPath = Join-Path $OdysseyDir 'd3d11_edhm.dll'

$InstallMode = ''
$TargetMigotoPath = ''
$TargetMigotoBytes = $null
$TargetMigotoInfo = $null

if ([EdAtmoVrEdupNativeHelperV5]::FileExists($EdhmDllPath)) {
    $TargetMigotoBytes = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($EdhmDllPath)
    $TargetMigotoInfo  = Test-KillerTofuDllState -DllBytes $TargetMigotoBytes

    if ($TargetMigotoInfo.State -eq 'Edhm2dMigoto') {
        throw ("In your installation, 'd3d11_edhm.dll' was replaced by ED-UP's experimental 'EDHM_2DMigoto' DLL " +
               "(which lacks KillerTofu's EDTerrainPublisher required by ED Atmospheres!).`n" +
               "Please open 'ed-up-launcher.exe' -> Settings -> EDHM compatibility, DISABLE " +
               "'(Experimental) Use tailored 2DMigoto d3d11_edhm.dll', and run this script again.")
    }
    if ($TargetMigotoInfo.State -eq 'OriginalEdhm23') {
        throw ("'d3d11_edhm.dll' is the stock EDHM 23.00 DLL rather than KillerTofu's ED Atmospheres 3DMigoto DLL!`n" +
               "This happens if ED-UP was installed before 'ED Atmospheres EDHM Setup.exe'.`n" +
               "Please uninstall ED-UP in 'ed-up-launcher.exe', run 'ED Atmospheres EDHM Setup.exe', reinstall ED-UP, and run this script again.")
    }
    if ($TargetMigotoInfo.State -notin @('OriginalKillerTofu', 'PatchedKillerTofu')) {
        throw ("Unknown 'd3d11_edhm.dll' found (SHA-256: $($TargetMigotoInfo.Sha256)).`n" +
               "Expected the 3DMigoto DLL from ED Atmospheres ($script:EdAtmoOrigDllSha256).")
    }

    $InstallMode = 'ChainedWithEdup'
    $TargetMigotoPath = $EdhmDllPath
    Write-Host "      Proxy mode: Chained with ED-UP via d3d11_edhm.dll (VR + Flat 2D compatible)." -ForegroundColor Green
} else {
    $TargetMigotoBytes = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($D3d11Path)
    $TargetMigotoInfo  = Test-KillerTofuDllState -DllBytes $TargetMigotoBytes

    if ($TargetMigotoInfo.State -notin @('OriginalKillerTofu', 'PatchedKillerTofu')) {
        throw ("'d3d11_edhm.dll' does not exist and 'd3d11.dll' does not belong to ED Atmospheres " +
               "(SHA-256: $($TargetMigotoInfo.Sha256)).`n" +
               "If ED-UP was installed before ED Atmospheres, briefly uninstall ED-UP in its launcher, " +
               "install ED Atmospheres first, install ED-UP on top, and run this script again.")
    }

    $InstallMode = 'StandaloneEdAtmospheres'
    $TargetMigotoPath = $D3d11Path
    Write-Host "      Proxy mode: ED Atmospheres direct d3d11.dll (prepared for optional ED-UP chaining; VR + Flat 2D compatible)." -ForegroundColor Green
}

$ManagedFiles    = Get-ManagedAtmosphereShaderFiles -Mode $ModeName
$DeltaMappings   = Get-ManagedDeltaMappings -Mode $ModeName
$DeltaSpecsByRel = @{}
foreach ($Dm in $DeltaMappings) {
    $DeltaPath = Join-Path $PackageRoot "patches\$($Dm.DeltaRel)"
    $DeltaSpecsByRel[$Dm.RelPath] = Read-DeltaPatchSpec -DeltaFilePath $DeltaPath
}

Write-Host "[2/$TotalSteps] Verifying / creating original backup in '$BackupFolder'..." -ForegroundColor Yellow

$NewBackups = 0
$ExistingBackups = 0

# Back up original KillerTofu 3DMigoto DLL (EFF3132E...)
$BackupDllPath = Join-Path $BackupDir "$script:OdysseyRel\d3d11.dll"
if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($BackupDllPath)) {
    if ($TargetMigotoInfo.State -eq 'OriginalKillerTofu') {
        [EdAtmoVrEdupNativeHelperV5]::CopyFileOverwrite($TargetMigotoPath, $BackupDllPath)
    } else {
        $RestoredOrig = [byte[]]$TargetMigotoBytes.Clone()
        [Array]::Copy($script:PeOrigBranchBytes, 0, $RestoredOrig, $script:PePatchOffset, $script:PeOrigBranchBytes.Length)
        [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($BackupDllPath, $RestoredOrig)
    }
    $BakDllHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($BackupDllPath)
    if ($BakDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "SHA-256 verification of original d3d11.dll backup failed ($BakDllHash != $script:EdAtmoOrigDllSha256)."
    }
    $NewBackups++
} else {
    $ExistingDllHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($BackupDllPath)
    if ($ExistingDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "Existing d3d11.dll backup in '$BackupFolder' does not match ED Atmospheres ($ExistingDllHash != $script:EdAtmoOrigDllSha256)."
    }
    $ExistingBackups++
}

# In EDHM mode, also keep a safety backup copy of EDHM's d3dx.ini before surgical [System] edits
if ($IsEdhmMode) {
    $LiveEdhmD3dx = Join-Path $OdysseyDir 'd3dx.ini'
    $BakEdhmD3dx  = Join-Path $BackupDir "$script:OdysseyRel\d3dx.ini"
    if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($BakEdhmD3dx)) {
        [EdAtmoVrEdupNativeHelperV5]::CopyFileOverwrite($LiveEdhmD3dx, $BakEdhmD3dx)
        $NewBackups++
    } else {
        $ExistingBackups++
    }
}

# Back up and SHA-256 verify all 27 original INI, HLSL, and .8000.bin files
foreach ($Rel in $ManagedFiles) {
    $LiveFile = Join-Path $EliteRoot $Rel
    $BakFile  = Join-Path $BackupDir $Rel
    $ExpectedOrigSha    = if ($DeltaSpecsByRel.ContainsKey($Rel)) { $DeltaSpecsByRel[$Rel].OriginalSha256 } else { $null }
    $ExpectedPatchedSha = if ($DeltaSpecsByRel.ContainsKey($Rel)) { $DeltaSpecsByRel[$Rel].PatchedSha256 } else { $null }

    if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($BakFile)) {
        if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($LiveFile)) {
            throw "Original file to back up was not found: $LiveFile"
        }
        $LiveHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($LiveFile)
        if ($ExpectedOrigSha -and $LiveHash -ne $ExpectedOrigSha) {
            if ($LiveHash -eq $ExpectedPatchedSha) {
                throw "File '$Rel' is already patched to $script:PatchVersion, but no original backup exists under '$BackupDir'. Please reinstall ED Atmospheres cleanly first."
            }
            $BuildLabel = if ($IsEdhmMode) { 'ED Atmospheres EDHM 2026.12.23.2' } else { 'ED Atmospheres 2026.12.23.1' }
            throw ("Existing file '$Rel' does not match unmodified $BuildLabel`n" +
                   "  Found   : $LiveHash`n" +
                   "  Expected: $ExpectedOrigSha`n" +
                   "Please restore unmodified $BuildLabel files first.")
        }
        [EdAtmoVrEdupNativeHelperV5]::CopyFileOverwrite($LiveFile, $BakFile)
        $BakHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($BakFile)
        if ($LiveHash -ne $BakHash) {
            throw "SHA-256 verification of backup failed for: $BakFile"
        }
        $NewBackups++
    } else {
        if ($ExpectedOrigSha) {
            $BakHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($BakFile)
            if ($BakHash -ne $ExpectedOrigSha) {
                throw ("Original backup '$BakFile' has an unexpected SHA-256`n" +
                       "  Found   : $BakHash`n" +
                       "  Expected: $ExpectedOrigSha")
            }
        }
        $ExistingBackups++
    }
}
Write-Host "      Original backup verified ($NewBackups newly backed up, $ExistingBackups already protected)." -ForegroundColor Green

Write-Host "[3/$TotalSteps] Switching ED Atmospheres 3DMigoto DLL to true chained-proxy mode..." -ForegroundColor Yellow
$DllLeafName = Split-Path $TargetMigotoPath -Leaf
if ($TargetMigotoInfo.State -eq 'OriginalKillerTofu') {
    $PatchedBytes = ConvertTo-PatchedKillerTofuDllBytes -OrigBytes $TargetMigotoBytes
    [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($TargetMigotoPath, $PatchedBytes)
    $VerifyDiskInfo = Test-KillerTofuDllState -DllBytes ([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($TargetMigotoPath))
    if ($VerifyDiskInfo.State -ne 'PatchedKillerTofu') {
        throw "Post-write verification of patched '$DllLeafName' on disk failed."
    }
    Write-Host "      [OK] Patched $DllLeafName (6-byte proxy mode @ 0x06FCFA, EDTerrainPublisher preserved, SHA256: $($VerifyDiskInfo.Sha256.Substring(0, 12))...)." -ForegroundColor Green
} else {
    Write-Host "      [OK] $DllLeafName is already in chained-proxy mode (SHA256: $($TargetMigotoInfo.Sha256.Substring(0, 12))...)." -ForegroundColor Green
}

Write-Host "[4/$TotalSteps] Applying clean-room delta patches & compiling 13 DirectX 11 .8000.bin shaders..." -ForegroundColor Yellow

foreach ($Dm in $DeltaMappings) {
    $OrigBakPath = Join-Path $BackupDir $Dm.RelPath
    $DstLivePath = Join-Path $EliteRoot $Dm.RelPath
    $Spec        = $DeltaSpecsByRel[$Dm.RelPath]
    $OrigBytes   = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($OrigBakPath)
    $PatchedData = Invoke-LineDeltaPatch -OrigBytes $OrigBytes -DeltaSpec $Spec -Label $Dm.Label
    [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($DstLivePath, $PatchedData)
    Write-Host "      [OK] Delta patch applied & SHA-256 verified: $($Dm.Label)" -ForegroundColor Green
}

$Utf8NoBom   = New-Object System.Text.UTF8Encoding($false)
$Utf8WithBom = New-Object System.Text.UTF8Encoding($true)
$MetaPath    = Join-Path $BackupDir $script:MetaFileName
$MetaObj     = [ordered]@{
    PatchVersion                 = $script:PatchVersion
    Flavor                       = $ModeName
    EdupIniPath                  = ''
    PreviousDesktopWindow        = ''
    PreviousRealDll              = ''
    EdhmD3dxHadHook              = $false
    EdhmD3dxPreviousHook         = ''
    EdhmD3dxPreviousLoadRedirect = ''
    EdhmD3dxPreviousPlatformUpd  = ''
}
if ([EdAtmoVrEdupNativeHelperV5]::FileExists($MetaPath)) {
    try {
        $LoadedMeta = $Utf8NoBom.GetString([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($MetaPath)) | ConvertFrom-Json
        foreach ($Prop in $LoadedMeta.PSObject.Properties) {
            $MetaObj[$Prop.Name] = $Prop.Value
        }
        $MetaObj['PatchVersion'] = $script:PatchVersion
        $MetaObj['Flavor']       = $ModeName
    } catch {}
}

# In EDHM mode, surgically configure [System] in EDHM's d3dx.ini for unified ID3D11Device identity (DLAA/DLSS)
if ($IsEdhmMode) {
    $EdhmD3dxPath = Join-Path $OdysseyDir 'd3dx.ini'
    $D3dxRaw      = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($EdhmD3dxPath)
    $D3dxBom      = ($D3dxRaw.Length -ge 3 -and $D3dxRaw[0] -eq 0xEF -and $D3dxRaw[1] -eq 0xBB -and $D3dxRaw[2] -eq 0xBF)
    $D3dxEnc      = if ($D3dxBom) { $Utf8WithBom } else { $Utf8NoBom }
    $D3dxText     = if ($D3dxBom) { $Utf8WithBom.GetString($D3dxRaw, 3, $D3dxRaw.Length - 3) } else { $Utf8NoBom.GetString($D3dxRaw) }

    if ([string]::IsNullOrEmpty([string]$MetaObj['EdhmD3dxPreviousLoadRedirect'])) {
        $BakEdhmD3dx  = Join-Path $BackupDir "$script:OdysseyRel\d3dx.ini"
        $BaseRaw      = if ([EdAtmoVrEdupNativeHelperV5]::FileExists($BakEdhmD3dx)) { [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($BakEdhmD3dx) } else { $D3dxRaw }
        $BaseBom      = ($BaseRaw.Length -ge 3 -and $BaseRaw[0] -eq 0xEF -and $BaseRaw[1] -eq 0xBB -and $BaseRaw[2] -eq 0xBF)
        $BaseText     = if ($BaseBom) { $Utf8WithBom.GetString($BaseRaw, 3, $BaseRaw.Length - 3) } else { $Utf8NoBom.GetString($BaseRaw) }
        $CurHook      = Get-IniKeyValue -IniText $BaseText -Section 'System' -Key 'hook'
        $CurRedir     = Get-IniKeyValue -IniText $BaseText -Section 'System' -Key 'load_library_redirect'
        $CurPlat      = Get-IniKeyValue -IniText $BaseText -Section 'System' -Key 'allow_platform_update'
        $MetaObj['EdhmD3dxHadHook']              = ($null -ne $CurHook)
        $MetaObj['EdhmD3dxPreviousHook']         = if ($null -ne $CurHook) { $CurHook } else { '' }
        $MetaObj['EdhmD3dxPreviousLoadRedirect'] = if ($null -ne $CurRedir) { $CurRedir } else { '2' }
        $MetaObj['EdhmD3dxPreviousPlatformUpd']  = if ($null -ne $CurPlat) { $CurPlat } else { '1' }
    }

    $NewD3dx = Set-IniKeySurgical -IniText $D3dxText -Section 'System' -Key 'hook' -Value 'device' -Separator '='
    $NewD3dx = Set-IniKeySurgical -IniText $NewD3dx  -Section 'System' -Key 'load_library_redirect' -Value '0' -Separator '='
    $NewD3dx = Set-IniKeySurgical -IniText $NewD3dx  -Section 'System' -Key 'allow_platform_update' -Value '1' -Separator '='

    if ($NewD3dx -cne $D3dxText) {
        [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($EdhmD3dxPath, $D3dxEnc.GetBytes($NewD3dx))
        Write-Host "      [OK] Configured EDHM d3dx.ini [System]: hook=device, load_library_redirect=0, allow_platform_update=1" -ForegroundColor Green
    } else {
        Write-Host "      [OK] EDHM d3dx.ini [System] already configured for unified D3D11 device identity." -ForegroundColor Green
    }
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

$HlslArr      = [string[]]($ShadersToCompile | ForEach-Object { $_.Hlsl })
$EntryArr     = [string[]]($ShadersToCompile | ForEach-Object { 'main' })
$TargetArr    = [string[]]($ShadersToCompile | ForEach-Object { $_.Target })
$CompiledBins = [EdAtmoVrEdupNativeHelperV5]::CompileBatchParallel($HlslArr, $EntryArr, $TargetArr, [uint32]0x8000)

for ($idx = 0; $idx -lt $ShadersToCompile.Count; $idx++) {
    $S = $ShadersToCompile[$idx]
    $DxbcBytes = $CompiledBins[$idx]
    [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($S.Bin, $DxbcBytes)
    $Hash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($S.Bin).Substring(0, 12)
    Write-Host "      [OK] Compiled: $($S.Name) ($($DxbcBytes.Length) bytes, DXBC, SHA256: $Hash...)" -ForegroundColor Green
}

$NextStep = 5
if ($IsEdhmMode) {
    Write-Host "[5/$TotalSteps] Syncing patched Atmospheres.ini to EDHM_UI & restoring live NTFS junctions..." -ForegroundColor Yellow
    Restore-EdhmJunctionsWithSyncedAddons -OdysseyDir $OdysseyDir -EdhmBackupDir $BackupDir
    $NextStep = 6
}

Write-Host "[$NextStep/$TotalSteps] Configuring ED-UP (edup.ini: chaining & 16:9 desktop window for F2 menu)..." -ForegroundColor Yellow

$MirrorDir = Resolve-EdupMirrorDirectory -OdysseyDir $OdysseyDir
$EdupIniCandidates = New-Object System.Collections.Generic.List[string]
if ($MirrorDir) {
    $MirrorIni = Join-Path $MirrorDir 'edup.ini'
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($MirrorIni)) {
        $EdupIniCandidates.Add($MirrorIni)
    }
    $MirrorState = Join-Path $MirrorDir 'state.ini'
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($MirrorState)) {
        $StateText = [System.IO.File]::ReadAllText($MirrorState, [System.Text.Encoding]::UTF8)
        if ($StateText -match '\[file\.edhm_2dmigoto\]') {
            Write-Host "      [WARNING] '$MirrorState' contains [file.edhm_2dmigoto]. Please keep 'Use tailored 2DMigoto' disabled in the ED-UP launcher!" -ForegroundColor Yellow
        }
    }
}
$LocalGameIni = Join-Path $OdysseyDir 'edup.ini'
if ([EdAtmoVrEdupNativeHelperV5]::FileExists($LocalGameIni) -and -not ($EdupIniCandidates -contains $LocalGameIni)) {
    $EdupIniCandidates.Add($LocalGameIni)
}

if ($EdupIniCandidates.Count -gt 0) {
    $PrimaryIni   = $EdupIniCandidates[0]
    $PrimaryBytes = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($PrimaryIni)
    $HasUtf8Bom   = ($PrimaryBytes.Length -ge 3 -and $PrimaryBytes[0] -eq 0xEF -and $PrimaryBytes[1] -eq 0xBB -and $PrimaryBytes[2] -eq 0xBF)
    $PrimaryText  = if ($HasUtf8Bom) { $Utf8WithBom.GetString($PrimaryBytes, 3, $PrimaryBytes.Length - 3) } else { $Utf8NoBom.GetString($PrimaryBytes) }

    if ([string]::IsNullOrEmpty([string]$MetaObj['EdupIniPath'])) {
        $PrevDesktopWin = Get-IniKeyValue -IniText $PrimaryText -Section 'visual' -Key 'desktop_window'
        $PrevRealDll    = Get-IniKeyValue -IniText $PrimaryText -Section 'advanced' -Key 'real_dll'
        $MetaObj['EdupIniPath']           = $PrimaryIni
        $MetaObj['PreviousDesktopWindow'] = if ($null -ne $PrevDesktopWin) { $PrevDesktopWin } else { '' }
        $MetaObj['PreviousRealDll']       = if ($null -ne $PrevRealDll) { $PrevRealDll } else { '' }
    }

    foreach ($IniFile in $EdupIniCandidates) {
        $RawBytes = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($IniFile)
        $Bom      = ($RawBytes.Length -ge 3 -and $RawBytes[0] -eq 0xEF -and $RawBytes[1] -eq 0xBB -and $RawBytes[2] -eq 0xBF)
        $Enc      = if ($Bom) { $Utf8WithBom } else { $Utf8NoBom }
        $IniText  = if ($Bom) { $Utf8WithBom.GetString($RawBytes, 3, $RawBytes.Length - 3) } else { $Utf8NoBom.GetString($RawBytes) }

        $UpdatedText = Set-EdupIniKeySurgical -IniText $IniText -Section 'visual' -Key 'desktop_window' -Value 'game'
        if ($InstallMode -eq 'ChainedWithEdup') {
            $UpdatedText = Set-EdupIniKeySurgical -IniText $UpdatedText -Section 'advanced' -Key 'real_dll' -Value 'd3d11_edhm.dll'
        }

        if ($UpdatedText -cne $IniText) {
            [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($IniFile, $Enc.GetBytes($UpdatedText))
            Write-Host "      [OK] Updated: $IniFile (desktop_window = game$(if ($InstallMode -eq 'ChainedWithEdup') { ', real_dll = d3d11_edhm.dll' }))" -ForegroundColor Green
        } else {
            Write-Host "      [OK] Already configured: $IniFile" -ForegroundColor Green
        }
    }
} else {
    Write-Host "      [NOTE] No edup.ini found yet. If you install ED-UP after this step, simply run 'Apply-VR-EDUP-Patch.bat' once more so 'desktop_window = game' is configured automatically." -ForegroundColor Yellow
}

$MetaJson = ($MetaObj | ConvertTo-Json -Depth 4) + "`n"
[EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($MetaPath, $Utf8NoBom.GetBytes($MetaJson))

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  Compatibility Patch ($script:PatchVersion) applied successfully!" -ForegroundColor Green
Write-Host "  - VR & Flat 2D : Works seamlessly in both VR headset and 2D desktop mode" -ForegroundColor Green
Write-Host "  - Atmospheres  : Stereoscopic dual-eye VR + 3D rain/snow + F2 settings menu" -ForegroundColor Green
Write-Host "  - ED-UP        : DLAA/DLSS (F7 toggle), F8 headset menu & On-Foot VR active" -ForegroundColor Green
if ($IsEdhmMode) {
    Write-Host "  - EDHM + UI    : Live HUD theme switching via EDHM_UI + F11 reload preserved" -ForegroundColor Green
    Write-Host "  - Climate Tool : Launch via 'Start-Climate-Helper.bat' when ED-UP is active" -ForegroundColor Green
}
Write-Host "======================================================================" -ForegroundColor Cyan

} catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
