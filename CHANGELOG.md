# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.1.0] - 2026-12-27 (`v5-edup-edhm`)

### Added
- **Unified 3-Mod Stack Support (`EDHM` + `ED Atmospheres EDHM` + `ED-UP`):** Automatic detection and two-stage compatibility workflow for **EDHM Odyssey (`v23.00`)** + **ED Atmospheres for EDHM Experimental (`2026.12.23.2`)** + **ED Unofficial Patch (`ED-UP`)**, while preserving 100% backwards compatibility with the existing 2-mod Standalone (`2026.12.23.1`) stack.
- **Clean-Room Delta Patch for `Atmospheres.ini` (`patches/EDHM/Atmospheres.ini.delta.json`):** SHA-256-guarded 167-hunk VR & Flat 2D delta patch targeting `Products/elite-dangerous-odyssey-64/EDHM-ini/3rdPartyMods/Atmospheres.ini` (`2026.12.23.2`), adapting VR Dual-Eye `IniParams` registers (`x88 -> x408`, `x79 -> x399`, `y79 -> y399`) to KillerTofu's `+320` `[CommandListEnterEDA]` / `[CommandListLeaveEDA]` register isolation so right-eye VR cloud history and terrain shadows never collide with EDHM cockpit HUD colors.
- **Round-Trip `EDHM_UI` v3 NTFS Directory Junction Workflow:**
  - *Stage 1 (Pre-Setup):* Records `EDHM_UI`'s NTFS junction targets (`EDHM-ini` and `ShaderFixes`) in `_Backup_ED_Atmospheres_EDHM_Original/edhm_junction_state.json`, copies all files into SHA-256-verified physical folders, and unlinks only the directory reparse points (keeping `%USERPROFILE%\EDHM_UI\...` untouched) so `ED Atmospheres EDHM Setup.exe` completes without *"Linked target needs manual review."*
  - *Stage 2 (Post-Setup):* Syncs the patched `3rdPartyMods\Atmospheres.ini` back into `EDHM_UI`'s `3rdPartyMods` folder and restores the original NTFS junctions (`mklink /J`, no Administrator/UAC elevation required) so live HUD theme switching via `EDHM_UI` + `F11` in-game reload remains 100% functional.
- **Surgical EDHM `d3dx.ini` `[System]` Configuration:** Applies and restores `hook=device`, `load_library_redirect=0`, and `allow_platform_update=1` surgically inside EDHM's `d3dx.ini` without fragile whole-file SHA-256 checks, preserving custom EDHM settings and restoring byte-for-byte on uninstall.
- **Non-Invasive Climate Helper Launcher (`Start-Climate-Helper.bat` / `src/Start-Climate-Helper.ps1`):** Auto-discovers the active EDHM or Standalone Climate Helper under `%LOCALAPPDATA%\ED Atmospheres*\<Hash>\Program` and starts `pythonw.exe` + `atmospheres_launcher.py` directly, bypassing `2026.12.23.2` `EDAtmospheres.exe`'s unmodified-`d3d11.dll` hash check when ED-UP is active while leaving `%LOCALAPPDATA%` binaries untouched.
- **Mode-Isolated Backup Directories:** Uses `_Backup_ED_Atmospheres_EDHM_Original` for EDHM installations while keeping `_Backup_ED_Atmospheres_Original` dedicated to Standalone `2026.12.23.1` installations.
- **`Setup.exe` Restore Preparation Option:** Added `-PrepareForAtmospheresRestore` (plus an optional interactive `[y/N]` prompt in `Undo-VR-EDUP-Patch.bat`) to temporarily materialize `EDHM_UI` junctions back into physical directories before running `ED Atmospheres EDHM Setup.exe -> Restore previous files`.
- **Simultaneous VR & Flat 2D Desktop Verification:** Verified and documented native dual compatibility for both VR Headset and Flat 2D Desktop gaming on the same installation without toggling or re-patching.

### Changed
- Upgraded internal patch engine identifier from `v4-edup` to `v5-edup-edhm`.
- Standardized all documentation, script comments, configuration headers, and console outputs across the repository to English.

### Removed
- Removed duplicate German documentation files (`README.de.md`, `docs/conflict-analysis.de.md`) in favor of a single authoritative English documentation set.

---

## [1.0.0] - 2026-12-26 (`v4-edup`)

### Added
- Initial public release of the clean-room delta patcher for **ED Atmospheres Standalone (`2026.12.23.1`)** + **ED Unofficial Patch (`ED-UP v0.25.2+`)** in VR:
  - Dual-eye stereoscopic VR rendering for volumetric clouds, atmospheric haze/fog, oceans, lightning, auroras, right-eye terrain shadows (`ResourceFogTerrainShadowR`), and per-eye temporal cloud history.
  - Head-decoupled 3D world-space exterior precipitation and canopy water beads (`CanopyRainV1\beads.hlsl`, `glass.hlsl`, `WeatherV1\camera-motion-ps.hlsl`) plus stereo camera-ray reconstruction across all 10 `VerticalCloudV1` haze shaders, compiled locally via Windows' `d3dcompiler_47.dll`.
  - Surgical 6-byte chained-proxy PE patch (`0x06FCFA`) in KillerTofu's 3DMigoto DLL (`d3d11_edhm.dll` / `d3d11.dll`), preserving `EDTerrainPublisher` shared-memory terrain sampling (`Local\EDAtmospheresTerrainV2-*`).
  - Unified `ID3D11Device` pointer identity (`hook=device`, `load_library_redirect=0`, `allow_platform_update=1`) enabling ED-UP's **NVIDIA DLAA / DLSS** and post-upscale crisp HUD/UI layer.
  - Automatic `edup.ini` configuration (`desktop_window = game`, `real_dll = d3d11_edhm.dll`) preserving a 16:9 desktop window with visible mouse cursor for 3DMigoto's `F2` overlay.

[1.1.0]: https://github.com/SairaiSekaihatsu/edup-with-edatmospheres-vr/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/SairaiSekaihatsu/edup-with-edatmospheres-vr/releases/tag/v1.0.0
