# Technical Conflict Analysis: ED Atmospheres (`2026.12.23.1` & `2026.12.23.2` EDHM), EDHM (`v23.00`), and ED Unofficial Patch (`ED-UP`)

This document details the root technical causes of the incompatibilities across **ED Atmospheres** (Standalone `2026.12.23.1` and EDHM Experimental `2026.12.23.2`), **Elite Dangerous HUD Mod (`EDHM v23.00` + `EDHM_UI` v3)**, and **ED Unofficial Patch (`ED-UP v0.25.2+`)**, and explains how the unified clean-room delta patch (`v5-edup-edhm`) resolves all of them for **both VR and Flat 2D Desktop gaming**.

---

## 1. Installer Order & Hash-Allowlist Conflicts (`ED Atmospheres Setup.exe` / `ED Atmospheres EDHM Setup.exe`)

- **Standalone Build (`2026.12.23.1`):** Before extracting, `ED Atmospheres Setup.exe` validates any existing `d3d11.dll` (`EFF3132E...`) and `d3dx.ini` (`32B69C21...`) inside `Products\elite-dangerous-odyssey-64\` against a hardcoded SHA-256 allowlist.
- **EDHM Experimental Build (`2026.12.23.2`):** `ED Atmospheres EDHM Setup.exe` (`Setup::CheckEDHM` and `Setup::Install`) verifies that:
  1. `d3d11.dll` matches the exact unmodified **EDHM Odyssey `v23.00`** 3DMigoto binary (`C229E1D93A751C58381A2AB424FB4F12D81772410BC33661EC8501806955DE3C`),
  2. `d3dx.ini` contains `include_recursive = EDHM-ini/3rdPartyMods`, `y333 = 2300`, `ini_params = 120`, and `override_directory = ShaderFixes`,
  3. Core EDHM profile files (`EDHM-ini/Startup-Profile.ini`, `Advanced.ini`, `SuitHud.ini`, `XML-Profile.ini`, `35aac.ini`, `DevMode/Dev.ini`, and `ShaderFixes/35aac13bbb1540de-ps.txt`) exist, and
  4. `EDHM-ini/3rdPartyMods/Atmospheres.ini` does not already exist.
- If *ED-UP* is installed beforehand (`d3d11.dll` belongs to ED-UP while the 3DMigoto DLL was moved to `d3d11_edhm.dll`), both ED Atmospheres installers abort safely.
- Conversely, when *ED Atmospheres* (or *EDHM* → *ED Atmospheres EDHM*) is installed **before** *ED-UP*, ED-UP's `probe.cpp` detects the `3dmigoto` signature inside KillerTofu's `d3d11.dll` (`EFF3132E...`), renames it to `d3d11_edhm.dll`, and sets `real_dll = d3d11_edhm.dll` in `edup.ini`.

---

## 2. `EDHM_UI` v3 NTFS Directory Junctions vs. `Setup::Inside` Reparse-Point Rejection

### Root Cause
To avoid Windows UAC / Administrator prompts inside `Program Files` and to centralize themes across multiple game launchers, **`EDHM_UI` v3** stores its active Odyssey files under `%USERPROFILE%\EDHM_UI\ODYSS\EDHM\EDHM-Ini\` and `...\ShaderFixes\` and links `EDHM-ini` and `ShaderFixes` into `Products\elite-dangerous-odyssey-64\` as **NTFS Directory Junctions** (`IO_REPARSE_TAG_MOUNT_POINT` / `FileAttributes.ReparsePoint`).

Inside `ED Atmospheres EDHM Setup.exe` (`2026.12.23.2`), `Setup::Inside` walks every ancestor directory component from the target file up to the Odyssey folder and calls `File.GetAttributes`. Whenever any path component has `FileAttributes.ReparsePoint` set (`EDHM-ini` or `ShaderFixes`), `Setup.exe` aborts during both `Install` and `Restore` with:
> *"Linked target needs manual review."*

Simply dissolving those junctions permanently into isolated physical folders has two major pitfalls:
1. **Cut/Move Data-Loss Trap:** Renaming an NTFS junction in place and *moving* (`Move-Item`) files out of it deletes the master files directly inside `%USERPROFILE%\EDHM_UI\ODYSS\EDHM\...`.
2. **Broken `EDHM_UI` Theme Updates:** If `Products\elite-dangerous-odyssey-64\EDHM-ini` remains a disconnected physical copy, all subsequent HUD theme/color edits applied in `EDHM_UI` are written to `%USERPROFILE%\EDHM_UI\ODYSS\EDHM\EDHM-Ini\` and no longer take effect in Elite Dangerous.

### Clean-Room Fix (Round-Trip Junction Lifecycle)
Neither 3DMigoto (`d3d11_edhm.dll`), ED-UP, Elite Dangerous, nor the Python Climate Helper checks for `ReparsePoint` at runtime, and `ED Atmospheres EDHM Setup.exe` installs only a single file inside those two folders (`EDHM-ini\3rdPartyMods\Atmospheres.ini`, inside the `3rdPartyMods` add-on directory that `EDHM_UI` preserves across theme changes):
1. **Stage 1 (`Convert-EdhmJunctionsToPhysical`):** Resolves and saves the exact junction target paths in `_Backup_ED_Atmospheres_EDHM_Original\edhm_junction_state.json`, copies all files into staging folders with SHA-256 verification, unlinks **only** the reparse points via Win32 `RemoveDirectoryW` (leaving `%USERPROFILE%\EDHM_UI\...` 100% untouched), and puts physical `EDHM-ini` and `ShaderFixes` directories in place for `Setup.exe`.
2. **Stage 2 (`Restore-EdhmJunctionsWithSyncedAddons`):** After patching `Atmospheres.ini`, copies `3rdPartyMods\Atmospheres.ini` into `<EDHM_UI_Target>\3rdPartyMods\Atmospheres.ini` (SHA-256 verified) and re-creates the original NTFS directory junctions via `mklink /J` (which requires no Administrator privileges on Windows). Live HUD theme changes in `EDHM_UI` + `F11` reloads remain 100% functional.

---

## 3. Why KillerTofu's `d3d11_edhm.dll` Must Not Be Replaced by `EDHM_2DMigoto`

In both `2026.12.23.1` and `2026.12.23.2`, KillerTofu ships the **exact same custom 3DMigoto 1.3.16 binary** (`EFF3132EBD70C2B860EFA7F07FE5131F3E6746C7D355EF6C42A3CDF38E943488`, PDB path `F:\ED Atmosphere\climate-lab\offscreen\3Dmigoto-1.3.16\x64\Release\d3d11.pdb`):
- It contains KillerTofu's C++ `EDTerrainPublisher` class, which publishes offscreen terrain readbacks via `CustomShaderEDTerrainPacket` into Windows shared memory (`Local\EDAtmospheresTerrainV2-<PID>`) for live planetary terrain sampling by `auto_terrain.py`.
- Replacing `d3d11_edhm.dll` with ED-UP's optional `Fenris159/EDHM_2DMigoto` (`E5DCDF58...`) or stock EDHM `v23.00`'s `d3d11.dll` (`C229E1D9...`) strips out `EDTerrainPublisher`.

---

## 4. Runtime Direct3D 11 Chaining, F2 Menu & DLAA/DLSS Conflicts Under ED-UP

### A. Inverted Hook Order in `DllMain` (`RVA 0x070880`)
When ED-UP loads `LoadLibraryW("...\\d3d11_edhm.dll")` at game startup, `DllMain` in `3Dmigoto-1.3.16` executes:

```asm
; RVA 0x0708EA (file offset 0x06FCEA):
48 8D 0D 0F 1B 1E 00   lea  rcx, [rip + "d3d11.dll"]
FF 15 29 AB 19 00      call qword ptr [KERNEL32!GetModuleHandleA]
48 3B D8               cmp  rbx, rax          ; rbx = hModule (d3d11_edhm.dll), rax = ED-UP (d3d11.dll)
0F 84 30 01 00 00      je   0x070A30          ; NOT taken because rbx != rax!
```

Because `GetModuleHandleA("d3d11.dll")` returns **ED-UP's** module handle (`!= hModule`), 3DMigoto assumes it was injected externally, installs inline detours onto **ED-UP's** exported `D3D11CreateDevice` / `D3D11CreateDeviceAndSwapChain` plus `Kernel32.dll!LoadLibraryExW`, and inverts the wrapper hierarchy so ED-UP attaches underneath 3DMigoto instead of above it.

### B. F2 Menu Blocked in VR by `visual.desktop_window = left_eye`
During `[Present]`, 3DMigoto draws the ED Atmospheres `F2` settings overlay (`CustomShaderFogPanel`, `draw = 4, 0`) onto the swapchain backbuffer. Because ED-UP defaults `visual.desktop_window` to `left_eye` in VR, ED-UP's draw hook discards swapchain backbuffer draws, overwrites the window with a portrait-aspect VR eye blit, and hides the Windows mouse cursor while focused.

### C. DLAA / DLSS Stand-Down Due to Split `ID3D11Device*` Identity
Without `hook=device` in `[System]` of `d3dx.ini` (which is absent in **both** Standalone ED Atmospheres' `d3dx.ini` and EDHM `v23.00`'s `d3dx.ini`), 3DMigoto returns its `HackerDevice*` wrapper from `D3D11CreateDevice` and `HackerContext::GetDevice`, while `ID3D11Texture2D::GetDevice` on submitted eye/frame textures returns the unwrapped `System32\d3d11.dll` `ID3D11Device*` pointer. ED-UP's `acceptPassDevice()` (`temporal_pass.cpp`) compares raw device pointers (`dev == g_passDevice`), rejects the mismatch on frame 1, and stands down DLAA/DLSS and the crisp UI layer for the entire session (`stood_down=1`).

---

## 5. EDHM `Atmospheres.ini` `+320` `IniParams` Isolation (`[CommandListEnterEDA]`) vs. VR Registers

In `2026.12.23.2`, KillerTofu separated ED Atmospheres out of `d3dx.ini` into `EDHM-ini/3rdPartyMods/Atmospheres.ini` (leaving EDHM's `d3dx.ini` at the root):
- Because EDHM uses 3DMigoto `IniParams` (`t120`) slots `77..103` for cockpit HUD colors (e.g., `x88` = Shield Percentage Red, `x79`/`y79` = Targeting Panel Divider Lines Red/Green), KillerTofu relocated ED Atmospheres' INI-side register assignments by **`+320`** (`x77..w103` → `x397..w423`).
- Immediately around every `draw` / `dispatch` in `[CustomShader...]`, `Atmospheres.ini` runs `pre run = CommandListEnterEDA` (saving EDHM's `x77..w103` into `$saved_*` and loading `x397..w423` into `x77..w103` for the compiled HLSL shaders) followed by `pre run = CommandListLeaveEDA` (restoring EDHM's `x77..w103`).
- In Standalone `d3dx.ini.delta.json`, three VR Dual-Eye hunks write `x88 = 1` (right-eye terrain shadow active flag) and `x79` / `y79` (right-eye temporal cloud phase & history validity). Writing `x88`, `x79`, `y79` directly in `Atmospheres.ini` would both **corrupt EDHM HUD colors** and **be overwritten by `CommandListEnterEDA`** before the cloud/haze shaders execute.
- **`patches\EDHM\Atmospheres.ini.delta.json` Solution:** Remaps those VR Dual-Eye assignments to **`x408`**, **`x399`**, and **`y399`** while keeping all 13 HLSL shader deltas 100% shared across both builds. Meanwhile, EDHM's `d3dx.ini` receives a surgical `[System]` key update (`hook=device`, `load_library_redirect=0`, `allow_platform_update=1`) so user/EDHM_UI customizations in `d3dx.ini` never fail whole-file SHA-256 checks.

---

## 6. `EDAtmospheres.exe` (`2026.12.23.2`) `d3d11.dll` SHA-256 Gate Under ED-UP

In `2026.12.23.2`, `%LOCALAPPDATA%\ED Atmospheres EDHM\app\EDAtmospheres.exe` (`Launcher::<.ctor>b__2`) runs an exact hash check on `Products\elite-dangerous-odyssey-64\d3d11.dll` (`== eff3132e...`) before spawning `runtime\pythonw.exe -B "helper\atmospheres_launcher.py"`. Once ED-UP occupies `d3d11.dll` (and `d3d11_edhm.dll` carries our 6-byte proxy patch), `EDAtmospheres.exe` blocks startup with *"EDHM or the add-on changed."*

**`Start-Climate-Helper.bat` Solution:** Auto-detects the active `%LOCALAPPDATA%\ED Atmospheres EDHM\app` (or standalone `%LOCALAPPDATA%\ED Atmospheres\app`) folder, verifies KillerTofu's DLL (`d3d11_edhm.dll` or `d3d11.dll`), and invokes `runtime\pythonw.exe -B "helper\atmospheres_launcher.py"` directly — leaving all `%LOCALAPPDATA%` executables untouched.

---

## 7. Simultaneous VR & Flat 2D Desktop Compatibility by Construction

All components of `v5-edup-edhm` operate transparently whether Elite Dangerous is launched in **OpenXR / SteamVR Headset mode** or **Flat 2D Desktop mode**:
1. **6-Byte PE Patch (`0x06FCFA`: `E9 DD 01 00 00 90`):** Jumps directly to `0x070ADC` (`call hook_dxgi` + `TlsAlloc`), which is identical to native `d3d11.dll` execution with `load_library_redirect=0` whether chained behind ED-UP (`d3d11_edhm.dll`) or loaded directly (`d3d11.dll`).
2. **Dual-Eye State Machine (`$ed4_eye_index`, `$ed4_eye_done_count`):** On a 2D monitor, Elite Dangerous renders a single main scene view per `[Present]`. `$ed4_eye_done_count` increments `0 → 1`, `CommandListBeginEye1Atmosphere` never triggers, `$ed4_eye_index` remains `0` throughout every frame, and all right-eye `*R` buffers stay dormant. In VR, the second eye pass transitions `$ed4_eye_index` `0 → 1`, isolating per-eye terrain shadows and temporal cloud history.
3. **13 HLSL Shaders:**
   - The 10 `VerticalCloudV1\*Haze*.hlsl` shaders reconstruct camera-space shadow rays from `worldRay` and camera basis `A[276..277]` (which reduces identically to symmetric `S[1]*ndc.x + S[2]*ndc.y + S[4]` when `S[4].x == 0` on a 2D monitor, while eliminating opposite-eye frustum shift in VR).
   - `CanopyRainV1\beads.hlsl` & `glass.hlsl` project 3D world gravity and ship velocity onto the canopy surface tangent plane via `ddx(v.p)` / `ddy(v.p)` screen-space derivatives (valid for any 2D or stereo projection).
   - `WeatherV1\camera-motion-ps.hlsl` decouples camera rotation blur from 3D world precipitation while preserving ship translation motion in both 2D and VR.
4. **`edup.ini` (`desktop_window = game`):** Only overrides ED-UP's VR desktop mirror mode; in Flat 2D mode, the game window already renders natively at full monitor resolution with optional flat-screen DLAA / DLSS via ED-UP.
