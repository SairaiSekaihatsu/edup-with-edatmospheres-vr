[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$GamePath = '',

    [Parameter(Mandatory = $false)]
    [ValidateSet('Auto', 'Edhm', 'Standalone')]
    [string]$Mode = 'Auto',

    [Parameter(Mandatory = $false)]
    [switch]$PrepareForAtmospheresRestore,

    [Parameter(Mandatory = $false)]
    [switch]$NonInteractive,

    [Parameter(Mandatory = $false)]
    [switch]$RemoveBackup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common-VrEdupHelper.ps1')

$PackageRoot = Split-Path -Parent $PSScriptRoot

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  ED Atmospheres + EDHM + ED-UP Patch ($script:PatchVersion) -- Uninstall / Restore" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

try {

Assert-EliteNotRunning
Assert-ModManagersClosed

$EliteRoot   = Resolve-EliteInstallRoot -InputPath $GamePath -PackageRootDir $PackageRoot -ForUninstall
$OdysseyDir  = Join-Path $EliteRoot $script:OdysseyRel
$FlavorState = Get-EliteModFlavorState -EliteRoot $EliteRoot

$EdhmBackupDir = Join-Path $EliteRoot $script:BackupFolderEdhm
$StdBackupDir  = Join-Path $EliteRoot $script:BackupFolderStandalone

$HasEdhmAtmoBak = [EdAtmoVrEdupNativeHelperV5]::FileExists((Join-Path $EdhmBackupDir "$script:OdysseyRel\EDHM-ini\3rdPartyMods\Atmospheres.ini"))
$HasEdhmJuncSt  = [EdAtmoVrEdupNativeHelperV5]::FileExists((Join-Path $EdhmBackupDir $script:JunctionStateFileName))
$HasStdBak      = [EdAtmoVrEdupNativeHelperV5]::FileExists((Join-Path $StdBackupDir "$script:OdysseyRel\d3dx.ini"))

$ResolvedMode = $Mode
if ($ResolvedMode -eq 'Auto') {
    if ($FlavorState.IsEdhmD3dx) {
        $ResolvedMode = 'Edhm'
    } elseif ($FlavorState.Flavor -eq 'Standalone') {
        $ResolvedMode = 'Standalone'
    } elseif ($HasEdhmAtmoBak -or $HasEdhmJuncSt) {
        $ResolvedMode = 'Edhm'
    } elseif ($HasStdBak) {
        $ResolvedMode = 'Standalone'
    } else {
        throw "No original patch backup directory found under '$EliteRoot' ('$script:BackupFolderEdhm' or '$script:BackupFolderStandalone'). Nothing to restore."
    }
}

# Handle Stage-1-only rollback (user ran Stage 1 on EDHM, did not install ED Atmospheres EDHM yet, and clicked Undo)
if ($ResolvedMode -eq 'Edhm' -and -not $HasEdhmAtmoBak -and $HasEdhmJuncSt) {
    Write-Host "[Stage 1 Rollback] Restoring original EDHM_UI NTFS junctions..." -ForegroundColor Yellow
    Restore-EdhmJunctionsWithSyncedAddons -OdysseyDir $OdysseyDir -EdhmBackupDir $EdhmBackupDir
    if ($RemoveBackup) {
        Remove-Item -LiteralPath $EdhmBackupDir -Recurse -Force
        Write-Host "      Backup directory '$script:BackupFolderEdhm' was removed (-RemoveBackup)." -ForegroundColor Yellow
    }
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "  Original EDHM_UI NTFS junctions restored successfully!" -ForegroundColor Green
    Write-Host "======================================================================" -ForegroundColor Cyan
    exit 0
}

$IsEdhmMode   = ($ResolvedMode -eq 'Edhm')
$BackupFolder = if ($IsEdhmMode) { $script:BackupFolderEdhm } else { $script:BackupFolderStandalone }
$BackupDir    = if ($IsEdhmMode) { $EdhmBackupDir } else { $StdBackupDir }
$TotalSteps   = if ($IsEdhmMode) { 5 } else { 4 }

Write-Host "[1/$TotalSteps] Checking original backup under:" -ForegroundColor Yellow
Write-Host "      $BackupDir (Mode: $ResolvedMode)"

if (-not [EdAtmoVrEdupNativeHelperV5]::DirectoryExists($BackupDir)) {
    throw "No original backup directory found under '$BackupDir'. Nothing to restore."
}

$ManagedFiles = Get-ManagedAtmosphereShaderFiles -Mode $ResolvedMode
foreach ($Rel in $ManagedFiles) {
    $BakFile = Join-Path $BackupDir $Rel
    if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($BakFile)) {
        throw "Backup is incomplete! Missing file in backup: $BakFile"
    }
}

Write-Host "[2/$TotalSteps] Restoring original INI, HLSL shaders, and .8000.bin files..." -ForegroundColor Yellow

$RestoredCount = 0
foreach ($Rel in $ManagedFiles) {
    $BakFile  = Join-Path $BackupDir $Rel
    $LiveFile = Join-Path $EliteRoot $Rel
    [EdAtmoVrEdupNativeHelperV5]::CopyFileOverwrite($BakFile, $LiveFile)

    $BakHash  = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($BakFile)
    $LiveHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($LiveFile)
    if ($BakHash -ne $LiveHash) {
        throw "SHA-256 verification after restoration failed for: $LiveFile"
    }
    $RestoredCount++
}
Write-Host "      [OK] Restored $RestoredCount files from '$BackupFolder' and verified via SHA-256." -ForegroundColor Green

Write-Host "[3/$TotalSteps] Restoring unmodified ED Atmospheres 3DMigoto DLL..." -ForegroundColor Yellow

$BackupDllPath = Join-Path $BackupDir "$script:OdysseyRel\d3d11.dll"
if ([EdAtmoVrEdupNativeHelperV5]::FileExists($BackupDllPath)) {
    $EdhmDllPath = Join-Path $OdysseyDir 'd3d11_edhm.dll'
    $D3d11Path   = Join-Path $OdysseyDir 'd3d11.dll'

    # As long as ED-UP is still installed as d3d11.dll, KillerTofu's original DLL belongs at d3d11_edhm.dll!
    $RestoreDllTarget = if ([EdAtmoVrEdupNativeHelperV5]::FileExists($EdhmDllPath)) { $EdhmDllPath } else { $D3d11Path }
    [EdAtmoVrEdupNativeHelperV5]::CopyFileOverwrite($BackupDllPath, $RestoreDllTarget)

    $RestoredDllHash = [EdAtmoVrEdupNativeHelperV5]::ComputeSha256($RestoreDllTarget)
    if ($RestoredDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "SHA-256 verification of restored DLL failed: $RestoreDllTarget"
    }
    Write-Host "      [OK] Restored $(Split-Path $RestoreDllTarget -Leaf) to original state (SHA256: $($RestoredDllHash.Substring(0, 12))...)." -ForegroundColor Green
} else {
    Write-Host "      [NOTE] No d3d11.dll backup stored in backup directory." -ForegroundColor Yellow
}

$Utf8NoBom   = New-Object System.Text.UTF8Encoding($false)
$Utf8WithBom = New-Object System.Text.UTF8Encoding($true)
$MetaPath    = Join-Path $BackupDir $script:MetaFileName
$Meta        = $null
if ([EdAtmoVrEdupNativeHelperV5]::FileExists($MetaPath)) {
    try {
        $MetaJson = $Utf8NoBom.GetString([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($MetaPath))
        $Meta     = $MetaJson | ConvertFrom-Json
    } catch {
        Write-Host "      [WARNING] Failed to parse $($script:MetaFileName): $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

$EdupStep = 4
if ($IsEdhmMode) {
    Write-Host "[4/$TotalSteps] Restoring EDHM d3dx.ini [System] configuration..." -ForegroundColor Yellow
    $EdhmD3dxPath = Join-Path $OdysseyDir 'd3dx.ini'
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($EdhmD3dxPath)) {
        $RawD3dx  = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($EdhmD3dxPath)
        $BomD3dx  = ($RawD3dx.Length -ge 3 -and $RawD3dx[0] -eq 0xEF -and $RawD3dx[1] -eq 0xBB -and $RawD3dx[2] -eq 0xBF)
        $EncD3dx  = if ($BomD3dx) { $Utf8WithBom } else { $Utf8NoBom }
        $D3dxText = if ($BomD3dx) { $Utf8WithBom.GetString($RawD3dx, 3, $RawD3dx.Length - 3) } else { $Utf8NoBom.GetString($RawD3dx) }

        $HadHook   = if ($Meta -and $Meta.PSObject.Properties['EdhmD3dxHadHook']) { [bool]$Meta.EdhmD3dxHadHook } else { $false }
        $PrevHook  = if ($Meta -and $Meta.PSObject.Properties['EdhmD3dxPreviousHook']) { [string]$Meta.EdhmD3dxPreviousHook } else { '' }
        $PrevRedir = if ($Meta -and $Meta.PSObject.Properties['EdhmD3dxPreviousLoadRedirect'] -and -not [string]::IsNullOrEmpty([string]$Meta.EdhmD3dxPreviousLoadRedirect)) { [string]$Meta.EdhmD3dxPreviousLoadRedirect } else { '2' }
        $PrevPlat  = if ($Meta -and $Meta.PSObject.Properties['EdhmD3dxPreviousPlatformUpd'] -and -not [string]::IsNullOrEmpty([string]$Meta.EdhmD3dxPreviousPlatformUpd)) { [string]$Meta.EdhmD3dxPreviousPlatformUpd } else { '1' }

        $RestD3dx = $D3dxText
        if ($HadHook -and -not [string]::IsNullOrEmpty($PrevHook)) {
            $RestD3dx = Set-IniKeySurgical -IniText $RestD3dx -Section 'System' -Key 'hook' -Value $PrevHook -Separator '='
        } else {
            $RestD3dx = Remove-IniKeySurgical -IniText $RestD3dx -Section 'System' -Key 'hook'
        }
        $RestD3dx = Set-IniKeySurgical -IniText $RestD3dx -Section 'System' -Key 'load_library_redirect' -Value $PrevRedir -Separator '='
        $RestD3dx = Set-IniKeySurgical -IniText $RestD3dx -Section 'System' -Key 'allow_platform_update' -Value $PrevPlat -Separator '='

        if ($RestD3dx -cne $D3dxText) {
            [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($EdhmD3dxPath, $EncD3dx.GetBytes($RestD3dx))
            Write-Host "      [OK] Restored EDHM d3dx.ini [System] (load_library_redirect=$PrevRedir, allow_platform_update=$PrevPlat$(if (-not $HadHook) { ', removed hook=device' }))." -ForegroundColor Green
        } else {
            Write-Host "      [OK] EDHM d3dx.ini [System] already in original state." -ForegroundColor Green
        }
    }
    $EdupStep = 5
}

Write-Host "[$EdupStep/$TotalSteps] Restoring previous desktop_window setting in edup.ini (if recorded)..." -ForegroundColor Yellow

if ($Meta -and $Meta.EdupIniPath -and [EdAtmoVrEdupNativeHelperV5]::FileExists($Meta.EdupIniPath)) {
    try {
        $RawBytes = [EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($Meta.EdupIniPath)
        $Bom      = ($RawBytes.Length -ge 3 -and $RawBytes[0] -eq 0xEF -and $RawBytes[1] -eq 0xBB -and $RawBytes[2] -eq 0xBF)
        $Enc      = if ($Bom) { $Utf8WithBom } else { $Utf8NoBom }
        $IniText  = if ($Bom) { $Utf8WithBom.GetString($RawBytes, 3, $RawBytes.Length - 3) } else { $Utf8NoBom.GetString($RawBytes) }

        $CurVal = Get-IniKeyValue -IniText $IniText -Section 'visual' -Key 'desktop_window'
        if ($CurVal -ieq 'game' -and -not [string]::IsNullOrWhiteSpace($Meta.PreviousDesktopWindow)) {
            $RestoredIni = Set-EdupIniKeySurgical -IniText $IniText -Section 'visual' -Key 'desktop_window' -Value $Meta.PreviousDesktopWindow
            [EdAtmoVrEdupNativeHelperV5]::WriteAllBytesLong($Meta.EdupIniPath, $Enc.GetBytes($RestoredIni))
            Write-Host "      [OK] $($Meta.EdupIniPath): restored desktop_window to '$($Meta.PreviousDesktopWindow)'." -ForegroundColor Green
        } else {
            Write-Host "      [OK] $($Meta.EdupIniPath): kept current user setting ('$CurVal') unchanged." -ForegroundColor Green
        }
    } catch {
        Write-Host "      [WARNING] Failed to restore edup.ini setting: $($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host "      [OK] No recorded edup.ini modification found." -ForegroundColor Green
}

if ([EdAtmoVrEdupNativeHelperV5]::FileExists($MetaPath)) {
    Remove-Item -LiteralPath $MetaPath -Force -ErrorAction SilentlyContinue
}

# Optional helper for EDHM mode: prepare physical folders if the user wants to run 'ED Atmospheres EDHM Setup.exe -> Restore previous files'
if ($IsEdhmMode) {
    $EdhmIniLink = Join-Path $OdysseyDir 'EDHM-ini'
    $ShaderLink  = Join-Path $OdysseyDir 'ShaderFixes'
    $HasActiveJunctions = ([EdAtmoVrEdupNativeHelperV5]::IsReparsePoint($EdhmIniLink)) -or
                          ([EdAtmoVrEdupNativeHelperV5]::IsReparsePoint($ShaderLink))

    $DoDematerialize = $PrepareForAtmospheresRestore.IsPresent
    if (-not $DoDematerialize -and -not $NonInteractive -and $HasActiveJunctions -and [Environment]::UserInteractive) {
        Write-Host ""
        Write-Host "      [OPTIONAL] EDHM_UI NTFS junctions are currently active." -ForegroundColor Cyan
        Write-Host "      If you plan to run 'ED Atmospheres EDHM Setup.exe -> Restore previous files' next," -ForegroundColor Cyan
        Write-Host "      Setup.exe requires EDHM-ini & ShaderFixes to be temporary physical folders." -ForegroundColor Cyan
        $Ans = Read-Host "      Convert EDHM-ini & ShaderFixes to physical folders for Setup.exe Restore now? [y/N]"
        if ($Ans -match '^(y|yes)$') {
            $DoDematerialize = $true
        }
    }

    if ($DoDematerialize -and $HasActiveJunctions) {
        Write-Host "      Materializing EDHM-ini & ShaderFixes for 'ED Atmospheres EDHM Setup.exe'..." -ForegroundColor Yellow
        [void](Convert-EdhmJunctionsToPhysical -OdysseyDir $OdysseyDir -EdhmBackupDir $BackupDir -RemoveSyncedAtmospheresIniFromTarget)
        if ([EdAtmoVrEdupNativeHelperV5]::FileExists((Join-Path $OdysseyDir 'd3d11_edhm.dll'))) {
            Write-Host "      [IMPORTANT] Before running 'ED Atmospheres EDHM Setup.exe -> Restore previous files'," -ForegroundColor Yellow
            Write-Host "                  open 'ed-up-launcher.exe' and click 'Uninstall' so d3d11_edhm.dll returns to d3d11.dll!" -ForegroundColor Yellow
        }
    }
}

if ($RemoveBackup) {
    Remove-Item -LiteralPath $BackupDir -Recurse -Force
    Write-Host "      Backup directory '$BackupFolder' was also removed (-RemoveBackup)." -ForegroundColor Yellow
} else {
    Write-Host "      Backup directory '$BackupFolder' was kept for safety." -ForegroundColor DarkGray
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  Original mod files restored successfully!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

} catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
