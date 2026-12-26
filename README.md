# ED Atmospheres (2026.12.23.1) VR + ED Unofficial Patch (ED-UP) — Compatibility Patch (`v4-edup`)

**Language / Sprache:** **English** | [Deutsch (`README.de.md`)](README.de.md)

This Windows compatibility and VR patch package enables **ED Atmospheres (2026.12.23.1 by KillerTofu)** and **ED Unofficial Patch (`ED-UP`)** to run simultaneously in **Elite Dangerous: Odyssey in VR** — including **NVIDIA DLAA / DLSS**, **native stereoscopic On-Foot VR**, and ED Atmospheres' **F2 configuration menu** on the desktop monitor.

It combines **all stereoscopic VR fixes for ED Atmospheres (v3)** with a non-invasive Direct3D 11 chaining & device-identity bridge for ED-UP. The package operates as a **pure clean-room delta patcher**: it redistributes **no** third-party binaries, DLLs, or full mod shaders. Instead, it applies SHA-256-verified delta patches locally to an existing installation of *ED Atmospheres 2026.12.23.1* and compiles the DirectX 11 shaders locally on your PC using Windows' built-in `d3dcompiler_47.dll`, while keeping ED-UP completely unmodified and directly updateable via `ed-up-launcher.exe`.

---

## Key Features & Fixes

### 1. Stereoscopic VR Fixes for ED Atmospheres (v3)
- **Dual-Eye Stereoscopic Rendering:** Volumetric clouds, atmospheric haze/fog, oceans, lightning, auroras, and precipitation render synchronously across both VR eyes (including separate per-eye temporal cloud history buffers).
- **Head-Decoupled 3D Exterior Precipitation & Canopy Rain:** Rain, snow, and canopy water beads stay anchored in 3D world space and no longer tilt or roll with VR head movements.
- **Right-Eye Terrain Shadows & Stereo Haze Projection:** Dedicated right-eye terrain shadow buffers (`ResourceFogTerrainShadowR`) and eye-independent camera-ray reconstruction across all 10 volumetric haze shaders eliminate asymmetric VR frustum offsets.
- **Smooth Supercruise / Orbital Glide Transitions:** Supports dynamic sky-buffer resolutions (`W/8` up to `W`) plus a pre-cockpit fallback trigger (`[ShaderOverrideDiagBeforeCockpit]`).

### 2. Seamless ED-UP Parallel Operation (Chaining, DLAA/DLSS, Native On-Foot VR & F2 Menu)
- **True Chained-Proxy Mode for KillerTofu's 3DMigoto DLL:** Applies a surgical 6-byte patch in `DllMain` (`0x06FCFA`) so ED Atmospheres' renamed `d3d11_edhm.dll` no longer misidentifies itself as an external injector and no longer detours ED-UP's `d3d11.dll` exports backwards.
- **Preserves `EDTerrainPublisher`:** Unlike ED-UP's generic `EDHM_2DMigoto` option, KillerTofu's custom 3DMigoto build — including its shared-memory publisher (`Local\EDAtmospheresTerrainV2-*` used by the Climate Helper for automatic terrain sampling) — stays 100% intact.
- **Unified `ID3D11Device` Identity for DLAA / DLSS:** Configures `hook=device`, `load_library_redirect=0`, and `allow_platform_update=1` (`FeatureLevel 12.0` / `0xC000`) in `d3dx.ini`. This establishes the clean call chain `Elite -> ED-UP -> ED Atmospheres (3DMigoto) -> System32\d3d11.dll` and unifies all D3D11 resource device pointers so ED-UP's **DLAA / DLSS** and sharp post-upscale **UI/HUD layer** engage without device-mismatch refusals.
- **16:9 Desktop Window & Usable F2 Menu:** Automatically sets `desktop_window = game` and `real_dll = d3d11_edhm.dll` in `edup.ini`. Your desktop monitor retains a clean 16:9 view for spectators and menu interaction, the Windows mouse cursor remains visible, and 3DMigoto's `F2` overlay is no longer discarded by ED-UP's VR eye-mirror blit.

---

## Requirements

