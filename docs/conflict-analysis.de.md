# Technische Konfliktanalyse: ED Atmospheres (2026.12.23.1) & ED Unofficial Patch (ED-UP)

**Sprache / Language:** [English (`conflict-analysis.md`)](conflict-analysis.md) | **Deutsch**

Dieses Dokument beschreibt die technischen Ursachen des Konflikts zwischen **ED Atmospheres (2026.12.23.1)** (+ VR-Patch v3) und **ED Unofficial Patch (`ED-UP` v0.25.2+)** sowie die Funktionsweise des nicht-invasiven Fixes (`v4-edup`).

---

## 1. Installer-Konflikt bei umgekehrter Reihenfolge (`ED Atmospheres Setup.exe`)

- `ED Atmospheres Setup.exe` prüft vor dem Entpacken die im Spielordner `Products\elite-dangerous-odyssey-64\` vorhandenen Dateien `d3d11.dll` und `d3dx.ini` gegen eine hartcodierte SHA-256-Allowlist:
  - `d3d11.dll`: `EFF3132EBD70C2B860EFA7F07FE5131F3E6746C7D355EF6C42A3CDF38E943488`
  - `d3dx.ini`: `32B69C2159D628E8A38ECB04330E5E3AD8565E59C264BC901DB80940FACFB074`
- Ist ED-UP bereits installiert (`d3d11.dll` gehört ED-UP) oder wurde `d3dx.ini` modifiziert, bricht das Setup mit *"There is a different Direct3D mod or configuration here. Back it up and remove it with its own tool before installing."* ab.
- Wird hingegen zuerst ED Atmospheres und danach ED-UP installiert, erkennt ED-UPs `probe.cpp` den String `3dmigoto` in `d3d11.dll`, stuft die Datei pauschal als `"EDHM"` ein, benennt sie in `d3d11_edhm.dll` um und setzt `real_dll = d3d11_edhm.dll` in `edup.ini`.

---

## 2. Warum KillerTofus `d3d11_edhm.dll` nicht durch `EDHM_2DMigoto` ersetzt werden darf

Die `d3d11.dll` von ED Atmospheres (`EFF3132E...`, PDB-Pfad `F:\ED Atmosphere\climate-lab\offscreen\3Dmigoto-1.3.16\x64\Release\d3d11.pdb`) ist **keine** unmodifizierte Standard-3DMigoto-1.3.16-Build:
- Sie enthält die eigene C++-Klasse `EDTerrainPublisher`, welche über `CustomShaderEDTerrainPacket` Offscreen-Terrain-Abtastungen in das lokale Shared Memory `Local\EDAtmospheresTerrainV2-<PID>` publiziert.
- Der Python-Climate-Helper (`auto_terrain.py` / `TerrainReader`) liest dieses Shared Memory live aus.
- Ein Überschreiben durch ED-UPs optionale `Fenris159/EDHM_2DMigoto` (`E5DCDF58...`) würde `EDTerrainPublisher` entfernen.

---

## 3. Laufzeit-Konflikte nach Umbenennung zu `d3d11_edhm.dll`

### A. Invertierte Hook-Reihenfolge in `DllMain` (`RVA 0x070880`)
Wenn ED-UP beim Spielstart `LoadLibraryW("...\\d3d11_edhm.dll")` aufruft, prüft `DllMain` in `3Dmigoto-1.3.16`:

```asm
; RVA 0x0708EA (File-Offset 0x06FCEA):
48 8D 0D 0F 1B 1E 00   lea  rcx, [rip + "d3d11.dll"]
FF 15 29 AB 19 00      call qword ptr [KERNEL32!GetModuleHandleA]
48 3B D8               cmp  rbx, rax          ; rbx = hModule (d3d11_edhm.dll), rax = ED-UP (d3d11.dll)
0F 84 30 01 00 00      je   0x070A30          ; NICHT genommen, da rbx != rax!
```

Weil `GetModuleHandleA("d3d11.dll")` das Handle von **ED-UP** zurückgibt (`!= hModule`), geht 3DMigoto davon aus, extern über `3DMigoto Loader.exe` injiziert worden zu sein:
1. `0x070900..0x070A2F`: Installiert Inline-Detours auf **ED-UPs** Exports `D3D11CreateDevice` und `D3D11CreateDeviceAndSwapChain` (`"Hooking d3d11.dll..."`).
2. `0x070A30..0x070ADA`: Installiert einen globalen Detour auf `Kernel32.dll!LoadLibraryExW` (`load_library_redirect=2` in `d3dx.ini`).
3. Beim Aufruf von `D3D11CreateDevice` durch Elite Dangerous fängt 3DMigoto den Aufruf **vor** ED-UP ab, zwingt mangels `allow_platform_update=1` das FeatureLevel von `0xC000` (`12_0`) auf `0xB000` (`11_0`) herunter und ruft über das Trampolin ED-UP (`depth=1`) auf, welches wiederum `d3d11_edhm.dll` aufruft (`Hooking Quirk` Re-Entrancy → ED-UP `depth=2` → `System32\d3d11.dll`).
4. Beim Entrollen der Aufrufkette erhält ED-UP (`depth=1`) das **rohe `System32`-Device und den rohen `System32`-Context** (`LiveCopy`) und liegt damit **unterhalb** von 3DMigoto statt oberhalb des `HackerDevice`/`HackerContext`-Wrappers.

### B. Blockade des F2-Menüs durch `visual.desktop_window = left_eye`
Während `[Present]` führt 3DMigoto den Menü-Shader `CustomShaderFogPanel` (`draw = 4, 0` auf den Swapchain-Backbuffer) aus. Da ED-UPs `visual.desktop_window` standardmäßig auf `left_eye` steht:
- verwirft ED-UPs Draw-Hook jeden Draw-Call auf den Swapchain-Backbuffer (`skipped by shader: 9B5B13F60BA9E0AC/29CBD5775759350C`),
- überschreibt den Backbuffer mit dem linken VR-Auge, skaliert das Fenster ins VR-Hochformat und blendet über `desktop_window_cursor.cpp` den Windows-Mauszeiger aus, sobald das Spielfenster im Fokus ist.

### C. Abschaltung von DLAA / DLSS durch gespaltene `ID3D11Device*`-Zeigeridentität (`HackerDevice` vs. `ID3D11Texture2D::GetDevice`)
Ohne `hook=device` gibt 3DMigoto aus `D3D11CreateDevice` und `HackerContext::GetDevice` seinen C++-Wrapperzeiger `HackerDevice*` zurück, während `ID3D11Texture2D`-Ressourcen ungewrappt bleiben:
- Beim Warm-up speichert ED-UPs `temporalPassTick()` (`temporal_pass.cpp`) den `HackerDevice*`-Zeiger aus `ctx->GetDevice(&dev)` als `g_passDevice`.
- Beim ersten VR-Frame ruft `edvrTemporalAa()` auf der eingereichten Eye-Textur `src->GetDevice(&dev)` auf, was direkt aus `System32\d3d11.dll` den **ungewrappten** nativen `ID3D11Device*`-Zeiger liefert.
- Da `acceptPassDevice()` (`temporal_pass.cpp`) einen direkten Zeigervergleich (`dev == g_passDevice`) statt eines `QueryInterface(IID_IUnknown)`-Vergleichs durchführt, lehnt ED-UP das Device beim ersten Frame ab (`temporal aa: refusing device ...; cached GPU resources belong to ...`) und schaltet DLAA/DLSS, Sub-Pixel-Jitter sowie das Post-Upscale-HUD/UI-Layer für die gesamte Sitzung ab (`stood_down=1`).

---

## 4. Der chirurgische Fix (`v4-edup`)

1. **6-Byte-PE-Patch in `d3d11_edhm.dll` (File-Offset `0x06FCFA`, `RVA 0x0708FA`):**
   - Ersetzt `0F 84 30 01 00 00` (`je 0x070A30`) durch `E9 DD 01 00 00 90` (`jmp 0x070ADC; nop`).
   - Damit überspringt `DllMain` sowohl das Detouren von `d3d11.dll` als auch das Detouren von `Kernel32.dll!LoadLibraryExW` und springt direkt zu `0x070ADC` (`call hook_dxgi` für `HackerSwapChain` + `TlsAlloc`).
   - `EDTerrainPublisher` und sämtlicher restlicher Code von KillerTofus DLL bleiben Bit für Bit unverändert.
2. **`d3dx.ini` (`[System]`):**
   - `hook=device`: Aktiviert 3DMigotos `Hooked_ID3D11Device` (`NktHookLib`), sodass `D3D11CreateDevice`, `HackerContext::GetDevice` (`RVA 0x079893`), `ID3D11Texture2D::GetDevice` und `IDXGISwapChain::GetDevice` prozessweit **denselben nativen `ID3D11Device*`-Zeiger** zurückgeben, während `HackerContext*` gezielt auf dem Spiel-Render-Thread verbleibt (keine globale `ID3D11DeviceContext`-Contention mit ED-UPs separatem OpenXR-Compositor-Thread). Damit akzeptiert `acceptPassDevice()` das Device und DLAA/DLSS + UI-Layer laufen regulär.
   - `load_library_redirect=0`: `InitD311` lädt `C:\Windows\System32\d3d11.dll` direkt ohne Umleitung.
   - `allow_platform_update=1`: Erlaubt `FeatureLevel 12.0` (`0xC000`) und `ID3D11Device1` ohne `E_INVALIDARG`-Ablehnung.
   - Dadurch entsteht die vorgesehene Kette **`Elite -> ED-UP (HookMode::InPlace) -> KillerTofu-3DMigoto (HookedDevice + HackerContext) -> System32\d3d11.dll`**: Alle VR-Patch-v3-Shader rendern vor dem OpenXR-/DLAA-Submit stereoskopisch in beide VR-Augen.
3. **`edup.ini` (`[visual]` & `[advanced]`):**
   - `real_dll = d3d11_edhm.dll` stellt das Chaining sicher.
   - `desktop_window = game` belässt das Monitorfenster im nativen 16:9-Format mit sichtbarem Windows-Mauszeiger, worauf `HackerSwapChain::Present` das F2-Menü von ED Atmospheres sauber rendert.
