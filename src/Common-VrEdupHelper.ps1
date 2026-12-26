Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:PatchVersion = 'v4-edup'
$script:OdysseyRel = 'Products\elite-dangerous-odyssey-64'
$script:BackupFolderName = '_Backup_ED_Atmospheres_Original'
$script:MetaFileName = 'vr_edup_patch_meta.json'

# Known SHA-256 checksums (uppercase)
$script:EdAtmoOrigDllSha256   = 'EFF3132EBD70C2B860EFA7F07FE5131F3E6746C7D355EF6C42A3CDF38E943488'
$script:Edhm2dMigotoDllSha256 = 'E5DCDF58E381A3EC2CC4BE716BAF7C8079418D34EF6E01269332624A0025C100'

# Surgical 6-byte chained-proxy patch in KillerTofu's 3Dmigoto-1.3.16 (d3d11.dll / d3d11_edhm.dll):
# RVA 0x0708EA..0x0708FF (file offset 0x06FCEA..0x06FCFF) in DllMain:
#   48 8D 0D 0F 1B 1E 00   lea  rcx, [rip+"d3d11.dll"]
#   FF 15 29 AB 19 00      call qword ptr [GetModuleHandleA]
#   48 3B D8               cmp  rbx, rax
#   0F 84 30 01 00 00      je   0x070A30
# Replacement at file offset 0x06FCFA (RVA 0x0708FA):
#   E9 DD 01 00 00 90      jmp  0x070ADC ; nop  (jumps straight to hook_dxgi + TlsAlloc, skipping d3d11 & LoadLibraryExW detours)
$script:PeContextOffset   = 0x06FCEA
$script:PePatchOffset     = 0x06FCFA
$script:PeHookDxgiOffset  = 0x06FEDC
$script:PeContextBytes    = [byte[]](0x48, 0x8D, 0x0D, 0x0F, 0x1B, 0x1E, 0x00, 0xFF, 0x15, 0x29, 0xAB, 0x19, 0x00, 0x48, 0x3B, 0xD8)
$script:PeOrigBranchBytes = [byte[]](0x0F, 0x84, 0x30, 0x01, 0x00, 0x00)
$script:PeNewBranchBytes  = [byte[]](0xE9, 0xDD, 0x01, 0x00, 0x00, 0x90)
$script:PeHookDxgiBytes   = [byte[]](0xE8, 0xDF, 0xF7, 0xFF, 0xFF)

$script:HazeShaderNames = @(
    'HalfHaze',
    'ResolveHaze',
    'CurveHaze',
    'LocalHalf',
    'LocalResolveHaze',
    'LocalCurveHaze',
    'CineHalfHaze',
    'CineCurveHaze',
    'CineLocalHalf',
    'CineLocalCurveHaze'
)