- **OS:** Windows 10 / 11 (64-bit)
- **Game:** *Elite Dangerous: Odyssey* (Steam, Epic Games, or Frontier Launcher)
- **Mod 1:** *ED Atmospheres* version **`2026.12.23.1`** (`ED Atmospheres Setup.exe`)
- **Mod 2:** *ED Unofficial Patch (`ED-UP`)* (`ed-up-launcher.exe`, tested with `v0.25.2+`)

---

## Step-by-Step Installation

> **Important Installation Order:** Always install *ED Atmospheres* **first** and *ED-UP* **second**. (*ED Atmospheres Setup.exe* checks for unmodified Direct3D files and will refuse to install if ED-UP is already present, whereas ED-UP automatically detects 3DMigoto and renames its DLL to `d3d11_edhm.dll`.)

1. **Start from a clean Odyssey folder (if needed):**
   - If *ED-UP* is already installed **without** *ED Atmospheres*, open `ed-up-launcher.exe` and click **Uninstall** first.
2. **Install ED Atmospheres (`2026.12.23.1`):**
   - Run `ED Atmospheres Setup.exe` and point it to your Elite Dangerous / Odyssey folder.
   - *(Note: If you previously applied a standalone VR patch to ED Atmospheres, either keep its `_Backup_ED_Atmospheres_Original` folder in place or restore the original 2026.12.23.1 files first.)*
