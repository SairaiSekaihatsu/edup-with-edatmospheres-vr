# ED Atmospheres + EDHM + ED Unofficial Patch (ED-UP) — Unified VR & Flat 2D Compatibility Patch (`v5-edup-edhm`)

This Windows compatibility and VR patch package enables **ED Atmospheres (by KillerTofu)**, **Elite Dangerous HUD Mod (`EDHM` / `EDHM_UI`)**, and **ED Unofficial Patch (`ED-UP`)** to run **simultaneously** in **Elite Dangerous: Odyssey** — seamlessly supporting **both VR Headset gaming and Flat 2D Desktop gaming** on the same installation without toggling or re-patching.

It automatically detects and supports **both** official ED Atmospheres releases:
- **3-Mod Stack (EDHM Experimental):** *EDHM Odyssey (`v23.00`)* + *ED Atmospheres for EDHM (`2026.12.23.2`)* + *ED-UP (`v0.25.2+`)*
- **2-Mod Stack (Standalone):** *ED Atmospheres Standalone (`2026.12.23.1`)* + *ED-UP (`v0.25.2+`)*

The package operates as a **pure clean-room delta patcher**: it redistributes **no** third-party binaries, DLLs, textures, or full mod shaders. Instead, it applies SHA-256-verified delta patches locally to your installed files and compiles the 13 DirectX 11 shaders locally on your PC using Windows' built-in `d3dcompiler_47.dll`, while keeping ED-UP completely unmodified and directly updateable via `ed-up-launcher.exe`.

---

## Key Features & Fixes

### 1. Simultaneous VR & Flat 2D Compatibility (Zero Toggling Needed)
- **Stereoscopic Dual-Eye VR Rendering:** Volumetric clouds, atmospheric haze/fog, oceans, lightning, auroras, and precipitation render synchronously across both VR eyes (including dedicated right-eye temporal cloud history buffers and right-eye terrain shadow buffers `ResourceFogTerrainShadowR`).
- **100% Native Flat-Screen 2D Operation:** When launching Elite Dangerous on a standard 2D monitor without VR, the dual-eye state machine stays natively on pass `0` (`$ed4_eye_index = 0`), symmetric 2D frustum rays remain mathematically identical, and ED-UP's flat-screen DLAA / DLSS / TAA, EDHM's custom HUD colors, and ED Atmospheres' `F2` menu all work natively.
- **Head-Decoupled 3D Exterior Precipitation & Canopy Rain:** Rain, snow, and canopy water beads stay anchored in 3D world space rather than tilting or rolling with VR head movements, while projecting accurately onto canopy glass in both 2D and VR.
- **Smooth Supercruise / Orbital Glide Transitions:** Supports dynamic sky-buffer resolutions (`W/8` up to `W`) plus a pre-cockpit fallback trigger (`[ShaderOverrideDiagBeforeCockpit]`).

### 2. Full EDHM (`v23.00`) + `EDHM_UI` Integration (`2026.12.23.2` Experimental Build)
- **Automated Round-Trip `EDHM_UI` NTFS Junction Resolution:** `EDHM_UI` v3 links `EDHM-ini` and `ShaderFixes` into the Odyssey directory as NTFS directory junctions (`%USERPROFILE%\EDHM_UI\ODYSS\EDHM\...`), causing `ED Atmospheres EDHM Setup.exe` to abort with *"Linked target needs manual review."*
  - **Stage 1** temporarily materializes `EDHM-ini` and `ShaderFixes` into verified physical directories (leaving your `EDHM_UI` profile folder untouched) so `ED Atmospheres EDHM Setup.exe` installs cleanly.
  - **Stage 2** syncs the VR-patched `3rdPartyMods\Atmospheres.ini` back into `EDHM_UI` and **restores the live NTFS junctions** (`mklink /J`, no Administrator/UAC rights required) so **live HUD theme changes in `EDHM_UI` + `F11` in-game reload continue working natively**.