if (-not ('EdAtmoVrEdupNativeHelper' -as [type])) {
    $HelperCSharp = @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;

public static class EdAtmoVrEdupNativeHelper
{
    [Guid("8BA5FB08-5195-40e2-AC58-0D989C3A0102"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ID3DBlob
    {
        [PreserveSig] IntPtr GetBufferPointer();
        [PreserveSig] IntPtr GetBufferSize();
    }

    [DllImport("d3dcompiler_47.dll", CharSet = CharSet.Unicode, CallingConvention = CallingConvention.StdCall)]
    private static extern int D3DCompileFromFile(
        [MarshalAs(UnmanagedType.LPWStr)] string pFileName,
        IntPtr pDefines,
        IntPtr pInclude,
        [MarshalAs(UnmanagedType.LPStr)] string pEntrypoint,
        [MarshalAs(UnmanagedType.LPStr)] string pTarget,
        uint Flags1,
        uint Flags2,
        out ID3DBlob ppCode,
        out ID3DBlob ppErrorMsgs
    );

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern uint GetFileAttributesW(string lpFileName);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateDirectoryW(string lpPathName, IntPtr lpSecurityAttributes);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CopyFileW(string lpExistingFileName, string lpNewFileName, bool bFailIfExists);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern SafeFileHandle CreateFileW(
        string lpFileName,
        uint dwDesiredAccess,
        uint dwShareMode,
        IntPtr lpSecurityAttributes,
        uint dwCreationDisposition,
        uint dwFlagsAndAttributes,
        IntPtr hTemplateFile
    );

    private const uint INVALID_FILE_ATTRIBUTES = 0xFFFFFFFFu;
    private const uint FILE_ATTRIBUTE_DIRECTORY = 0x10u;
    private const uint GENERIC_READ = 0x80000000u;
    private const uint GENERIC_WRITE = 0x40000000u;
    private const uint FILE_SHARE_READ = 0x00000001u;
    private const uint CREATE_ALWAYS = 2u;
    private const uint OPEN_EXISTING = 3u;
    private const uint FILE_ATTRIBUTE_NORMAL = 0x80u;

    public static string ToLongPath(string path)
    {
        if (string.IsNullOrEmpty(path)) return path;
        if (path.StartsWith(@"\\?\")) return path;
        string full = path.Length < 240 ? Path.GetFullPath(path) : path;
        if (full.StartsWith(@"\\"))
        {
            return @"\\?\UNC\" + full.Substring(2);
        }
        return @"\\?\" + full;
    }

    public static bool FileExists(string path)
    {
        uint attr = GetFileAttributesW(ToLongPath(path));
        return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY) == 0;
    }

    public static bool DirectoryExists(string path)
    {
        uint attr = GetFileAttributesW(ToLongPath(path));
        return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY) != 0;
    }

    public static void EnsureDirectory(string dirPath)
    {
        if (string.IsNullOrEmpty(dirPath)) return;
        string clean = dirPath.TrimEnd('\\', '/');
        if (clean.EndsWith(":")) return;
        if (DirectoryExists(clean)) return;
        int lastSep = clean.LastIndexOfAny(new char[] { '\\', '/' });
        if (lastSep > 2)
        {
            EnsureDirectory(clean.Substring(0, lastSep));
        }
        if (!DirectoryExists(clean))
        {
            if (!CreateDirectoryW(ToLongPath(clean), IntPtr.Zero))
            {
                int err = Marshal.GetLastWin32Error();
                if (err != 183)
                {
                    throw new Win32Exception(err, "Failed to create directory: " + clean);
                }
            }
        }
    }

    public static void CopyFileOverwrite(string src, string dst)
    {
        int lastSep = dst.LastIndexOfAny(new char[] { '\\', '/' });
        if (lastSep > 2) EnsureDirectory(dst.Substring(0, lastSep));
        if (!CopyFileW(ToLongPath(src), ToLongPath(dst), false))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Failed to copy '" + src + "' to '" + dst + "'");
        }
    }

    public static byte[] ReadAllBytesLong(string src)
    {
        using (SafeFileHandle h = CreateFileW(ToLongPath(src), GENERIC_READ, FILE_SHARE_READ, IntPtr.Zero, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero))
        {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error(), "Failed to read file: " + src);
            using (FileStream fs = new FileStream(h, FileAccess.Read))
            using (MemoryStream ms = new MemoryStream())
            {
                fs.CopyTo(ms);
                return ms.ToArray();
            }
        }
    }

    public static void WriteAllBytesLong(string dst, byte[] data)
    {
        int lastSep = dst.LastIndexOfAny(new char[] { '\\', '/' });
        if (lastSep > 2) EnsureDirectory(dst.Substring(0, lastSep));
        using (SafeFileHandle h = CreateFileW(ToLongPath(dst), GENERIC_WRITE, 0, IntPtr.Zero, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero))
        {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error(), "Failed to write file: " + dst);
            using (FileStream fs = new FileStream(h, FileAccess.Write))
            {
                fs.Write(data, 0, data.Length);
            }
        }
    }

    public static string ComputeSha256(string path)
    {
        using (SafeFileHandle h = CreateFileW(ToLongPath(path), GENERIC_READ, FILE_SHARE_READ, IntPtr.Zero, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero))
        {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error(), "Failed to read file: " + path);
            using (FileStream fs = new FileStream(h, FileAccess.Read))
            using (SHA256 sha = SHA256.Create())
            {
                byte[] hash = sha.ComputeHash(fs);
                StringBuilder sb = new StringBuilder(hash.Length * 2);
                foreach (byte b in hash) sb.Append(b.ToString("X2"));
                return sb.ToString();
            }
        }
    }

    public static string ComputeSha256Bytes(byte[] data)
    {
        using (SHA256 sha = SHA256.Create())
        {
            byte[] hash = sha.ComputeHash(data);
            StringBuilder sb = new StringBuilder(hash.Length * 2);
            foreach (byte b in hash) sb.Append(b.ToString("X2"));
            return sb.ToString();
        }
    }

    public static byte[] CompileHlslToDxbc(string hlslPath, string entryPoint, string targetProfile, uint flags1)
    {
        ID3DBlob codeBlob;
        ID3DBlob errBlob;
        string compilePath = hlslPath.Length >= 240 ? ToLongPath(hlslPath) : hlslPath;
        int hr = D3DCompileFromFile(compilePath, IntPtr.Zero, (IntPtr)1, entryPoint, targetProfile, flags1, 0u, out codeBlob, out errBlob);
        string errText = "";
        if (errBlob != null)
        {
            int errLen = (int)errBlob.GetBufferSize();
            if (errLen > 0)
            {
                byte[] errBytes = new byte[errLen];
                Marshal.Copy(errBlob.GetBufferPointer(), errBytes, 0, errLen);
                errText = Encoding.ASCII.GetString(errBytes).TrimEnd('\0').Trim();
            }
        }
        if (hr != 0 || codeBlob == null)
        {
            throw new InvalidOperationException(string.Format(
                "D3DCompileFromFile failed for '{0}' (HRESULT 0x{1:X8}): {2}",
                hlslPath, hr, errText));
        }
        int codeLen = (int)codeBlob.GetBufferSize();
        byte[] dxbc = new byte[codeLen];
        Marshal.Copy(codeBlob.GetBufferPointer(), dxbc, 0, codeLen);
        if (dxbc.Length < 32 || dxbc[0] != 0x44 || dxbc[1] != 0x58 || dxbc[2] != 0x42 || dxbc[3] != 0x43)
        {
            throw new InvalidOperationException("Compiled shader does not contain a valid DXBC header: " + hlslPath);
        }
        return dxbc;
    }

    public static byte[][] CompileBatchParallel(string[] hlslPaths, string[] entryPoints, string[] targetProfiles, uint flags1)
    {
        int n = hlslPaths.Length;
        byte[][] results = new byte[n][];
        ParallelOptions opts = new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, Math.Min(Environment.ProcessorCount, 8)) };
        Parallel.For(0, n, opts, i =>
        {
            results[i] = CompileHlslToDxbc(hlslPaths[i], entryPoints[i], targetProfiles[i], flags1);
        });
        return results;
    }
}
'@
    Add-Type -TypeDefinition $HelperCSharp -Language CSharp
}

