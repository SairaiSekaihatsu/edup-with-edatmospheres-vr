[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$GamePath = '',

    [Parameter(Mandatory = $false)]
    [switch]$RemoveBackup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common-VrEdupHelper.ps1')

$PackageRoot = Split-Path -Parent $PSScriptRoot

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  ED Atmospheres VR + ED-UP Patch ($script:PatchVersion) -- Uninstall / Restore" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

try {

Assert-EliteNotRunning

$EliteRoot  = Resolve-EliteInstallRoot -InputPath $GamePath -PackageRootDir $PackageRoot -ForUninstall
$OdysseyDir = Join-Path $EliteRoot $script:OdysseyRel
$BackupDir  = Join-Path $EliteRoot $script:BackupFolderName

Write-Host "[1/4] Checking original backup under:" -ForegroundColor Yellow
Write-Host "      $BackupDir"

if (-not [EdAtmoVrEdupNativeHelper]::DirectoryExists($BackupDir)) {
    throw "No original backup directory found under '$BackupDir'. Nothing to restore."
}

$ManagedFiles = Get-ManagedAtmosphereShaderFiles
foreach ($Rel in $ManagedFiles) {
    $BakFile = Join-Path $BackupDir $Rel
    if (-not [EdAtmoVrEdupNativeHelper]::FileExists($BakFile)) {
        throw "Backup is incomplete! Missing file in backup: $BakFile"
    }
}

Write-Host "[2/4] Restoring original d3dx.ini, HLSL shaders, and .8000.bin files..." -ForegroundColor Yellow

$RestoredCount = 0
foreach ($Rel in $ManagedFiles) {
    $BakFile  = Join-Path $BackupDir $Rel
    $LiveFile = Join-Path $EliteRoot $Rel
    [EdAtmoVrEdupNativeHelper]::CopyFileOverwrite($BakFile, $LiveFile)

    $BakHash  = [EdAtmoVrEdupNativeHelper]::ComputeSha256($BakFile)
    $LiveHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($LiveFile)
    if ($BakHash -ne $LiveHash) {
        throw "SHA-256 verification after restoration failed for: $LiveFile"
    }
    $RestoredCount++
}
Write-Host "      [OK] Restored $RestoredCount files from '$script:BackupFolderName' and verified via SHA-256." -ForegroundColor Green

Write-Host "[3/4] Restoring unmodified ED Atmospheres 3DMigoto DLL..." -ForegroundColor Yellow

$BackupDllPath = Join-Path $BackupDir "$script:OdysseyRel\d3d11.dll"
if ([EdAtmoVrEdupNativeHelper]::FileExists($BackupDllPath)) {
    $EdhmDllPath = Join-Path $OdysseyDir 'd3d11_edhm.dll'
    $D3d11Path   = Join-Path $OdysseyDir 'd3d11.dll'

    # As long as ED-UP is still installed as d3d11.dll, KillerTofu's original DLL belongs at d3d11_edhm.dll!
    $RestoreDllTarget = if ([EdAtmoVrEdupNativeHelper]::FileExists($EdhmDllPath)) { $EdhmDllPath } else { $D3d11Path }
    [EdAtmoVrEdupNativeHelper]::CopyFileOverwrite($BackupDllPath, $RestoreDllTarget)

    $RestoredDllHash = [EdAtmoVrEdupNativeHelper]::ComputeSha256($RestoreDllTarget)
    if ($RestoredDllHash -ne $script:EdAtmoOrigDllSha256) {
        throw "SHA-256 verification of restored DLL failed: $RestoreDllTarget"
    }
    Write-Host "      [OK] Restored $(Split-Path $RestoreDllTarget -Leaf) to original state (SHA256: $($RestoredDllHash.Substring(0, 12))...)." -ForegroundColor Green
} else {
    Write-Host "      [NOTE] No d3d11.dll backup stored in backup directory (only VR shaders and d3dx.ini were restored)." -ForegroundColor Yellow
}

Write-Host "[4/4] Restoring previous desktop_window setting in edup.ini (if recorded)..." -ForegroundColor Yellow

$MetaPath = Join-Path $BackupDir $script:MetaFileName
if ([EdAtmoVrEdupNativeHelper]::FileExists($MetaPath)) {
    try {
        $Utf8NoBom   = New-Object System.Text.UTF8Encoding($false)
        $Utf8WithBom = New-Object System.Text.UTF8Encoding($true)
        $MetaJson    = $Utf8NoBom.GetString([EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($MetaPath))
        $Meta        = $MetaJson | ConvertFrom-Json

        if ($Meta -and $Meta.EdupIniPath -and [EdAtmoVrEdupNativeHelper]::FileExists($Meta.EdupIniPath)) {
            $RawBytes = [EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($Meta.EdupIniPath)
            $Bom      = ($RawBytes.Length -ge 3 -and $RawBytes[0] -eq 0xEF -and $RawBytes[1] -eq 0xBB -and $RawBytes[2] -eq 0xBF)
            $Enc      = if ($Bom) { $Utf8WithBom } else { $Utf8NoBom }
            $IniText  = if ($Bom) { $Utf8WithBom.GetString($RawBytes, 3, $RawBytes.Length - 3) } else { $Utf8NoBom.GetString($RawBytes) }

            $CurVal = Get-IniKeyValue -IniText $IniText -Section 'visual' -Key 'desktop_window'
            if ($CurVal -ieq 'game' -and -not [string]::IsNullOrWhiteSpace($Meta.PreviousDesktopWindow)) {
                $RestoredIni = Set-EdupIniKeySurgical -IniText $IniText -Section 'visual' -Key 'desktop_window' -Value $Meta.PreviousDesktopWindow
                [EdAtmoVrEdupNativeHelper]::WriteAllBytesLong($Meta.EdupIniPath, $Enc.GetBytes($RestoredIni))
                Write-Host "      [OK] $($Meta.EdupIniPath): restored desktop_window to '$($Meta.PreviousDesktopWindow)'." -ForegroundColor Green
            } else {
                Write-Host "      [OK] $($Meta.EdupIniPath): kept current user setting ('$CurVal') unchanged." -ForegroundColor Green
            }
        }
        Remove-Item -LiteralPath $MetaPath -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Host "      [WARNING] Failed to evaluate vr_edup_patch_meta.json: $($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host "      [OK] No recorded edup.ini modification found." -ForegroundColor Green
}

if ($RemoveBackup) {
    Remove-Item -LiteralPath $BackupDir -Recurse -Force
    Write-Host "      Backup directory '$script:BackupFolderName' was also removed (-RemoveBackup)." -ForegroundColor Yellow
} else {
    Write-Host "      Backup directory '$script:BackupFolderName' was kept for safety." -ForegroundColor DarkGray
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  Original ED Atmospheres state restored successfully!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

} catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
