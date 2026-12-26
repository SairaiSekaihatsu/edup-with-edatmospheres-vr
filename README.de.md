# ED Atmospheres (2026.12.23.1) VR + ED Unofficial Patch (ED-UP) — Kombi-Patch (`v4-edup`)

**Sprache / Language:** [English (`README.md`)](README.md) | **Deutsch**

Dieses Windows-Kompatibilitäts- und VR-Patch-Paket ermöglicht den gleichzeitigen Betrieb von **ED Atmospheres (2026.12.23.1 von KillerTofu)** und **ED Unofficial Patch (`ED-UP`)** in **Elite Dangerous: Odyssey in VR** — inklusive **NVIDIA DLAA / DLSS**, **nativem stereoskopischem On-Foot-VR** sowie dem **F2-Konfigurationsmenü** von ED Atmospheres auf dem Monitor.

Es vereint **alle stereoskopischen VR-Fixes für ED Atmospheres (Stand v3)** mit einer nicht-invasiven Direct3D-11-Chaining- und Device-Identity-Brücke für ED-UP. Das Paket arbeitet als **reiner Clean-Room-Delta-Patcher**: Es liefert **keine** fremden Binärdateien, DLLs oder vollständigen Mod-Shader mit, sondern wendet SHA-256-verifizierte Delta-Patches lokal auf eine vorhandene Installation von *ED Atmospheres 2026.12.23.1* an und kompiliert die DirectX-11-Shader lokal über die in Windows enthaltene `d3dcompiler_47.dll`, während ED-UP komplett unmodifiziert und über `ed-up-launcher.exe` jederzeit regulär updatefähig bleibt.

---

## Enthaltene Features & Fixes

### 1. Alle VR-Fixes für ED Atmospheres (Stand v3)
- **Stereoskopisches Dual-Eye-VR-Rendering:** Volumetrische Wolken, Nebel/Haze, Ozeane, Blitze, Polarlichter und Niederschlag werden synchron auf beiden VR-Augen gerendert (inkl. getrennter Temporal-Cloud-Puffer pro Auge).
- **Kopfentkoppelter 3D-Außenregen & Cockpitscheiben-Regen:** Regen, Schnee und Wassertropfen auf der Scheibe bleiben fest im 3D-Raum verankert und kippen bei Kopfneigungen in VR nicht mehr mit.
- **Stereoskopische Terrain-Schatten & Haze-Projektion im rechten Auge:** Eigene Shadow-Puffer (`ResourceFogTerrainShadowR`) und augenunabhängige View-Ray-Rekonstruktion in allen 10 volumetrischen Haze-Shadern beheben asymmetrische VR-Frustum-Versätze.
- **Saubere Supercruise-/Gleitflug-Übergänge:** Unterstützt dynamische Sky-Buffer-Auflösungen (`W/8` bis `W`) sowie `[ShaderOverrideDiagBeforeCockpit]` als Pre-Cockpit-Fallback.

### 2. Nahtloser ED-UP-Parallelbetrieb (Chaining, DLAA/DLSS, Native On-Foot VR & F2-Menü)
- **Echter Chained-Proxy-Modus für KillerTofus 3DMigoto-DLL:** Verhindert per chirurgischem 6-Byte-Patch in `DllMain` (`0x06FCFA`), dass ED Atmospheres’ umbenannte `d3d11_edhm.dll` in den externen Injector-Modus wechselt und ED-UPs `d3d11.dll`-Exports rückwärts per Inline-Detour kapert.
- **Erhalt von `EDTerrainPublisher`:** Im Gegensatz zu ED-UPs generischer `EDHM_2DMigoto`-Option bleibt KillerTofus eigene Custom-3DMigoto-Build inkl. Shared-Memory-Schnittstelle (`Local\EDAtmospheresTerrainV2-*` für das automatische Terrain-Sampling des Climate Helpers) zu 100 % erhalten.
- **Einheitliche `ID3D11Device`-Identität für DLAA / DLSS:** Setzt `hook=device`, `load_library_redirect=0` und `allow_platform_update=1` (`FeatureLevel 12.0` / `0xC000`) in der `d3dx.ini`. Dadurch lautet die Aufrufkette sauber `Elite -> ED-UP -> ED Atmospheres (3DMigoto) -> System32\d3d11.dll` und alle D3D11-Ressourcen teilen denselben nativen `ID3D11Device*`-Zeiger, sodass ED-UPs **DLAA / DLSS** samt scharfem Post-Upscale-**UI/HUD-Layer** ohne Device-Mismatch aktiv greift.
- **16:9-Monitorfenster & bedienbares F2-Menü:** Konfiguriert in `edup.ini` automatisch `desktop_window = game` und `real_dll = d3d11_edhm.dll`. Dadurch bleibt das Monitorbild für Zuschauer und Menübedienung im 16:9-Format, der Windows-Mauszeiger bleibt sichtbar und 3DMigotos `F2`-Menü wird nicht mehr durch ED-UPs VR-Mirror-Blit verworfen.