3. **Install ED Unofficial Patch (`ED-UP`):**
   - Run `ed-up-launcher.exe` and install ED-UP into the same game installation *(ED-UP automatically renames ED Atmospheres' `d3d11.dll` to `d3d11_edhm.dll`)*.
   - **Important:** In `ed-up-launcher.exe` under *Settings → EDHM compatibility*, keep **(Experimental) Use tailored 2DMigoto d3d11_edhm.dll** **DISABLED**!
4. **Apply this Compatibility Patch:**
   - Download or clone this repository to any folder on your PC *(or place it directly inside your `Elite Dangerous` folder)*.
   - Make sure Elite Dangerous is closed, then double-click **`Apply-VR-EDUP-Patch.bat`**.
   - The script automatically locates your Elite Dangerous installation via Steam / standard paths, backs up all 28 original ED Atmospheres files into `<Elite Dangerous>\_Backup_ED_Atmospheres_Original` (SHA-256 verified), applies all delta patches, compiles all 13 `.8000.bin` DXBC shaders locally, and updates `edup.ini`.

*(Tip: If you ever run `Apply-VR-EDUP-Patch.bat` before installing ED-UP, simply run `Apply-VR-EDUP-Patch.bat` once more after installing ED-UP so `edup.ini` is configured as well.)*

---

## In-Game Controls & VR Performance Tips

### Hotkeys
- **`F2` (on the desktop monitor):** Opens / minimizes the *ED Atmospheres* settings overlay in the 16:9 desktop window *(the Elite Dangerous window must be focused in the foreground for mouse clicks to register; `F3` hides/restores the small corner square)*.
- **`F8` (inside the VR headset):** Opens / closes the *ED-UP* in-headset settings menu.
- **`F7` (inside the VR headset):** Toggles *ED-UP* temporal anti-aliasing (DLAA / DLSS / TAA) on and off live for side-by-side comparison.
- **Climate Helper (optional):** You can launch `EDAtmospheres.exe` before or after starting Elite Dangerous as usual for live journal tracking and automatic terrain sampling.

### VR Performance Tip (DLAA vs. DLSS Quality)
Rendering dual-eye volumetric clouds, snow, haze, and auroras at high VR resolutions is GPU-intensive:
- With ED-UP's `Anti-aliasing = DLSS` (`temporal_aa = dlss`, Preset K) and Elite's **HMD Image Quality = `1.0`**, ED-UP runs full native **1:1 DLAA** (maximum anti-aliased clarity; on demanding planets, 36→72 Hz or 45→90 Hz motion reprojection / Virtual Desktop SSW works very smoothly).
- If you prefer **higher native frame rates without reprojection/SSW**, keep ED-UP set to `DLSS` + `UI quality = 100%` and lower Elite's **HMD Image Quality to `0.75` or `0.67`**. ED-UP will automatically switch from 1:1 DLAA to **NVIDIA DLSS Upscaling (Transformer Preset K)** — cutting planetary & volumetric cloud pixel load by ~45–55% while rendering all cockpit HUDs, holo-panels, menus, and text at full **100% native headset resolution** on top!

---

## Updating Mods & Uninstalling (`Undo`)

### Updating ED-UP (works directly at any time!)
Simply run `ed-up-launcher.exe` and install the update. ED-UP only updates its own files (`d3d11.dll`, `openvr_api.dll`, etc.) and leaves your patched `d3d11_edhm.dll`, `d3dx.ini`, compiled VR shaders, and `edup.ini` untouched. **No re-patching is required.**

### Updating ED Atmospheres (when a new version is released)
Because `ED Atmospheres Setup.exe` enforces strict SHA-256 checks on `d3d11.dll` and `d3dx.ini` before installing:
1. Open `ed-up-launcher.exe` and click **Uninstall** (renames `d3d11_edhm.dll` back to `d3d11.dll`).
2. Double-click **`Undo-VR-EDUP-Patch.bat`** (restores all 28 unmodified original ED Atmospheres files from `_Backup_ED_Atmospheres_Original` with SHA-256 verification).
3. Install the new `ED Atmospheres Setup.exe` version, reinstall ED-UP, and run **`Apply-VR-EDUP-Patch.bat`** *(note: delta patches verify exact `2026.12.23.1` SHA-256 checksums and will safely abort rather than corrupting files if a future ED Atmospheres release changes modified files)*.

### Completely Removing This Patch
Double-click **`Undo-VR-EDUP-Patch.bat`**. All backed-up original files from `<Elite Dangerous>\_Backup_ED_Atmospheres_Original` as well as your previous `desktop_window` setting in `edup.ini` are restored and verified via SHA-256.

```powershell
# Optional PowerShell usage with an explicit game path:
powershell -ExecutionPolicy Bypass -File ".\src\Install-VR-EDUP-Patch.ps1" -GamePath "D:\SteamLibrary\steamapps\common\Elite Dangerous"

# Restore originals and also delete the backup folder:
powershell -ExecutionPolicy Bypass -File ".\src\Uninstall-VR-EDUP-Patch.ps1" -RemoveBackup
```

---

## Repository Structure

- `Apply-VR-EDUP-Patch.bat` / `Undo-VR-EDUP-Patch.bat` — Windows 1-click launchers
- `src\Common-VrEdupHelper.ps1` — Shared helper module (C# P/Invoke `d3dcompiler_47.dll`, Win32 long-path I/O, SHA-256 verification, line-delta engine, 6-byte PE patcher, `edup.ini` surgical editor)
- `src\Install-VR-EDUP-Patch.ps1` / `src\Uninstall-VR-EDUP-Patch.ps1` — Install and restore workflows
- `patches\*.delta.json` — SHA-256-guarded clean-room delta patch definitions for `d3dx.ini` and the 13 VR-adapted HLSL shaders (contains only our own delta lines, zero third-party source code)
- `docs\conflict-analysis.md` / `docs\conflict-analysis.de.md` — In-depth technical analysis of the root conflicts, the 6-byte PE patch, and the `hook=device` DLAA fix ([English](docs/conflict-analysis.md) | [Deutsch](docs/conflict-analysis.de.md))
- `README.md` / `README.de.md` — Documentation ([English](README.md) | [Deutsch](README.de.md))
- `LICENSE` — MIT License for this repository's code plus third-party & trademark notices

---

## Credits, License & Disclaimer

- Licensed under the **MIT License** (see [LICENSE](LICENSE)). This repository does not redistribute any binaries, assets, shaders, or original files from *Elite Dangerous*, *ED Atmospheres*, or *ED Unofficial Patch (ED-UP)*.
- Special thanks to **KillerTofu** for *ED Atmospheres*, **characterecho-sean** for *ED Unofficial Patch (ED-UP)*, and the **3Dmigoto** contributors.
- Independent, unofficial community compatibility project — not affiliated with, endorsed by, or supported by *Frontier Developments plc*, *KillerTofu*, or the *ED-UP* authors. *Elite Dangerous* and *Elite Dangerous: Odyssey* are trademarks or registered trademarks of *Frontier Developments plc*.