function Assert-EliteNotRunning {
    $Proc = Get-Process -Name 'EliteDangerous64' -ErrorAction SilentlyContinue
    if ($Proc) {
        throw "EliteDangerous64.exe is currently running. Please close Elite Dangerous before applying or removing the patch."
    }
}

function Test-ByteSliceEquals {
    param(
        [byte[]]$Buffer,
        [int]$Offset,
        [byte[]]$Expected
    )
    if ($null -eq $Buffer -or ($Offset + $Expected.Length) -gt $Buffer.Length) {
        return $false
    }
    for ($i = 0; $i -lt $Expected.Length; $i++) {
        if ($Buffer[$Offset + $i] -ne $Expected[$i]) {
            return $false
        }
    }
    return $true
}

function Get-ManagedDeltaMappings {
    $List = @(
        @{
            RelPath  = "$script:OdysseyRel\d3dx.ini"
            DeltaRel = 'd3dx.ini.delta.json'
            Label    = "$script:OdysseyRel\d3dx.ini ($script:PatchVersion)"
        },
        @{
            RelPath  = "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.hlsl"
            DeltaRel = 'WeatherV1\camera-motion-ps.hlsl.delta.json'
            Label    = 'WeatherV1\camera-motion-ps.hlsl'
        },
        @{
            RelPath  = "$script:OdysseyRel\CanopyRainV1\beads.hlsl"
            DeltaRel = 'CanopyRainV1\beads.hlsl.delta.json'
            Label    = 'CanopyRainV1\beads.hlsl'
        },
        @{
            RelPath  = "$script:OdysseyRel\CanopyRainV1\glass.hlsl"
            DeltaRel = 'CanopyRainV1\glass.hlsl.delta.json'
            Label    = 'CanopyRainV1\glass.hlsl'
        }
    )
    foreach ($Hz in $script:HazeShaderNames) {
        $List += @{
            RelPath  = "$script:OdysseyRel\VerticalCloudV1\$Hz.hlsl"
            DeltaRel = "VerticalCloudV1\$Hz.hlsl.delta.json"
            Label    = "VerticalCloudV1\$Hz.hlsl"
        }
    }
    return $List
}

function Read-DeltaPatchSpec {
    param([string]$DeltaFilePath)
    if (-not [EdAtmoVrEdupNativeHelper]::FileExists($DeltaFilePath)) {
        throw "Delta patch file is missing from package: $DeltaFilePath"
    }
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $RawJson = $Utf8NoBom.GetString([EdAtmoVrEdupNativeHelper]::ReadAllBytesLong($DeltaFilePath))
    return ($RawJson | ConvertFrom-Json)
}