---

## Voraussetzungen

- **Betriebssystem:** Windows 10 / 11 (64-Bit)
- **Spiel:** *Elite Dangerous: Odyssey* (Steam, Epic Games oder Frontier Launcher)
- **Mod 1:** *ED Atmospheres* Version **`2026.12.23.1`** (`ED Atmospheres Setup.exe`)
- **Mod 2:** *ED Unofficial Patch (`ED-UP`)* (`ed-up-launcher.exe`, getestet ab `v0.25.2+`)

---

## Schritt-für-Schritt-Installation

> **Wichtige Installationsreihenfolge:** Installiere immer zuerst *ED Atmospheres* und **danach** *ED-UP*. (*ED Atmospheres Setup.exe* prüft vor der Installation auf unmodifizierte Direct3D-Dateien und verweigert die Installation, falls ED-UP bereits aktiv ist – umgekehrt erkennt ED-UP 3DMigoto automatisch und benennt dessen DLL passend in `d3d11_edhm.dll` um.)

1. **Saubere Ausgangsbasis herstellen (falls nötig):**
   - Falls *ED-UP* bereits **ohne** *ED Atmospheres* installiert ist, öffne kurz `ed-up-launcher.exe` und klicke auf **Uninstall**.
2. **ED Atmospheres (`2026.12.23.1`) installieren:**
   - Starte `ED Atmospheres Setup.exe` und wähle deinen Elite-Dangerous- bzw. Odyssey-Ordner aus.
   - *(Hinweis: Falls du zuvor bereits ein separates VR-Patch-Paket auf ED Atmospheres angewendet hast, belasse dessen Backup-Ordner `_Backup_ED_Atmospheres_Original` im Spielverzeichnis oder stelle vorher die unmodifizierten `2026.12.23.1`-Dateien wieder her.)*
3. **ED Unofficial Patch (`ED-UP`) installieren:**
   - Starte `ed-up-launcher.exe` und installiere ED-UP in dieselbe Spielinstallation *(ED-UP benennt die `d3d11.dll` von ED Atmospheres dabei automatisch in `d3d11_edhm.dll` um)*.
   - **Wichtig:** Lasse in `ed-up-launcher.exe` unter *Settings → EDHM compatibility* die experimentelle Option **(Experimental) Use tailored 2DMigoto d3d11_edhm.dll** **DEAKTIVIERT**!
4. **Diesen Kombi-Patch anwenden:**
   - Lade dieses Repository herunter bzw. klone es in einen beliebigen Ordner *(oder direkt in dein `Elite Dangerous`-Hauptverzeichnis)*.
   - Stelle sicher, dass Elite Dangerous geschlossen ist, und doppelklicke auf **`Apply-VR-EDUP-Patch.bat`**.
   - Das Skript erkennt deine Elite-Dangerous-Installation automatisch über Steam/Standardpfade, sichert alle 28 Originaldateien von ED Atmospheres nach `<Elite Dangerous>\_Backup_ED_Atmospheres_Original` (SHA-256-geprüft), wendet alle Delta-Patches an, kompiliert alle 13 `.8000.bin`-DXBC-Shader lokal neu und passt die `edup.ini` an.
   - *(Hinweis: Alle Konsolenausgaben der `.bat`- und PowerShell-Skripte sind auf Englisch gehalten.)*

