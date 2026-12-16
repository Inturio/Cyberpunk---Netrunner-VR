<div align="center">

<img src="docs/media/Nexus-Header.jpg" alt="Netrunner VR Banner" width="100%" />

# Netrunner VR — Improve UI Netrunner

**Hand-operated quickhacks, a headset-aligned 3D scanner, a physical wrist personal link, and touch-operated Breach Protocol for Cyberpunk 2077 VR.**

[![Cyberpunk 2077](https://img.shields.io/badge/Cyberpunk%202077-2.51-fcee09?style=for-the-badge&logoColor=black)](https://www.cyberpunk.net/)
[![Nexus Mods](https://img.shields.io/badge/Nexus%20Mods-39733-da8e35?style=for-the-badge)](https://www.nexusmods.com/cyberpunk2077/mods/39733)
[![VR Port](https://img.shields.io/badge/Cyberpunk%20VR%20Port-0.3.0-00f0ff?style=for-the-badge)](https://github.com/dariulone/cyberpunk-vr-port)
[![CET](https://img.shields.io/badge/CET-1.39.2-ff2a6d?style=for-the-badge)](https://github.com/maximegmd/CyberEngineTweaks)
[![Languages](https://img.shields.io/badge/Languages-19-7b61ff?style=for-the-badge)](#-languages)
[![License: MIT](https://img.shields.io/badge/License-MIT-2ea44f?style=for-the-badge)](LICENSE)

[🌐 Nexus Mods Page](https://www.nexusmods.com/cyberpunk2077/mods/39733) · [📥 GitHub Releases](https://github.com/Inturio/Cyberpunk---Netrunner-VR/releases) · [📖 Documentation (FR)](docs/README.fr.md) · [🛠️ Build from Source](#-building-from-source) · [🐛 Troubleshooting](#-troubleshooting)

<br/>

<img src="docs/media/Nexus-Main-Image.jpg" alt="Netrunner VR Showcase" width="90%" />

</div>

---

## ✨ Overview

**Netrunner VR** brings netrunning off flat menus and into the physical space around V. Built as a companion mod for [dariulone's Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port), it bridges **Lua**, **REDscript**, **ArchiveXL**, and dedicated **RED4ext C++20 native plugins** (`NetrunnerVRBreachInput` and the experimental OpenXR `eye_gaze` bridge) while letting the base game continue to enforce all combat, RAM, timer, trap, and reward rules.

| Feature | What It Does |
| :--- | :--- |
| **🎯 Radial & Automatic Quickhack Wheel** | Opens at your support hand (manually or automatically on target lock) with radial tile selection, tactile haptics, RAM cost blink, cooldown sectors, upload queue, trace risk, and Overclock info. Also includes a **Compact Classic Scanner** (62% native list) that activates automatically during camera/turret takeover with anti-clipping mesh masking. |
| **👁️ Headset & Eye-Tracking Scanner + 3D Dossier** | Re-aims scanning along your true headset gaze (fixing the ~13° asymmetric projection offset) or experimental OpenXR eye tracking, pulses a stereo silhouette, and anchors a compact 3D dossier beside the target. |
| **🔌 Physical Personal Link** | Pull the personal-link plug from V's left wrist, guide it into glowing access-point sockets with cable physics & haptics, and physically pull it out to reel it back in. Includes an optional experimental hand-off to *Personal Link Cable 1.9.0*. |
| **🖐️ Touch-Operated Breach Protocol** | Projects the Kiroshi breach panel in 3D world space — touch cells directly with V's index finger, drag edges to move, grab corners to resize, and slide to adjust backdrop opacity. |

---

## 🎮 Features in Action

### 1. Radial Quickhack Wheel

<p align="center">
  <img src="docs/media/quickhack-wheel.gif" alt="Radial quickhack wheel controlled by the support hand" width="760" />
</p>

1. Activate the scanner and look at any hackable target.
2. Click the **support-hand grip** (by default inside the chest-front zone) to open the wheel at your hand.
3. Move your hand from the center toward any of up to **8 cyberdeck tiles** — each detent triggers a short haptic pulse. Click the grip to upload; the wheel stays open for chained quickhacks.
4. Return your hand to the dead-zone center and click to close.
5. **Target cycling:** While the wheel is open, push the **left stick down** to cycle to the visible target on the right, or **up** to cycle left.

- **RAM & Cooldown Arc:** Free RAM is shown in cyan, the selected hack's cost blinks red, spent RAM shows in dark red, and each tile displays a remaining cooldown sector.
- **Quickhack Queue Above the Target:** The active hack fills as it uploads, with up to three queued hacks beside it, as in the base game. It stays visible after the scanner closes.
- **Telemetry Card:** Displays RAM/HP cost, Overclock state, lock reason, trace risk/progress, and upload queue.
- **Automatic Wheel & Compact Classic Scanner:** Optional automatic wheel opens on hackable target lock at a configurable height; optional **Compact Classic Scanner** scales the vanilla quickhack list to 62% and engages automatically while controlling a camera or turret (temporarily hiding obstructing camera/turret meshes in VR).
- **Handedness Aware:** Automatically swaps support hand, validation grip, and haptics when Cyberpunk VR Port is set to left-handed mode.

---

### 2. Headset-Aligned Scanner & 3D Target Dossier

<p align="center">
  <img src="docs/media/scanner-dossier.gif" alt="Compact 3D scanner dossier anchored next to a scanned target" width="760" />
</p>

- **True Gaze Aiming & Experimental Eye Tracking:** When `xr_asym_projection=1` is active, the vanilla scanner ray sits roughly 13° below your gaze. `scanner_aim.reds` selects the hackable target closest to the actual camera forward vector with subtle magnetism and line-of-sight checks. When enabled with an eye-tracking OpenXR headset and the `eye_gaze` bridge, gaze direction drives scanner highlighting (and ~300 ms fixation switching in automatic wheel mode) with instant fallback to headset aim.
- **Stereo Silhouette Outline:** Renders on the VR port's dedicated stereo outline layer (separate from the world green tint), pulsing white-to-blue on newly acquired targets and distinguishing civilians, police, hostiles, devices, and vehicles.
- **Complete 3D Dossier:** Anchored in 3D next to the target without covering your view. Shows NPC role, rarity, threat, affiliation, health, attitude, NCPD bounties & crimes, abilities with icons, resistances/vulnerabilities, device state, or vehicle specs (manufacturer, years, power, mass, drivetrain). Non-hackable civilians also get a dossier, and *Night City Nemesis* dossiers remain preserved.

---

### 3. Physical Personal Link Cable

<p align="center">
  <img src="docs/media/personal-link.gif" alt="Pulling the personal link from V's wrist and plugging into an access point" width="760" />
</p>

1. Keep V's **right hand empty**, bring it near the port on V's **left wrist**, and squeeze the **right grip** to pinch the plug between thumb and index finger.
2. Approach a terminal with a native personal-link socket (access points, computers, vending machines) and aim at the **glowing cyan socket bezel**.
3. At close range, the plug aligns and haptics confirm contact; hold briefly to initiate the connection.
4. After closing the breach panel, grip the exposed plug and **pull it along its axis** to unplug, then release to watch the 14-segment simulated cable reel smoothly back into the wrist.

---

### 4. Touch-Operated Breach Protocol

<p align="center">
  <img src="docs/media/touch-breach.gif" alt="Touching cells directly on the in-world Kiroshi Breach Protocol panel" width="760" />
</p>

- **Direct Finger Input:** Connecting via the physical personal link opens the red Kiroshi panel directly in 3D space at arm's reach while the world stays live (no flat fullscreen takeover). Touch a lit cell with V's **index finger**, then pull your finger back before touching the next cell.
- **Reposition, Resize & Opacity:** Grab any **edge** to move the panel, any **corner** to resize it, or slide a finger along the **Backdrop** control to adjust opacity in 10% increments (persisted across connections in the session).
- **World Clearance & Native Rules:** Checks world collisions so the panel shifts out of obstructed vending signs/walls; if completely blocked, the plug releases safely. All legal moves, timers, traps, sequences, and rewards remain strictly governed by the game's native controller via `NetrunnerVRBreachInput.dll`.
- **Hands Can Leave the Panel:** Putting the controllers down or losing tracking no longer closes the panel. Touch input resumes when your hands return.
- **Optional Freeze World:** Toggle **Freeze World** in Mod Settings to pause surrounding world simulation while keeping hand tracking, panel controls, and the breach timer active.

<p align="center">
  <img src="docs/media/panel-opacity.gif" alt="Adjusting panel backdrop opacity with the finger slider" width="760" />
</p>

---

## 📦 Installation

### Which Version Should I Download?

Download **one** archive from [GitHub Releases](https://github.com/Inturio/Cyberpunk---Netrunner-VR/releases) or the [Nexus Mods page](https://www.nexusmods.com/cyberpunk2077/mods/39733) depending on your Cyberpunk 2077 version:

| Package | Target VR Port | Lua Host Path | Notes |
| :--- | :--- | :--- | :--- |
| **`Netrunner-VR-1.3.0.zip`** *(Main)* | **VR Port `0.3.0`** | `bin/x64/plugins/cyber_engine_tweaks/mods/NetrunnerVR/` | For Cyberpunk 2077 **2.51**. Requires **Cyber Engine Tweaks**. |
| **Version `1.2.0`** | **VR Port `0.2.8.5`** | `bin/x64/plugins/cyber_engine_tweaks/mods/NetrunnerVR/` | For Cyberpunk 2077 **2.50**. Available on [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/39733?tab=files). |

### Requirements

- **Cyberpunk 2077 (PC) v2.51** — `NetrunnerVRBreachInput.dll` verifies executable signatures matching the compiled patch (`2.51` by default from source, or `2.50` with `-DNETRUNNER_GAME_PATCH=2.50`).
- **[Cyberpunk VR Port](https://www.nexusmods.com/cyberpunk2077/mods/30093)** by dariulone (tested with `0.3.0`).
- **[Cyber Engine Tweaks (CET)](https://github.com/maximegmd/CyberEngineTweaks/releases/tag/v1.39.2)** `1.39.2` or later.
- **RED4ext** `1.32.0` or later, **redscript**, **ArchiveXL** `1.29.0` or later, and **Codeware** `1.22.0` or later. Without Codeware, redscript compilation fails.
- **[Mod Settings](https://www.nexusmods.com/cyberpunk2077/mods/4885)** *(optional)* — exposes live in-game settings under **Settings → Mods → Netrunner VR**.

### Install Steps

1. Verify that Cyberpunk 2077 launches properly in VR with the required frameworks installed.
2. **Close the game completely.**
3. Extract your chosen release archive directly into your Cyberpunk 2077 root folder (containing `bin/`, `r6/`, and `red4ext/`).
   - *VR Port stereo UI tip:* Ensure `xr_mono_mode=0` and `xr_engine_stereo=1` are enabled in your VR port config so the wheel and outlines render on the stereo overlay layer without the world green tint.
4. Launch the game.

> **Upgrading from Legacy (`0.2.45`) or an early prototype?**
> Back up any custom edits to `settings.lua`, remove the old `red4ext/plugins/cyberpunkvrport/lua/NetrunnerVR/` folder before installing the CET package, and delete obsolete `r6/scripts/NetrunnerVR/port_fixes.reds` / `port_fixes.lua` if present.

---

## ⚙️ Configuration

With **Mod Settings** installed, open **Settings → Mods → Netrunner VR** to configure options live (no restart needed):

- **Quickhack wheel:** *Compact classic scanner*, *Automatic wheel in scanner*, *Automatic wheel height* (*High* / *Middle* / *Low*), *Wheel opening zone* (*In front of the chest* / *Anywhere*), *Wheel size* (*Small* `0.6` / *Medium* `0.65` / *Large* `1.0`).
- **Targeting:** *Switch targets with the stick*, *Eye tracking in the scanner* (experimental, off by default).
- **Breach minigame:** *Freeze world* (`false` by default).
- **Personal link:** *Personal Link Cable hand-off* (experimental, off by default).

Without Mod Settings, edit `settings.lua` in your Lua folder (`bin/x64/plugins/cyber_engine_tweaks/mods/NetrunnerVR/settings.lua` or the legacy path) and restart the game.

---

## 🌍 Languages

All HUD strings, Breach Protocol prompts, and Mod Settings labels automatically follow Cyberpunk 2077's on-screen display language across **19 languages** (with native font families mapped for Cyrillic, Arabic, Thai, Japanese, Korean, and Simplified/Traditional Chinese):

`en-us` · `fr-fr` · `ar-ar` · `cz-cz` · `de-de` · `es-es` · `es-mx` · `hu-hu` · `it-it` · `jp-jp` · `kr-kr` · `pl-pl` · `pt-br` · `ru-ru` · `th-th` · `tr-tr` · `ua-ua` · `zh-cn` · `zh-tw`

*(Restart the game after changing the display language to rebuild open UI catalogs. The preview GIFs show the French UI from a development build.)*

---

## 🏗️ Repository Structure

```text
├── NetrunnerVRPrototype/
│   ├── archive/pc/mod/                  # ArchiveXL localization & 3D mesh/surface archives
│   ├── r6/scripts/NetrunnerVR/          # REDscript bridge, scanner aim, target lock, silhouette, breach & link
│   └── red4ext/plugins/cyberpunkvrport/lua/NetrunnerVR/
│                                        # Lua runtime modules (compatible with CET & 0.2.45 via vr_api.lua)
├── native/
│   ├── breach_input/                    # C++20 RED4ext plugin (NetrunnerVRBreachInput.dll, 2.50 & 2.51)
│   └── eye_gaze/                        # C++20 RED4ext + OpenXR API layer for experimental scanner eye tracking
├── tools/                               # Entity builders, socket bezel generator & ArchiveXL localization pipeline
├── tests/                               # 13 headless Lua unit test suites (Fengari / Node) + 2 C++ eye-gaze tests
├── prototypes/                          # Diagnostic link probe & early personal-link experiments
└── docs/
    ├── README.fr.md                     # French documentation
    └── media/                           # Showcase banners & gameplay GIFs
```

---

## 🛠️ Building from Source

### 1. Native RED4ext Plugins (`native/breach_input` & `native/eye_gaze`)

Requires **MSVC (Visual Studio 2022+ x64)**, **CMake ≥ 3.21**, and a local checkout of **[RED4ext.SDK](https://github.com/WopsS/RED4ext.SDK)** matching your target game patch (default: Cyberpunk `2.51` with SDK `b7dcc7406965258dcf65539e6a753c4b910b94e6`; pass `-DNETRUNNER_GAME_PATCH=2.50` with SDK `5246e65` for Cyberpunk `2.50`). For `native/eye_gaze`, also pass `-DOPENXR_INCLUDE` pointing to the OpenXR SDK `include` folder.

```powershell
cmake -S native/breach_input -B build/breach_input -G "Visual Studio 17 2022" -A x64 `
  -DRED4EXT_SDK="C:/path/to/RED4ext.SDK"
cmake --build build/breach_input --config Release

cmake -S native/eye_gaze -B build/eye_gaze -G "Visual Studio 17 2022" -A x64 `
  -DRED4EXT_SDK="C:/path/to/RED4ext.SDK" -DOPENXR_INCLUDE="C:/path/to/OpenXR-SDK/include"
cmake --build build/eye_gaze --config Release
```

### 2. Running the Lua Test Suite

The 13 Lua test suites run offline using `fengari-node-cli` (Lua 5.3 on Node.js) with mocked game/VR-port APIs:

```powershell
# Example using a local fengari-node-cli install
$cli = "path/to/node_modules/fengari-node-cli/src/lua-cli.js"
$mod = "NetrunnerVRPrototype/red4ext/plugins/cyberpunkvrport/lua/NetrunnerVR"

node $cli tests/netrunner_vr_test.lua $mod
node $cli tests/netrunner_breach_test.lua $mod
node $cli tests/netrunner_hack_indicator_test.lua $mod
node $cli tests/netrunner_wrist_test.lua $mod
node $cli tests/netrunner_reticle_test.lua $mod
node $cli tests/netrunner_target_details_test.lua $mod
node $cli tests/netrunner_device_view_test.lua $mod
node $cli tests/netrunner_personal_link_compat_test.lua $mod
node $cli tests/netrunner_personal_link_wheel_test.lua $mod
node $cli tests/netrunner_cet_test.lua $mod
node $cli tests/netrunner_locale_test.lua $mod
node $cli tests/personal_link_test.lua $mod
node $cli tests/personal_link_probe_test.lua prototypes/personal-link-probe/red4ext/plugins/cyberpunkvrport/lua/NetrunnerVRLinkProbe
```

*(Note: `fengari-node-cli` exits with status `0` even when a Lua assertion fails — verify each run prints `OK` on its final line with no `traceback`.)*

### 3. Building Localization & Assets (`tools/`)

- `tools/build_settings_localization.py` — generates the ArchiveXL `.archive` & Lua translation tables across all 19 locales.
- `tools/build_breach_surface.mjs` & `tools/build_breach_controller.mjs` — patch the world widget entities from VR port templates.
- `tools/build_socket_highlight.py` — builds the cyan socket bezel mesh via WolvenKit CLI.

---

## 🐛 Troubleshooting

- **Wheel does not appear:** Confirm the scanner is open and locked onto a hackable target, try clicking the support grip in front of your chest, and verify both the VR port and REDscript compiled cleanly.
- **Breach panel does not open in 3D:** Ensure the terminal has a native personal-link socket, and verify `NetrunnerVRBreachInput.dll`, `zz_NetrunnerVR_BreachWorld.archive`, and `zz_NetrunnerVR_BreachSurface.archive` are installed on Cyberpunk 2.51.
- **Reporting a bug:** Check `NetrunnerVR.log` inside your active Lua mod folder and include your Cyberpunk 2077 version, VR Port version, CET version, headset/controllers, and reproduction steps.
- **Uninstalling:** Close Cyberpunk 2077 and remove only the files listed in the archive you installed (do not remove shared frameworks like RED4ext, ArchiveXL, CET, or Cyberpunk VR Port).

---

## 🙏 Credits & Disclosure

- **dariulone** — [Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port)
- **CD PROJEKT RED** — Cyberpunk 2077
- **WopsS & Contributors** — RED4ext, REDscript, ArchiveXL, Cyber Engine Tweaks, and Mod Settings teams

> **AI Usage Disclosure:** Generative AI was used during development for code assistance, localization translations, and documentation wording. All gameplay footage, screenshots, and VR headset testing were recorded and verified by the mod author.

<div align="center">
  <sub>Licensed under the <a href="LICENSE">MIT License</a>.</sub>
</div>