function Invoke-LineDeltaPatch {
    param(
        [byte[]]$OrigBytes,
        [PSCustomObject]$DeltaSpec,
        [string]$Label
    )
    $ActualOrigSha = [EdAtmoVrEdupNativeHelper]::ComputeSha256Bytes($OrigBytes)
    if ($ActualOrigSha -ne $DeltaSpec.OriginalSha256) {
        throw ("SHA-256 mismatch on original file for '$Label':`n" +
               "  Found   : $ActualOrigSha`n" +
               "  Expected: $($DeltaSpec.OriginalSha256) (ED Atmospheres 2026.12.23.1)")
    }

    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $OrigText = $Utf8NoBom.GetString($OrigBytes)
    $RegexMatches = [regex]::Matches($OrigText, "[^\n]*\n|[^\n]+")
    $OrigLines = New-Object System.Collections.Generic.List[string]($RegexMatches.Count)
    foreach ($M in $RegexMatches) {
        $OrigLines.Add($M.Value)
    }

    if ($OrigLines.Count -ne [int]$DeltaSpec.OriginalLineCount) {
        throw "Line count mismatch in '$Label' (found $($OrigLines.Count), expected $($DeltaSpec.OriginalLineCount))."
    }

    $InsertEol = if ($DeltaSpec.InsertEol -eq 'CRLF') { "`r`n" } else { "`n" }
    $OutSb = New-Object System.Text.StringBuilder($OrigText.Length + 32768)
    $Cursor = 0

    foreach ($Hunk in @($DeltaSpec.Hunks)) {
        $StartIdx = [int]$Hunk.StartIndex
        $DelCount = [int]$Hunk.DeleteCount
        if ($StartIdx -lt $Cursor -or ($StartIdx + $DelCount) -gt $OrigLines.Count) {
            throw "Invalid delta hunk range [$StartIdx..$($StartIdx + $DelCount)) in '$Label'."
        }

        for ($i = $Cursor; $i -lt $StartIdx; $i++) {
            [void]$OutSb.Append($OrigLines[$i])
        }

        $SliceSb = New-Object System.Text.StringBuilder
        for ($i = $StartIdx; $i -lt ($StartIdx + $DelCount); $i++) {
            [void]$SliceSb.Append($OrigLines[$i])
        }
        $SliceSha16 = [EdAtmoVrEdupNativeHelper]::ComputeSha256Bytes($Utf8NoBom.GetBytes($SliceSb.ToString())).Substring(0, 16)
        if ($SliceSha16 -ne $Hunk.OrigSliceGuard) {
            throw "Hunk guard check failed at line $StartIdx in '$Label' ($SliceSha16 != $($Hunk.OrigSliceGuard))."
        }

        if ($null -ne $Hunk.InsertLines) {
            foreach ($InsLine in @($Hunk.InsertLines)) {
                [void]$OutSb.Append([string]$InsLine)
                [void]$OutSb.Append($InsertEol)
            }
        }

        $Cursor = $StartIdx + $DelCount
    }

    for ($i = $Cursor; $i -lt $OrigLines.Count; $i++) {
        [void]$OutSb.Append($OrigLines[$i])
    }

    $OutBytes = $Utf8NoBom.GetBytes($OutSb.ToString())
    $ActualPatchedSha = [EdAtmoVrEdupNativeHelper]::ComputeSha256Bytes($OutBytes)
    if ($ActualPatchedSha -ne $DeltaSpec.PatchedSha256) {
        throw ("Internal SHA-256 verification failed after delta patch for '$Label':`n" +
               "  Generated: $ActualPatchedSha`n" +
               "  Expected : $($DeltaSpec.PatchedSha256)")
    }

    return ,$OutBytes
}

function Get-ManagedAtmosphereShaderFiles {
    $List = @(
        "$script:OdysseyRel\d3dx.ini",
        "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.hlsl",
        "$script:OdysseyRel\ModVersions\VersionSwitch\d5a870699d9c4453\WeatherV1\camera-motion-ps.ps_5_0.8000.bin",
        "$script:OdysseyRel\CanopyRainV1\beads.hlsl",
        "$script:OdysseyRel\CanopyRainV1\beads.cs_5_0.8000.bin",
        "$script:OdysseyRel\CanopyRainV1\glass.hlsl",
        "$script:OdysseyRel\CanopyRainV1\glass.ps_5_0.8000.bin"
    )
    foreach ($Hz in $script:HazeShaderNames) {
        $List += "$script:OdysseyRel\VerticalCloudV1\$Hz.hlsl"
        $List += "$script:OdysseyRel\VerticalCloudV1\$Hz.ps_5_0.8000.bin"
    }
    return $List
}

function Test-IsValidEliteInstallRoot {
    param([string]$Candidate)
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return $false }
    $ExePath = Join-Path $Candidate "$script:OdysseyRel\EliteDangerous64.exe"
    return [EdAtmoVrEdupNativeHelper]::FileExists($ExePath)
}

