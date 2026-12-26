[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$GamePath = '',

    [Parameter(Mandatory = $false)]
    [ValidateSet('Auto', 'Edhm', 'Standalone')]
    [string]$Mode = 'Auto',

    [Parameter(Mandatory = $false)]
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common-VrEdupHelper.ps1')

$PackageRoot = Split-Path -Parent $PSScriptRoot

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  ED Atmospheres Climate Helper Launcher ($script:PatchVersion)" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

try {

$LocalAppData = ''
foreach ($Cand in @(
    $env:LOCALAPPDATA,
    [Environment]::GetFolderPath('LocalApplicationData'),
    $(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE 'AppData\Local' } else { '' })
)) {
    if (-not [string]::IsNullOrWhiteSpace($Cand) -and [EdAtmoVrEdupNativeHelperV5]::DirectoryExists($Cand)) {
        $LocalAppData = $Cand
        break
    }
}
if ([string]::IsNullOrWhiteSpace($LocalAppData)) {
    throw "Could not resolve %LOCALAPPDATA% directory."
}

function Find-ClimateHelperAppsUnderBase {
    param(
        [string]$BaseDir,
        [string]$FlavorTag
    )
    $Found = New-Object System.Collections.Generic.List[object]
    if (-not [EdAtmoVrEdupNativeHelperV5]::DirectoryExists($BaseDir)) {
        return $Found
    }

    $CandidateDirs = New-Object System.Collections.Generic.List[string]
    foreach ($DirectSub in @('Program', 'app')) {
        $Cand = Join-Path $BaseDir $DirectSub
        if ([EdAtmoVrEdupNativeHelperV5]::DirectoryExists($Cand)) {
            $CandidateDirs.Add($Cand)
        }
    }

    foreach ($Child in @(Get-ChildItem -LiteralPath $BaseDir -Directory -Force -ErrorAction SilentlyContinue)) {
        foreach ($Sub in @('Program', 'app')) {
            $Cand = Join-Path $Child.FullName $Sub
            if ([EdAtmoVrEdupNativeHelperV5]::DirectoryExists($Cand) -and -not ($CandidateDirs -contains $Cand)) {
                $CandidateDirs.Add($Cand)
            }
        }
    }

    foreach ($AppDir in $CandidateDirs) {
        $Pyw      = Join-Path $AppDir 'runtime\pythonw.exe'
        $Launcher = Join-Path $AppDir 'helper\atmospheres_launcher.py'
        $GameTxt  = Join-Path $AppDir 'helper\game.txt'
        if (-not [EdAtmoVrEdupNativeHelperV5]::FileExists($Pyw) -or
            -not [EdAtmoVrEdupNativeHelperV5]::FileExists($Launcher)) {
            continue
        }
        $TargetExe = ''
        if ([EdAtmoVrEdupNativeHelperV5]::FileExists($GameTxt)) {
            $Utf8 = New-Object System.Text.UTF8Encoding($false)
            $TargetExe = $Utf8.GetString([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($GameTxt)).Trim()
        }
        $Found.Add([PSCustomObject]@{
            Flavor     = $FlavorTag
            AppDir     = $AppDir
            PythonwExe = $Pyw
            LauncherPy = $Launcher
            HelperDir  = Join-Path $AppDir 'helper'
            GameExe    = $TargetExe
        })
    }

    return $Found
}

$EdhmBase = Join-Path $LocalAppData 'ED Atmospheres EDHM'
$StdBase  = Join-Path $LocalAppData 'ED Atmospheres'

$EdhmApps = @(Find-ClimateHelperAppsUnderBase -BaseDir $EdhmBase -FlavorTag 'Edhm')
$StdApps  = @(Find-ClimateHelperAppsUnderBase -BaseDir $StdBase -FlavorTag 'Standalone')

$TargetOdysseyDir = ''
try {
    $ResolvedRoot = Resolve-EliteInstallRoot -InputPath $GamePath -PackageRootDir $PackageRoot
    $TargetOdysseyDir = Join-Path $ResolvedRoot $script:OdysseyRel
} catch {}

function Resolve-HelperOdysseyDir {
    param([string]$RawGamePath)
    if ([string]::IsNullOrWhiteSpace($RawGamePath)) { return '' }
    $Clean = $RawGamePath.Trim().Trim('"').TrimEnd('\', '/')
    if ((Split-Path $Clean -Leaf) -ieq 'EliteDangerous64.exe') {
        return (Split-Path $Clean -Parent)
    }
    return $Clean
}

function Select-BestHelperApp {
    param(
        [object[]]$Candidates,
        [string]$PreferredOdysseyDir
    )
    if (-not $Candidates -or $Candidates.Count -eq 0) { return $null }
    if (-not [string]::IsNullOrWhiteSpace($PreferredOdysseyDir)) {
        foreach ($C in $Candidates) {
            if ((Resolve-HelperOdysseyDir -RawGamePath $C.GameExe) -ieq $PreferredOdysseyDir) { return $C }
        }
    }
    return $Candidates[0]
}

$BestEdhm = Select-BestHelperApp -Candidates $EdhmApps -PreferredOdysseyDir $TargetOdysseyDir
$BestStd  = Select-BestHelperApp -Candidates $StdApps -PreferredOdysseyDir $TargetOdysseyDir

$Selected = $null
$SelectedLabel = ''

if ($Mode -eq 'Edhm') {
    if (-not $BestEdhm) {
        throw "ED Atmospheres EDHM Climate Helper was not found under '$EdhmBase'. Please install ED Atmospheres EDHM (2026.12.23.2) first."
    }
    $Selected = $BestEdhm
    $SelectedLabel = 'ED Atmospheres EDHM (2026.12.23.2)'
} elseif ($Mode -eq 'Standalone') {
    if (-not $BestStd) {
        throw "Standalone ED Atmospheres Climate Helper was not found under '$StdBase'. Please install ED Atmospheres (2026.12.23.1) first."
    }
    $Selected = $BestStd
    $SelectedLabel = 'ED Atmospheres Standalone (2026.12.23.1)'
} else {
    if ($BestEdhm -and $BestStd) {
        $EdhmOdyssey = Resolve-HelperOdysseyDir -RawGamePath $BestEdhm.GameExe
        if ($EdhmOdyssey -and [EdAtmoVrEdupNativeHelperV5]::FileExists((Join-Path $EdhmOdyssey 'EDHM-ini\3rdPartyMods\Atmospheres.ini'))) {
            $Selected = $BestEdhm
            $SelectedLabel = 'ED Atmospheres EDHM (2026.12.23.2)'
        } else {
            $Selected = $BestStd
            $SelectedLabel = 'ED Atmospheres Standalone (2026.12.23.1)'
        }
    } elseif ($BestEdhm) {
        $Selected = $BestEdhm
        $SelectedLabel = 'ED Atmospheres EDHM (2026.12.23.2)'
    } elseif ($BestStd) {
        $Selected = $BestStd
        $SelectedLabel = 'ED Atmospheres Standalone (2026.12.23.1)'
    } else {
        throw ("Could not find an installed ED Atmospheres Climate Helper under:`n" +
               "  - $EdhmBase`n" +
               "  - $StdBase`n" +
               "Please install ED Atmospheres (Standalone or EDHM Experimental) first.")
    }
}

$OdoDir = Resolve-HelperOdysseyDir -RawGamePath $Selected.GameExe
if ($OdoDir -and [EdAtmoVrEdupNativeHelperV5]::DirectoryExists($OdoDir)) {
    $EdhmDllPath = Join-Path $OdoDir 'd3d11_edhm.dll'
    $D3d11Path   = Join-Path $OdoDir 'd3d11.dll'
    $ActiveDll   = if ([EdAtmoVrEdupNativeHelperV5]::FileExists($EdhmDllPath)) { $EdhmDllPath } else { $D3d11Path }
    if ([EdAtmoVrEdupNativeHelperV5]::FileExists($ActiveDll)) {
        $DllState = Test-KillerTofuDllState -DllBytes ([EdAtmoVrEdupNativeHelperV5]::ReadAllBytesLong($ActiveDll))
        if ($DllState.State -notin @('OriginalKillerTofu', 'PatchedKillerTofu')) {
            Write-Host "      [WARNING] '$(Split-Path $ActiveDll -Leaf)' does not match KillerTofu's EDTerrainPublisher DLL ($($DllState.State))." -ForegroundColor Yellow
            Write-Host "                Automatic shared-memory terrain sampling requires KillerTofu's 3DMigoto DLL." -ForegroundColor Yellow
        }
    }
}

Write-Host "      Detected build : $SelectedLabel" -ForegroundColor Green
Write-Host "      Helper path    : $($Selected.LauncherPy)"
if ($Selected.GameExe) {
    Write-Host "      Target game    : $($Selected.GameExe)"
}

if ($VerifyOnly) {
    Write-Host "      [OK] Verification passed (-VerifyOnly; helper process not spawned)." -ForegroundColor Green
    Write-Host "======================================================================" -ForegroundColor Cyan
    exit 0
}

$Arguments = "-B `"$($Selected.LauncherPy)`""
Start-Process -FilePath $Selected.PythonwExe -ArgumentList $Arguments -WorkingDirectory $Selected.HelperDir | Out-Null

Write-Host "      [OK] Climate Helper launched successfully (non-invasive direct Python session)." -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

} catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