*(Tipp: Falls du `Apply-VR-EDUP-Patch.bat` schon vor der Installation von ED-UP ausgeführt hast, starte `Apply-VR-EDUP-Patch.bat` nach der ED-UP-Installation einfach ein zweites Mal kurz, damit auch die `edup.ini` automatisch konfiguriert wird.)*

---

## In-Game-Bedienung & VR-Performance-Tipp

### Tastenkürzel
- **`F2` (auf dem Monitor):** Öffnet / minimiert das *ED Atmospheres*-Menü im 16:9-Monitorfenster *(für Mausklicks muss das Elite-Dangerous-Fenster aktiv im Vordergrund sein; `F3` blendet auch das kleine Eck-Quadrat komplett aus/ein)*.
- **`F8` (im VR-Headset):** Öffnet / schließt das *ED-UP*-Einstellungsmenü direkt in VR.
- **`F7` (im VR-Headset):** Schaltet *ED-UPs* temporale Kantenglättung (DLAA / DLSS / TAA) live zum direkten Vorher/Nachher-Vergleich aus und wieder ein.
- **Climate Helper (optional):** `EDAtmospheres.exe` kann wie gewohnt vor oder nach dem Spielstart für Journal-Auswertung und automatisches Terrain-Sampling mitgestartet werden.

### VR-Performance-Tipp (DLAA vs. DLSS Quality)
Stereoskopische volumetrische Wolken, Schnee, Dunst und Polarlichter auf beiden Augen in voller VR-Auflösung fordern die Grafikkarte stark:
- Mit `Anti-aliasing = DLSS` (`temporal_aa = dlss`, Preset K) in ED-UP und **HMD-Bildqualität = `1.0`** in Elite arbeitet ED-UP als natives **1:1 DLAA** (maximale Bildruhe und Schärfe; auf anspruchsvollen Planeten sorgt 36→72 Hz bzw. 45→90 Hz Reprojection / Virtual Desktop SSW für ein flüssiges Bild).
- Wenn du stattdessen **höhere native FPS ohne SSW/Reprojection** bevorzugst, lasse ED-UP auf `DLSS` + `UI quality = 100%` und senke in Elite die **HMD-Bildqualität auf `0.75` oder `0.67`**. ED-UP schaltet dann automatisch von 1:1 DLAA auf **NVIDIA DLSS Upscaling (Transformer-Preset K)** um – das reduziert die Pixel-Last für Planeten & Wolken um ca. 45–55 %, während Cockpit-HUD, Holo-Panels, Menüs und Schriften dank `ui_quality = 100` weiterhin in voller **100 % nativer Headset-Auflösung** gestochen scharf darübergelegt werden!

---

## Updates & Rückbau (`Undo`)

### ED-UP aktualisieren (jederzeit direkt möglich!)
Öffne einfach `ed-up-launcher.exe` und installiere das Update. ED-UP aktualisiert dabei ausschließlich seine eigenen Dateien (`d3d11.dll`, `openvr_api.dll` usw.) und lässt deine gepatchte `d3d11_edhm.dll`, die `d3dx.ini`, die kompilierten VR-Shader sowie deine `edup.ini` unangetastet. **Es ist kein erneutes Patchen nötig.**

