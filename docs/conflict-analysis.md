# Technical Conflict Analysis: ED Atmospheres (2026.12.23.1) & ED Unofficial Patch (ED-UP)

**Language / Sprache:** **English** | [Deutsch (`conflict-analysis.de.md`)](conflict-analysis.de.md)

This document explains the root technical causes of the incompatibilities between **ED Atmospheres (2026.12.23.1)** (+ VR Patch v3) and **ED Unofficial Patch (`ED-UP` v0.25.2+)** as well as how the non-invasive fix (`v4-edup`) resolves each of them.

---

## 1. Installer Conflict When Installed in Reverse Order (`ED Atmospheres Setup.exe`)

- Before extracting, `ED Atmospheres Setup.exe` validates any existing `d3d11.dll` and `d3dx.ini` inside `Products\elite-dangerous-odyssey-64\` against a hardcoded SHA-256 allowlist:
  - `d3d11.dll`: `EFF3132EBD70C2B860EFA7F07FE5131F3E6746C7D355EF6C42A3CDF38E943488`
  - `d3dx.ini`: `32B69C2159D628E8A38ECB04330E5E3AD8565E59C264BC901DB80940FACFB074`
- If ED-UP is already installed (`d3d11.dll` belongs to ED-UP) or `d3dx.ini` has been modified, the installer aborts with: *"There is a different Direct3D mod or configuration here. Back it up and remove it with its own tool before installing."*
- Conversely, when *ED Atmospheres* is installed first and *ED-UP* second, ED-UP's `probe.cpp` detects the `3dmigoto` signature inside `d3d11.dll`, classifies it generically as `"EDHM"`, renames it to `d3d11_edhm.dll`, and sets `real_dll = d3d11_edhm.dll` in `edup.ini`.

---

## 2. Why KillerTofu's `d3d11_edhm.dll` Must Not Be Replaced by `EDHM_2DMigoto`

ED Atmospheres' `d3d11.dll` (`EFF3132E...`, PDB path `F:\ED Atmosphere\climate-lab\offscreen\3Dmigoto-1.3.16\x64\Release\d3d11.pdb`) is **not** a stock 3DMigoto 1.3.16 binary:
- It contains KillerTofu's custom C++ `EDTerrainPublisher` class, which publishes offscreen terrain readbacks via `CustomShaderEDTerrainPacket` into Windows shared memory (`Local\EDAtmospheresTerrainV2-<PID>`).
- The Python Climate Helper (`auto_terrain.py` / `TerrainReader`) reads this shared memory live during planetary flight.
- Replacing `d3d11_edhm.dll` with ED-UP's optional `Fenris159/EDHM_2DMigoto` (`E5DCDF58...`) strips out `EDTerrainPublisher`.

---

## 3. Runtime Conflicts After Renaming to `d3d11_edhm.dll`

### A. Inverted Hook Order in `DllMain` (`RVA 0x070880`)
When ED-UP loads `LoadLibraryW("...\\d3d11_edhm.dll")` at game startup, `DllMain` in `3Dmigoto-1.3.16` executes:

```asm
; RVA 0x0708EA (file offset 0x06FCEA):
48 8D 0D 0F 1B 1E 00   lea  rcx, [rip + "d3d11.dll"]
FF 15 29 AB 19 00      call qword ptr [KERNEL32!GetModuleHandleA]
48 3B D8               cmp  rbx, rax          ; rbx = hModule (d3d11_edhm.dll), rax = ED-UP (d3d11.dll)
0F 84 30 01 00 00      je   0x070A30          ; NOT taken because rbx != rax!
```

Because `GetModuleHandleA("d3d11.dll")` returns **ED-UP's** module handle (`!= hModule`), 3DMigoto assumes it was injected externally via `3DMigoto Loader.exe`:
1. `0x070900..0x070A2F`: Installs inline detours onto **ED-UP's** exported `D3D11CreateDevice` and `D3D11CreateDeviceAndSwapChain` (`"Hooking d3d11.dll..."`).
2. `0x070A30..0x070ADA`: Installs a global detour onto `Kernel32.dll!LoadLibraryExW` (`load_library_redirect=2` in `d3dx.ini`).
3. When Elite Dangerous calls `D3D11CreateDevice`, 3DMigoto intercepts the call **before** ED-UP, forces the feature level down from `0xC000` (`12_0`) to `0xB000` (`11_0`) due to missing `allow_platform_update=1`, and calls ED-UP (`depth=1`) through the trampoline, which in turn calls `d3d11_edhm.dll` (`Hooking Quirk` re-entrancy → ED-UP `depth=2` → `System32\d3d11.dll`).
4. As the call stack unwinds, ED-UP (`depth=1`) attaches to the **raw `System32` device and immediate context** (`LiveCopy`) **underneath** 3DMigoto rather than sitting above `HackerDevice`/`HackerContext`.

### B. F2 Menu Blocked by `visual.desktop_window = left_eye`
During `[Present]`, 3DMigoto draws the ED Atmospheres `F2` settings overlay (`CustomShaderFogPanel`, `draw = 4, 0`) onto the swapchain backbuffer. Because ED-UP defaults `visual.desktop_window` to `left_eye`:
- ED-UP's draw hook discards all draws targeting the desktop swapchain backbuffer (`skipped by shader: 9B5B13F60BA9E0AC/29CBD5775759350C`),
- overwrites the backbuffer with the left VR eye, resizes the window to VR portrait aspect ratio, and hides the Windows mouse cursor via `desktop_window_cursor.cpp` while the game window has focus.

### C. DLAA / DLSS Stand-Down Due to Split `ID3D11Device*` Identity (`HackerDevice` vs. `ID3D11Texture2D::GetDevice`)
Without `hook=device`, 3DMigoto returns its C++ wrapper pointer `HackerDevice*` from `D3D11CreateDevice` and `HackerContext::GetDevice`, while `ID3D11Texture2D` resources remain unwrapped native D3D11 objects:
- During warm-up, ED-UP's `temporalPassTick()` (`temporal_pass.cpp`) caches `HackerDevice*` from `ctx->GetDevice(&dev)` as `g_passDevice`.
- On the very first VR eye submission, `edvrTemporalAa()` calls `src->GetDevice(&dev)` on the submitted eye texture, which returns the **unwrapped** `System32\d3d11.dll` `ID3D11Device*` pointer.
- Because `acceptPassDevice()` (`temporal_pass.cpp`) performs a raw pointer comparison (`dev == g_passDevice`) rather than a COM `QueryInterface(IID_IUnknown)` identity check, ED-UP rejects the device on frame 1 (`temporal aa: refusing device ...; cached GPU resources belong to ...`) and permanently stands down DLAA/DLSS, sub-pixel jitter, and the post-upscale crisp HUD/UI layer for the entire session (`stood_down=1`).

---

## 4. The Surgical Fix (`v4-edup`)

1. **6-Byte PE Patch in `d3d11_edhm.dll` (file offset `0x06FCFA`, `RVA 0x0708FA`):**
   - Replaces `0F 84 30 01 00 00` (`je 0x070A30`) with `E9 DD 01 00 00 90` (`jmp 0x070ADC; nop`).
   - `DllMain` skips detouring both `d3d11.dll` and `Kernel32.dll!LoadLibraryExW`, jumping straight to `0x070ADC` (`call hook_dxgi` for `HackerSwapChain` + `TlsAlloc`).
   - `EDTerrainPublisher` and all remaining code in KillerTofu's DLL stay bit-for-bit untouched.
2. **`d3dx.ini` (`[System]`):**
   - `hook=device`: Activates 3DMigoto's `Hooked_ID3D11Device` (`NktHookLib`), ensuring `D3D11CreateDevice`, `HackerContext::GetDevice` (`RVA 0x079893`), `ID3D11Texture2D::GetDevice`, and `IDXGISwapChain::GetDevice` return the **exact same native `ID3D11Device*` pointer** process-wide while keeping `HackerContext*` isolated strictly to the game render thread (avoiding global `ID3D11DeviceContext` lock contention with ED-UP's concurrent OpenXR compositor thread). `acceptPassDevice()` succeeds and DLAA/DLSS + UI layer engage cleanly.
   - `load_library_redirect=0`: `InitD311` loads `C:\Windows\System32\d3d11.dll` directly without redirection.
   - `allow_platform_update=1`: Permits `FeatureLevel 12.0` (`0xC000`) and `ID3D11Device1` without `E_INVALIDARG` rejection.
   - Resulting call chain: **`Elite -> ED-UP (HookMode::InPlace) -> KillerTofu-3DMigoto (HookedDevice + HackerContext) -> System32\d3d11.dll`**. All VR Patch v3 shaders render stereoscopically into both VR eyes prior to OpenXR / DLAA submission.
3. **`edup.ini` (`[visual]` & `[advanced]`):**
   - `real_dll = d3d11_edhm.dll` ensures deterministic proxy chaining.
   - `desktop_window = game` preserves the native 16:9 desktop window and visible Windows mouse cursor so `HackerSwapChain::Present` cleanly renders ED Atmospheres' `F2` menu.