function Normalize-EliteCandidatePath {
    param([string]$RawPath)
    if ([string]::IsNullOrWhiteSpace($RawPath)) { return '' }
    $Norm = $RawPath.Trim().Trim('"').TrimEnd('\', '/')
    if ([string]::IsNullOrWhiteSpace($Norm)) { return '' }
    if ((Split-Path $Norm -Leaf) -ieq 'EliteDangerous64.exe') {
        $Norm = Split-Path $Norm -Parent
    }
    if ((Split-Path $Norm -Leaf) -ieq 'elite-dangerous-odyssey-64') {
        $Norm = Split-Path $Norm -Parent
    }
    if ((Split-Path $Norm -Leaf) -ieq 'Products') {
        $Norm = Split-Path $Norm -Parent
    }
    return $Norm.TrimEnd('\', '/')
}

function Add-UniqueValidGameRoot {
    param(
        [System.Collections.Generic.List[string]]$List,
        [string]$Candidate
    )
    $Norm = Normalize-EliteCandidatePath -RawPath $Candidate
    if ([string]::IsNullOrWhiteSpace($Norm)) { return }
    if (-not (Test-IsValidEliteInstallRoot -Candidate $Norm)) { return }
    foreach ($Existing in $List) {
        if ($Existing -ieq $Norm) { return }
    }
    $List.Add($Norm)
}

function Resolve-EliteInstallRoot {
    param(
        [string]$InputPath,
        [string]$PackageRootDir,
        [switch]$ForUninstall
    )

    # 1. Explicit -GamePath argument
    if (-not [string]::IsNullOrWhiteSpace($InputPath)) {
        $Candidate = Normalize-EliteCandidatePath -RawPath $InputPath
        if (-not [EdAtmoVrEdupNativeHelper]::DirectoryExists($Candidate)) {
            throw "The specified GamePath does not exist: $Candidate"
        }
        if (-not (Test-IsValidEliteInstallRoot -Candidate $Candidate)) {
            throw "Could not find '$script:OdysseyRel\EliteDangerous64.exe' under '$Candidate'. Please specify your 'Elite Dangerous' root folder."
        }
        if ($ForUninstall) {
            return $Candidate
        }
        if ([EdAtmoVrEdupNativeHelper]::FileExists((Join-Path $Candidate "$script:OdysseyRel\d3dx.ini"))) {
            return $Candidate
        }
        throw "Found Elite Dangerous at '$Candidate', but '$script:OdysseyRel\d3dx.ini' is missing. Please install ED Atmospheres (2026.12.23.1) first."
    }

    # 2. Check if the patch folder itself was placed directly inside the Elite Dangerous directory
    #    (Requires EliteDangerous64.exe so stray 'Products\...\d3dx.ini' folders are never mistaken for the game!)
    foreach ($LocalCand in @($PackageRootDir, (Split-Path $PackageRootDir -Parent))) {
        $NormLocal = Normalize-EliteCandidatePath -RawPath $LocalCand
        if (-not [string]::IsNullOrWhiteSpace($NormLocal) -and (Test-IsValidEliteInstallRoot -Candidate $NormLocal)) {
            if ($ForUninstall) {
                if ([EdAtmoVrEdupNativeHelper]::DirectoryExists((Join-Path $NormLocal $script:BackupFolderName))) {
                    return $NormLocal
                }
            } else {
                if ([EdAtmoVrEdupNativeHelper]::FileExists((Join-Path $NormLocal "$script:OdysseyRel\d3dx.ini"))) {
                    return $NormLocal
                }
            }
        }
    }

    # 3. Automatic discovery across Steam Registry + libraryfolders.vdf, Frontier Launcher, Epic Games, and all drives
    $AllValidGames = New-Object System.Collections.Generic.List[string]

    $SteamPaths = @()
    foreach ($RegKey in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            if (Test-Path $RegKey) {
                $Props = Get-ItemProperty -Path $RegKey -ErrorAction SilentlyContinue
                if ($Props -and $Props.PSObject.Properties['SteamPath'] -and $Props.SteamPath) {
                    $SteamPaths += ($Props.SteamPath -replace '/', '\')
                }
                if ($Props -and $Props.PSObject.Properties['InstallPath'] -and $Props.InstallPath) {
                    $SteamPaths += ($Props.InstallPath -replace '/', '\')
                }
            }
        } catch {}
    }
    foreach ($Sp in ($SteamPaths | Select-Object -Unique)) {
        Add-UniqueValidGameRoot -List $AllValidGames -Candidate (Join-Path $Sp 'steamapps\common\Elite Dangerous')
        $Vdf = Join-Path $Sp 'steamapps\libraryfolders.vdf'
        if ([EdAtmoVrEdupNativeHelper]::FileExists($Vdf)) {
            try {
                foreach ($Line in [System.IO.File]::ReadAllLines($Vdf)) {
                    if ($Line -match '"path"\s+"([^"]+)"') {
                        $LibPath = $Matches[1] -replace '\\\\', '\'
                        Add-UniqueValidGameRoot -List $AllValidGames -Candidate (Join-Path $LibPath 'steamapps\common\Elite Dangerous')
                    }
                }
            } catch {}
        }
    }

    # Standalone Frontier Launcher default %LOCALAPPDATA%\Frontier_Developments
    foreach ($CandApp in @(
        $env:LOCALAPPDATA,
        [Environment]::GetFolderPath('LocalApplicationData'),
        $(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE 'AppData\Local' } else { '' })
    )) {
        if (-not [string]::IsNullOrWhiteSpace($CandApp)) {
            Add-UniqueValidGameRoot -List $AllValidGames -Candidate (Join-Path $CandApp 'Frontier_Developments')
        }
    }

    $RelCandidates = @(
        'SteamLibrary\steamapps\common\Elite Dangerous',
        'Program Files (x86)\Steam\steamapps\common\Elite Dangerous',
        'Program Files\Steam\steamapps\common\Elite Dangerous',
        'Steam\steamapps\common\Elite Dangerous',
        'Games\Steam\steamapps\common\Elite Dangerous',
        'Games\SteamLibrary\steamapps\common\Elite Dangerous',
        'Program Files\Epic Games\EliteDangerous',
        'Epic Games\EliteDangerous',
        'Games\Epic Games\EliteDangerous',
        'Program Files (x86)\Frontier\EDLaunch',
        'Frontier\EDLaunch'
    )
    $Drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Za-z]:\\$' }
    foreach ($Drive in $Drives) {
        foreach ($Rel in $RelCandidates) {
            Add-UniqueValidGameRoot -List $AllValidGames -Candidate (Join-Path $Drive.Root $Rel)
        }
    }

    $MatchingGames = New-Object System.Collections.Generic.List[string]
    foreach ($GameRoot in $AllValidGames) {
        if ($ForUninstall) {
            if ([EdAtmoVrEdupNativeHelper]::DirectoryExists((Join-Path $GameRoot $script:BackupFolderName))) {
                $MatchingGames.Add($GameRoot)
            }
        } else {
            if ([EdAtmoVrEdupNativeHelper]::FileExists((Join-Path $GameRoot "$script:OdysseyRel\d3dx.ini"))) {
                $MatchingGames.Add($GameRoot)
            }
        }
    }

    if ($MatchingGames.Count -eq 1) {
        return $MatchingGames[0]
    }
    if ($MatchingGames.Count -gt 1) {
        $ListStr = ($MatchingGames -join "`n  - ")
        throw "Multiple modded Elite Dangerous installations found:`n  - $ListStr`nPlease specify -GamePath `"<Path>`" explicitly."
    }

    if (-not $ForUninstall -and $AllValidGames.Count -eq 1) {
        throw "Found Elite Dangerous at '$($AllValidGames[0])', but ED Atmospheres (2026.12.23.1) is not installed there yet ('$script:OdysseyRel\d3dx.ini' is missing). Please install ED Atmospheres first!"
    }

    if ($ForUninstall) {
        throw "No Elite Dangerous installation with backup folder '$script:BackupFolderName' was found. Please pass -GamePath `"C:\Path\to\Elite Dangerous`"."
    }
    throw "Could not automatically locate Elite Dangerous (with ED Atmospheres installed). Please install ED Atmospheres 2026.12.23.1 first or pass -GamePath `"C:\Path\to\Elite Dangerous`"."
}

function ConvertTo-EdupSourceSlug {
    param([string]$SourceName)
    if ([string]::IsNullOrWhiteSpace($SourceName)) { return '' }
    $Sb = New-Object System.Text.StringBuilder
    foreach ($Ch in $SourceName.ToCharArray()) {
        if ([char]::IsLetterOrDigit($Ch)) {
            [void]$Sb.Append([char]::ToLowerInvariant($Ch))
        } elseif ($Sb.Length -gt 0 -and $Sb[$Sb.Length - 1] -ne '-') {
            [void]$Sb.Append('-')
        }
    }
    return $Sb.ToString().TrimEnd('-')
}

function Resolve-EdupMirrorDirectory {
    param([string]$OdysseyDir)

    $LocalAppData = ''
    foreach ($CandApp in @(
        $env:LOCALAPPDATA,
        [Environment]::GetFolderPath('LocalApplicationData'),
        $(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE 'AppData\Local' } else { '' })
    )) {
        if (-not [string]::IsNullOrWhiteSpace($CandApp) -and [EdAtmoVrEdupNativeHelper]::DirectoryExists($CandApp)) {
            $LocalAppData = $CandApp
            break
        }
    }
    if ([string]::IsNullOrWhiteSpace($LocalAppData)) { return $null }

    $Leaf = Split-Path $OdysseyDir -Leaf
    $LowerOdyssey = $OdysseyDir.ToLowerInvariant()

    $InferredSource = ''
    if ($LowerOdyssey.Contains('\steamapps\')) {
        $InferredSource = 'Steam'
    } elseif ($LowerOdyssey.Contains('\epic games\')) {
        $InferredSource = 'Epic'
    } elseif ($LowerOdyssey.Contains('frontier_developments\products')) {
        $InferredSource = 'Frontier launcher'
    }

    foreach ($AppFolder in @('EDUP', 'EDVR')) {
        $Root = Join-Path $LocalAppData $AppFolder
        if (-not [EdAtmoVrEdupNativeHelper]::DirectoryExists($Root)) { continue }

        # 1. Check local state.ini in game directory if present
        foreach ($SubState in @('edup_install\state.ini', 'edvr_install\state.ini')) {
            $StatePath = Join-Path $OdysseyDir $SubState
            if ([EdAtmoVrEdupNativeHelper]::FileExists($StatePath)) {
                foreach ($Line in [System.IO.File]::ReadAllLines($StatePath)) {
                    if ($Line -match '^\s*store_source\s*=\s*(.+?)\s*$') {
                        $Slug = ConvertTo-EdupSourceSlug -SourceName $Matches[1]
                        if ($Slug) {
                            $Exact = Join-Path $Root "$Leaf-$Slug"
                            if ([EdAtmoVrEdupNativeHelper]::DirectoryExists($Exact)) { return $Exact }
                        }
                    }
                }
            }
        }

        # 2. Store source inferred from install path (Steam / Epic / Frontier)
        if ($InferredSource) {
            $Slug = ConvertTo-EdupSourceSlug -SourceName $InferredSource
            $Hinted = Join-Path $Root "$Leaf-$Slug"
            if ([EdAtmoVrEdupNativeHelper]::DirectoryExists($Hinted)) {
                return $Hinted
            }
        }

        # 3. Single unambiguous mirror directory elite-dangerous-odyssey-64-*
        $Candidates = @(Get-ChildItem -Path $Root -Directory -Filter "$Leaf-*" -ErrorAction SilentlyContinue)
        if ($Candidates.Count -eq 1) {
            return $Candidates[0].FullName
        }
    }

    return $null
}

function Get-IniKeyValue {
    param(
        [string]$IniText,
        [string]$Section,
        [string]$Key
    )
    $CurrentSection = ''
    foreach ($RawLine in ($IniText -split "\r?\n")) {
        $Trimmed = $RawLine.Trim()
        if ($Trimmed.StartsWith('#') -or $Trimmed.StartsWith(';') -or $Trimmed.Length -eq 0) {
            continue
        }
        if ($Trimmed -match '^\[([^\]]+)\]') {
            $CurrentSection = $Matches[1].Trim()
            continue
        }
        if ($CurrentSection -ieq $Section -and $Trimmed -match '^([A-Za-z0-9_.-]+)\s*=\s*(.*)$') {
            if ($Matches[1] -ieq $Key) {
                return $Matches[2].Trim()
            }
        }
    }
    return $null
}

function Set-EdupIniKeySurgical {
    param(
        [string]$IniText,
        [string]$Section,
        [string]$Key,
        [string]$Value
    )
    $Eol = if ($IniText.Contains("`r`n")) { "`r`n" } else { "`n" }
    $HasTrailingNewline = $IniText.EndsWith("`n")
    $Lines = [System.Collections.Generic.List[string]]($IniText -split "\r?\n")
    if ($HasTrailingNewline -and $Lines.Count -gt 0 -and $Lines[$Lines.Count - 1] -eq '') {
        $Lines.RemoveAt($Lines.Count - 1)
    }

    $SecStart = -1
    $SecEnd = $Lines.Count
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Trimmed = $Lines[$i].Trim()
        if (-not $Trimmed.StartsWith('#') -and -not $Trimmed.StartsWith(';') -and $Trimmed -match '^\[([^\]]+)\]') {
            if ($SecStart -lt 0) {
                if ($Matches[1].Trim() -ieq $Section) {
                    $SecStart = $i
                }
            } else {
                $SecEnd = $i
                break
            }
        }
    }

    $EscKey = [regex]::Escape($Key)
    if ($SecStart -ge 0) {
        # 1. Update active entry in section
        for ($i = $SecStart + 1; $i -lt $SecEnd; $i++) {
            if ($Lines[$i] -match "^(\s*)$EscKey(\s*=\s*)(.*)$") {
                $Lines[$i] = "$($Matches[1])$Key = $Value"
                $Joined = [string]::Join($Eol, $Lines)
                return $(if ($HasTrailingNewline) { $Joined + $Eol } else { $Joined })
            }
        }
        # 2. If a commented-out "#key = ..." placeholder exists, insert right below it
        for ($i = $SecStart + 1; $i -lt $SecEnd; $i++) {
            if ($Lines[$i] -match "^\s*#\s*$EscKey\s*=") {
                $Lines.Insert($i + 1, "$Key = $Value")
                $Joined = [string]::Join($Eol, $Lines)
                return $(if ($HasTrailingNewline) { $Joined + $Eol } else { $Joined })
            }
        }
        # 3. Append at the end of the section
        $InsertAt = $SecEnd
        while ($InsertAt -gt ($SecStart + 1) -and [string]::IsNullOrWhiteSpace($Lines[$InsertAt - 1])) {
            $InsertAt--
        }
        $Lines.Insert($InsertAt, "$Key = $Value")
    } else {
        if ($Lines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($Lines[$Lines.Count - 1])) {
            $Lines.Add('')
        }
        $Lines.Add("[$Section]")
        $Lines.Add("$Key = $Value")
    }

    $Result = [string]::Join($Eol, $Lines)
    if ($HasTrailingNewline -or -not $Result.EndsWith($Eol)) {
        $Result += $Eol
    }
    return $Result
}