### ED Atmospheres aktualisieren (falls eine neue Version erscheint)
Da `ED Atmospheres Setup.exe` vor der Installation strenge SHA-256-Prüfungen auf `d3d11.dll` und `d3dx.ini` durchführt:
1. In `ed-up-launcher.exe` auf **Uninstall** klicken (benennt `d3d11_edhm.dll` wieder in `d3d11.dll` zurück).
2. **`Undo-VR-EDUP-Patch.bat`** doppelklicken (stellt alle 28 unmodifizierten Originaldateien von ED Atmospheres aus `_Backup_ED_Atmospheres_Original` wieder her und prüft sie per SHA-256).
3. Neue Version von `ED Atmospheres Setup.exe` installieren, anschließend ED-UP installieren und **`Apply-VR-EDUP-Patch.bat`** ausführen *(Hinweis: Die Delta-Patches prüfen exakt gegen die SHA-256-Prüfsummen von `2026.12.23.1` und brechen sicher ab, falls eine künftige ED-Atmospheres-Version betroffene Dateien ändert, statt Dateien zu beschädigen)*.

### Patch vollständig entfernen
Doppelklick auf **`Undo-VR-EDUP-Patch.bat`**. Alle gesicherten Originaldateien aus `<Elite Dangerous>\_Backup_ED_Atmospheres_Original` sowie deine vorherige `desktop_window`-Einstellung in `edup.ini` werden wiederhergestellt und per SHA-256 verifiziert.

```powershell
# Optionale PowerShell-Nutzung mit expliziter Pfadangabe:
powershell -ExecutionPolicy Bypass -File ".\src\Install-VR-EDUP-Patch.ps1" -GamePath "D:\SteamLibrary\steamapps\common\Elite Dangerous"

# Rückbau inkl. Löschen des Backup-Ordners:
powershell -ExecutionPolicy Bypass -File ".\src\Uninstall-VR-EDUP-Patch.ps1" -RemoveBackup
```

---

## Projektstruktur

- `Apply-VR-EDUP-Patch.bat` / `Undo-VR-EDUP-Patch.bat` — Windows 1-Klick-Starter (englische Konsolenausgabe)
- `src\Common-VrEdupHelper.ps1` — Geteiltes Modul (C# P/Invoke `d3dcompiler_47.dll`, Win32-Long-Path-I/O, SHA-256-Prüfung, Zeilen-Delta-Engine, 6-Byte-PE-Patcher, `edup.ini`-Editor)
- `src\Install-VR-EDUP-Patch.ps1` / `src\Uninstall-VR-EDUP-Patch.ps1` — Installations- und Rückbau-Workflows
- `patches\*.delta.json` — SHA-256-gesicherte Clean-Room-Delta-Patches für `d3dx.ini` und die 13 VR-angepassten HLSL-Shader (enthält ausschließlich eigene Änderungszeilen, keinerlei Fremdcode)
- `docs\conflict-analysis.md` / `docs\conflict-analysis.de.md` — Technische Detailanalyse der Konfliktursachen, des 6-Byte-PE-Patches und des `hook=device`-DLAA-Fixes ([English](docs/conflict-analysis.md) | [Deutsch](docs/conflict-analysis.de.md))
- `README.md` / `README.de.md` — Dokumentation ([English](README.md) | [Deutsch](README.de.md))
- `LICENSE` — MIT-Lizenz für den Patcher-Code sowie Drittanbieter- und Markenrechtshinweise

---

## Credits, Lizenz & Disclaimer

- Veröffentlicht unter der **MIT-Lizenz** (siehe [LICENSE](LICENSE)). Dieses Repository verteilt keinerlei Binärdateien, Assets, Shader oder Originaldateien aus *Elite Dangerous*, *ED Atmospheres* oder *ED Unofficial Patch (ED-UP)*.
- Besonderer Dank gilt **KillerTofu** für *ED Atmospheres*, **characterecho-sean** für *ED Unofficial Patch (ED-UP)* sowie den **3Dmigoto**-Entwicklern.
- Unabhängiges, inoffizielles Community-Projekt – nicht verbunden mit, gebilligt oder unterstützt von *Frontier Developments plc*, *KillerTofu* oder den *ED-UP*-Autoren. *Elite Dangerous* und *Elite Dangerous: Odyssey* sind Marken bzw. eingetragene Marken von *Frontier Developments plc*.