- **`+320` `IniParams` Register Isolation (`x399` / `y399` / `x408`):** Adapts all VR Dual-Eye state registers to KillerTofu's `[CommandListEnterEDA]` / `[CommandListLeaveEDA]` register bank (`x397..w423`) so right-eye VR cloud history and terrain shadows never collide with EDHM's Shield Percentage (`x88`) or Targeting Panel Divider (`x79`/`y79`) HUD colors.
- **Non-Invasive Climate Helper Launcher (`Start-Climate-Helper.bat`):** Bypasses the strict unmodified-`d3d11.dll` SHA-256 gate in `2026.12.23.2`'s `EDAtmospheres.exe` wrapper when ED-UP is active by launching `pythonw.exe` + `atmospheres_launcher.py` directly without modifying any files under `%LOCALAPPDATA%`.

### 3. Seamless ED-UP Parallel Operation (DLAA/DLSS, Native On-Foot VR & F2 Menu)
- **True Chained-Proxy Mode for KillerTofu's 3DMigoto DLL:** Applies a surgical 6-byte patch in `DllMain` (`0x06FCFA`) so ED Atmospheres' renamed `d3d11_edhm.dll` no longer detours ED-UP's `d3d11.dll` exports backwards while preserving KillerTofu's `EDTerrainPublisher` shared-memory terrain sampler (`Local\EDAtmospheresTerrainV2-*`) 100% intact.
- **Unified `ID3D11Device` Identity for DLAA / DLSS:** Configures `hook=device`, `load_library_redirect=0`, and `allow_platform_update=1` (`FeatureLevel 12.0` / `0xC000`) in `d3dx.ini` (surgically in EDHM's `d3dx.ini` or via delta patch in Standalone `d3dx.ini`). This establishes the clean call chain `Elite -> ED-UP -> ED Atmospheres + EDHM (3DMigoto) -> System32\d3d11.dll` so ED-UP's **DLAA / DLSS** and sharp post-upscale **UI/HUD layer** engage without device-pointer mismatches.
- **16:9 Desktop Window & Usable F2 Menu:** Automatically sets `desktop_window = game` and `real_dll = d3d11_edhm.dll` in `edup.ini` so your desktop monitor retains a clean 16:9 view with a visible mouse cursor for 3DMigoto's `F2` settings overlay.

---

## Requirements

- **OS:** Windows 10 / 11 (64-bit)
- **Game:** *Elite Dangerous: Odyssey* (Steam, Epic Games, or Frontier Launcher)
- **Choose ONE of the two supported mod stacks:**
  - **Option A (3-Mod Stack — with EDHM):**
    1. *EDHM Odyssey `v23.00`* (installed via `EDHM_UI` v3 or standalone EDHM release)
    2. *ED Atmospheres for EDHM* version **`2026.12.23.2`** (`ED Atmospheres EDHM Setup.exe`)
    3. *ED Unofficial Patch (`ED-UP`)* (`ed-up-launcher.exe`, tested with `v0.25.2+`)
  - **Option B (2-Mod Stack — without EDHM):**
    1. *ED Atmospheres Standalone* version **`2026.12.23.1`** (`ED Atmospheres Setup.exe`)
    2. *ED Unofficial Patch (`ED-UP`)* (`ed-up-launcher.exe`, tested with `v0.25.2+`)

---

## Step-by-Step Installation

### Workflow A: EDHM (`v23.00`) + ED Atmospheres EDHM Experimental (`2026.12.23.2`) + ED-UP

> **Important Installation Order:** Always install **EDHM first**, run **`Apply-VR-EDUP-Patch.bat` (Stage 1)** to prepare `EDHM_UI`'s junctions, install **ED Atmospheres EDHM (`2026.12.23.2`) second**, install **ED-UP third**, and run **`Apply-VR-EDUP-Patch.bat` (Stage 2)** fourth.

1. **Start from a clean Odyssey folder & install EDHM (`v23.00`):**
   - If you previously installed Standalone *ED Atmospheres (`2026.12.23.1`)* or *ED-UP*, uninstall *ED-UP* via `ed-up-launcher.exe`, run `Undo-VR-EDUP-Patch.bat` (if patched), and restore Standalone *ED Atmospheres* using its own installer first.
   - Install **EDHM Odyssey `v23.00`** via **`EDHM_UI`** (apply your preferred HUD theme) and close `EDHM_UI`.
2. **Stage 1 — Prepare `EDHM_UI` NTFS Junctions:**
   - Double-click **`Apply-VR-EDUP-Patch.bat`**.
   - The script automatically detects your fresh EDHM installation, records the original `EDHM_UI` junction targets in `<Elite Dangerous>\_Backup_ED_Atmospheres_EDHM_Original\edhm_junction_state.json`, and temporarily converts `EDHM-ini` and `ShaderFixes` into verified physical folders (keeping `%USERPROFILE%\EDHM_UI\...` untouched).
3. **Install ED Atmospheres for EDHM (`2026.12.23.2`):**
   - Run **`ED Atmospheres EDHM Setup.exe`** and select `EliteDangerous64.exe` inside `Products\elite-dangerous-odyssey-64\`. Because the junctions were materialized in Stage 1, setup completes cleanly without the *"Linked target needs manual review"* error.
4. **Install ED Unofficial Patch (`ED-UP`):**
   - Run **`ed-up-launcher.exe`** and install ED-UP into the same game installation *(ED-UP automatically renames KillerTofu's `d3d11.dll` to `d3d11_edhm.dll`)*.
   - **Important:** Under *Settings → EDHM compatibility*, keep **(Experimental) Use tailored 2DMigoto d3d11_edhm.dll** **DISABLED**!
5. **Stage 2 — Apply VR + ED-UP Compatibility Patch & Restore `EDHM_UI` Junctions:**
   - Double-click **`Apply-VR-EDUP-Patch.bat`** a **second time**.
   - The script backs up all 29 original files into `_Backup_ED_Atmospheres_EDHM_Original` (SHA-256 verified), patches `d3d11_edhm.dll` into chained-proxy mode, applies `patches\EDHM\Atmospheres.ini.delta.json`, surgically enables `hook=device` in EDHM's `d3dx.ini`, compiles all 13 `.8000.bin` DXBC shaders locally, syncs `Atmospheres.ini` into `EDHM_UI`, **restores your live `EDHM_UI` NTFS junctions**, and configures `edup.ini`.

---

### Workflow B: Standalone ED Atmospheres (`2026.12.23.1`) + ED-UP (Without EDHM)

1. **Start from a clean Odyssey folder (if needed):**
   - If *ED-UP* is already installed without *ED Atmospheres*, open `ed-up-launcher.exe` and click **Uninstall** first.
2. **Install Standalone ED Atmospheres (`2026.12.23.1`):**
   - Run **`ED Atmospheres Setup.exe`** and point it to your Elite Dangerous / Odyssey folder.
3. **Install ED Unofficial Patch (`ED-UP`):**
   - Run **`ed-up-launcher.exe`** and install ED-UP *(keeping **Use tailored 2DMigoto d3d11_edhm.dll** **DISABLED**)*.
4. **Apply Compatibility Patch (Single Step):**
   - Double-click **`Apply-VR-EDUP-Patch.bat`**.
   - All 28 original files are backed up into `<Elite Dangerous>\_Backup_ED_Atmospheres_Original`, delta patches and local DXBC shader compilations are applied, and `edup.ini` is configured automatically.

---

## In-Game Controls, Climate Helper & Performance Tips

### Hotkeys & Tools
- **`F2` (on the desktop monitor):** Opens / minimizes the *ED Atmospheres* settings overlay in the 16:9 desktop window *(Elite Dangerous must be focused in the foreground for mouse clicks to register; `F3` hides/restores the corner indicator)*.
- **`F11` (EDHM Mode):** Reloads both *EDHM* HUD theme changes applied in `EDHM_UI` and 3DMigoto configuration live in-game.
- **`F8` (VR headset / Flat 2D with ED-UP):** Opens / closes the *ED-UP* settings menu.
- **`F7` (VR headset / Flat 2D with ED-UP):** Toggles *ED-UP* temporal anti-aliasing (DLAA / DLSS / TAA) live for instant comparison.
- **`Start-Climate-Helper.bat` (Optional Live Weather & Terrain Helper):**
  - In the `2026.12.23.2` EDHM build, KillerTofu's desktop shortcut (`EDAtmospheres.exe`) checks for an unmodified `d3d11.dll` hash and refuses to launch once ED-UP renames it to `d3d11_edhm.dll`.
  - Simply double-click **`Start-Climate-Helper.bat`** instead — it auto-detects your active EDHM or Standalone Climate Helper under `%LOCALAPPDATA%` and starts the official Python helper session cleanly without altering any `%LOCALAPPDATA%` binaries.

### VR Performance Tip (DLAA vs. DLSS Quality)
Rendering dual-eye volumetric clouds, snow, haze, and auroras at high VR headset resolutions is GPU-intensive:
- With ED-UP's `Anti-aliasing = DLSS` (`temporal_aa = dlss`, Transformer Preset K) and Elite's **HMD Image Quality = `1.0`**, ED-UP runs full native **1:1 DLAA** (maximum clarity; 36→72 Hz or 45→90 Hz motion reprojection / Virtual Desktop SSW works very smoothly on heavy weather planets).
- For **higher native VR frame rates without reprojection**, keep ED-UP set to `DLSS` + `UI quality = 100%` and lower Elite's **HMD Image Quality to `0.75` or `0.67`**. ED-UP automatically switches to **NVIDIA DLSS Upscaling (Preset K)** — cutting planetary & cloud pixel load by ~45–55% while rendering all cockpit HUDs, holo-panels, menus, and text at **100% native headset resolution** on top.

---

## Updating Mods & Uninstalling (`Undo`)

### Updating ED-UP (Works Directly at Any Time!)
Simply run `ed-up-launcher.exe` and install the update. ED-UP updates only its own files (`d3d11.dll`, `openvr_api.dll`, etc.) and leaves your patched `d3d11_edhm.dll`, `d3dx.ini`, `Atmospheres.ini`, compiled VR shaders, `EDHM_UI` junctions, and `edup.ini` untouched. **No re-patching is required.**

### Changing HUD Themes in `EDHM_UI` (Works Directly at Any Time!)
Open `EDHM_UI`, select or customize any HUD theme, and click **Apply Theme**. Because Stage 2 restored your live NTFS junctions while keeping `3rdPartyMods\Atmospheres.ini` inside `EDHM_UI`, your new HUD colors take effect immediately (press **`F11`** in-game if Elite Dangerous is already running).

### Updating or Removing ED Atmospheres / Completely Removing This Patch
1. If *ED-UP* is installed and you plan to run KillerTofu's `Setup.exe` (*Update* or *Restore previous files*), first open `ed-up-launcher.exe` and click **Uninstall** (renaming `d3d11_edhm.dll` back to `d3d11.dll`).
2. Double-click **`Undo-VR-EDUP-Patch.bat`**:
   - Automatically detects whether your installation uses **EDHM Mode** (`_Backup_ED_Atmospheres_EDHM_Original`) or **Standalone Mode** (`_Backup_ED_Atmospheres_Original`) and restores every original file with SHA-256 verification, including surgical restoration of EDHM's `d3dx.ini` `[System]` keys and `edup.ini`.
   - In **EDHM Mode**, `Undo-VR-EDUP-Patch.bat` also offers an optional `[y/N]` prompt to temporarily convert `EDHM-ini` and `ShaderFixes` back to physical folders if you intend to run `ED Atmospheres EDHM Setup.exe` → **Restore previous files** next.

```powershell
# Optional PowerShell CLI usage with an explicit game path:
powershell -NoProfile -ExecutionPolicy Bypass -File ".\src\Install-VR-EDUP-Patch.ps1" -GamePath "D:\SteamLibrary\steamapps\common\Elite Dangerous"

# Non-interactive restore + materialize junctions for 'ED Atmospheres EDHM Setup.exe -> Restore previous files':
powershell -NoProfile -ExecutionPolicy Bypass -File ".\src\Uninstall-VR-EDUP-Patch.ps1" -PrepareForAtmospheresRestore -NonInteractive

# Restore originals and delete the mode-specific backup directory:
powershell -NoProfile -ExecutionPolicy Bypass -File ".\src\Uninstall-VR-EDUP-Patch.ps1" -NonInteractive -RemoveBackup
```

---

## Repository Structure

- `Apply-VR-EDUP-Patch.bat` / `Undo-VR-EDUP-Patch.bat` — Windows 1-click install and restore launchers
- `Start-Climate-Helper.bat` — Windows 1-click non-invasive Climate Helper launcher (EDHM & Standalone)
- `src\Common-VrEdupHelper.ps1` — Shared helper module (C# P/Invoke `d3dcompiler_47.dll`, Win32 long-path & reparse-point I/O, Round-Trip `EDHM_UI` NTFS junction manager, SHA-256 verification, line-delta engine, 6-byte PE patcher, surgical INI editor)
- `src\Install-VR-EDUP-Patch.ps1` / `src\Uninstall-VR-EDUP-Patch.ps1` — Dual-mode install (Stage 1 + Stage 2 / Standalone) and restore workflows
- `src\Start-Climate-Helper.ps1` — Auto-detecting Climate Helper session starter
- `patches\EDHM\Atmospheres.ini.delta.json` — SHA-256-guarded clean-room VR & flat-compatible delta patch for *ED Atmospheres EDHM (`2026.12.23.2`)* (`+320` `IniParams` isolated)
- `patches\d3dx.ini.delta.json` — SHA-256-guarded clean-room delta patch for *ED Atmospheres Standalone (`2026.12.23.1`)*
- `patches\CanopyRainV1\*`, `patches\VerticalCloudV1\*`, `patches\WeatherV1\*` — Shared SHA-256-guarded clean-room delta patches for the 13 VR & flat-compatible HLSL shaders
- `docs\conflict-analysis.md` — Deep-dive technical analysis of all D3D11, VR/2D, ED-UP, and EDHM Experimental incompatibilities and fixes ([conflict-analysis.md](docs/conflict-analysis.md))
- `CHANGELOG.md` — Release history following Keep a Changelog & Semantic Versioning ([CHANGELOG.md](CHANGELOG.md))
- `LICENSE` — MIT License for this repository's scripts & delta specs plus third-party notices

---

## Credits, License & Disclaimer

- Licensed under the **MIT License** (see [LICENSE](LICENSE)). This repository does not redistribute any binaries, assets, shaders, textures, or original files from *Elite Dangerous*, *ED Atmospheres*, *EDHM* / *EDHM_UI*, or *ED Unofficial Patch (ED-UP)*.
- Special thanks to **KillerTofu** for *ED Atmospheres*, **psychicEgg** & **Fred89210** for *EDHM*, **Blue Mystic** for *EDHM_UI*, **characterecho-sean** for *ED Unofficial Patch (ED-UP)*, and the **3Dmigoto** contributors.
- Independent, unofficial community compatibility project — not affiliated with, endorsed by, or supported by *Frontier Developments plc*, *KillerTofu*, the *EDHM* / *EDHM_UI* authors, or the *ED-UP* authors. *Elite Dangerous* and *Elite Dangerous: Odyssey* are trademarks or registered trademarks of *Frontier Developments plc*.