function Test-KillerTofuDllState {
    param([byte[]]$DllBytes)

    $Sha = [EdAtmoVrEdupNativeHelper]::ComputeSha256Bytes($DllBytes)
    if ($Sha -eq $script:Edhm2dMigotoDllSha256) {
        return [PSCustomObject]@{
            State  = 'Edhm2dMigoto'
            Sha256 = $Sha
        }
    }

    $HasContext = (Test-ByteSliceEquals -Buffer $DllBytes -Offset $script:PeContextOffset -Expected $script:PeContextBytes) -and
                  (Test-ByteSliceEquals -Buffer $DllBytes -Offset $script:PeHookDxgiOffset -Expected $script:PeHookDxgiBytes)

    if ($Sha -eq $script:EdAtmoOrigDllSha256 -and $HasContext -and
        (Test-ByteSliceEquals -Buffer $DllBytes -Offset $script:PePatchOffset -Expected $script:PeOrigBranchBytes)) {
        return [PSCustomObject]@{
            State  = 'OriginalKillerTofu'
            Sha256 = $Sha
        }
    }

    if ($HasContext -and (Test-ByteSliceEquals -Buffer $DllBytes -Offset $script:PePatchOffset -Expected $script:PeNewBranchBytes)) {
        # Cross-check: reverting the 6 patched bytes must produce the exact original SHA-256!
        $VerifyCopy = [byte[]]$DllBytes.Clone()
        [Array]::Copy($script:PeOrigBranchBytes, 0, $VerifyCopy, $script:PePatchOffset, $script:PeOrigBranchBytes.Length)
        $RevertedSha = [EdAtmoVrEdupNativeHelper]::ComputeSha256Bytes($VerifyCopy)
        if ($RevertedSha -eq $script:EdAtmoOrigDllSha256) {
            return [PSCustomObject]@{
                State  = 'PatchedKillerTofu'
                Sha256 = $Sha
            }
        }
    }

    return [PSCustomObject]@{
        State  = 'OtherDll'
        Sha256 = $Sha
    }
}

function ConvertTo-PatchedKillerTofuDllBytes {
    param([byte[]]$OrigBytes)

    $Info = Test-KillerTofuDllState -DllBytes $OrigBytes
    if ($Info.State -eq 'PatchedKillerTofu') {
        return ,$OrigBytes
    }
    if ($Info.State -ne 'OriginalKillerTofu') {
        throw "Unexpected DLL state during patching ($($Info.State), SHA-256: $($Info.Sha256)). Expected ED Atmospheres 2026.12.23.1 ($script:EdAtmoOrigDllSha256)."
    }

    $Patched = [byte[]]$OrigBytes.Clone()
    [Array]::Copy($script:PeNewBranchBytes, 0, $Patched, $script:PePatchOffset, $script:PeNewBranchBytes.Length)

    $PostInfo = Test-KillerTofuDllState -DllBytes $Patched
    if ($PostInfo.State -ne 'PatchedKillerTofu') {
        throw "Internal self-check failed for the 6-byte chained-proxy patch."
    }
    return ,$Patched
}
