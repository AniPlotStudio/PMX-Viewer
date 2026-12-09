# PMX Viewer — the best MMD model viewer for Mac and Windows

**English** · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

[![Release](https://img.shields.io/github/v/release/AniPlotStudio/PMX-Viewer)](../../releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple)
![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?logo=windows)
![Apple silicon + Intel](https://img.shields.io/badge/arch-Apple%20silicon%20%7C%20Intel-555555)
[![License: PolyForm Noncommercial](https://img.shields.io/badge/license-PolyForm%20Noncommercial-blue)](LICENSE.md)
![Languages](https://img.shields.io/badge/UI-EN%20%7C%20%E4%B8%AD%E6%96%87%20%7C%20%E6%97%A5%E6%9C%AC%E8%AA%9E%20%7C%20%ED%95%9C%EA%B5%AD%EC%96%B4-orange)

**PMX Viewer is a free, native app for Mac and Windows that opens and previews MikuMikuDance (MMD) model files (`.pmx`).** On a Mac, select a model in Finder and press Space to see it in 3D. On Windows, see it in Explorer's preview pane. Both get real thumbnails instead of blank icons and a lightweight viewer. No MikuMikuDance, virtual machine or Blender needed.

Install in one line. On a Mac, paste into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

On Windows, paste into PowerShell:

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

![PMX Viewer: change the view, zoom in, switch display modes, floor grid and dark background](docs/demo.gif)

<sub>Model: YYB Hatsune Miku NT by SANMU YYB · Hatsune Miku © Crypton Future Media, INC. www.piapro.net</sub>

## Why PMX Viewer

- **Open PMX files on a Mac with one key.** Press Space in Finder and the model appears in 3D. Rotate, zoom and pan right inside Quick Look.
- **Find the right model at a glance.** Finder thumbnails show each model's full body, so a folder of downloads is no longer a wall of identical icons.
- **Looks the way the author made it.** Materials use the model's own toon and sphere textures for MMD-style shading.
- **Built for checking models.** Six display modes including wireframe and normals, per-material solo, and a list of missing textures.
- **Native, private and safe.** Swift on the Mac (signed and notarized by Apple), Rust on Windows (x64 and ARM64). Works fully offline and collects no data.
- **Same look on both systems.** Windows renders models with the same toon shading, framing and six display modes as the Mac app.
- **Free and open source** for noncommercial use.

## Contents

- [Why PMX Viewer](#why-pmx-viewer)
- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Windows](#windows)
- [Usage](#usage)
- [Settings](#settings)
- [FAQ](#faq)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Privacy and permissions](#privacy-and-permissions)
- [License](#license)

## Features

| | |
|---|---|
| **Quick Look** | Select a `.pmx` file in Finder and press Space. Rotate, zoom and pan the model in the preview window. |
| **Thumbnails** | `.pmx` files show a full-body render of the model as their Finder icon. |
| **Viewer app** | Double-click a `.pmx` file to open it in a resizable window with the same controls. |
| **Display modes** | Textured, Flat (unlit), Clay, Textured + Wireframe, Wireframe, Normals. |
| **Inspection** | Floor grid, dark/light background, show/hide or solo individual materials, missing-texture report. |
| **Image export** | Copy the current view to the clipboard, optionally with a transparent background. |
| **Languages** | English, 简体中文, 日本語, 한국어 — follows your system language. |

![Display modes](docs/display-modes.png)

PMX Viewer shows the mesh, materials and textures of PMX 2.0 and 2.1 files. Materials are shaded MMD-style with their toon and sphere textures. It does not play motions or evaluate bones, morphs or physics.

## Requirements

- macOS 13 Ventura or later, Apple silicon or Intel
- Windows 11, x64 or ARM64 (see [Windows](#windows))

## Installation

### One-line install

Paste into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
```

The script downloads the latest notarized release, checks its SHA-256 checksum, copies PMX Viewer to Applications and turns on the Quick Look extensions. Run it again at any time to update.

### Manual install (DMG)

1. Download `PMX-Viewer-<version>.dmg` from the [Releases](../../releases) page.
2. Open the DMG and drag **PMX Viewer** into the **Applications** folder.
3. Open **PMX Viewer** from Applications once. macOS asks whether to open an app downloaded from the internet — click **Open**. This first launch registers the Quick Look and thumbnail extensions with the system.
4. In Finder, select any `.pmx` file and press Space.

The app is signed with a Developer ID and notarized by Apple.

To check that the extensions are active, open **System Settings → General → Login Items & Extensions → Quick Look** (macOS 15 and later) or **System Settings → Privacy & Security → Extensions → Quick Look** (macOS 13–14) and make sure **PMX Viewer** is turned on.

## Windows

### What you get

| | |
|---|---|
| **Thumbnails** | In File Explorer, `.pmx` files show a full-body render of the model in Medium, Large and Extra large icon views. |
| **Preview pane** | Turn on the preview pane (**View → Show → Preview pane**, or Alt+P) and select a `.pmx` file. Drag to rotate, right-drag to pan, scroll to zoom. |
| **Viewer app** | Double-click a `.pmx` file to open it in PMX Viewer. Six display modes from the **View** menu or keys `1`–`6`, `B` for a dark background, `F` or double-click to reset. Drop a file on the window to open it. |

### Install

Paste into PowerShell (no administrator rights needed):

```powershell
irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
```

The script picks the x64 or ARM64 build, checks its SHA-256 checksum, installs into your user folder and registers the thumbnail, the preview pane and the viewer for `.pmx` files. If another app already opens `.pmx` files, it stays the default; choose **Open with → PMX Viewer** instead. Run the line again at any time to update.

### Uninstall

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
```

### Notes

- Models opened from a network share show without textures in thumbnails, because Windows hands the file over without its location. Copy the model folder to a local drive to see it textured.
- If thumbnails still show the old icon, sign out and back in, or restart File Explorer.

## Usage

### Quick Look

Select a `.pmx` file in Finder and press **Space**. Use the mouse, trackpad or keyboard below to look around; press Space again to close.

### Viewer app

Double-click a `.pmx` file, or drag it onto the PMX Viewer icon. If another app opens `.pmx` files on your Mac, right-click the file and choose **Open With → PMX Viewer**.

### Mouse and trackpad

| Action | Mouse | Trackpad |
|---|---|---|
| Rotate | Drag | Click and drag |
| Zoom toward the pointer | Scroll wheel, or ⌥-drag up/down | Two-finger swipe up/down, or pinch |
| Pan | Right-drag, middle-drag or ⇧-drag | ⇧ + two-finger swipe |
| Reset view | Double-click | Double-click |

### Keyboard

Click the model once so the view has keyboard focus.

| Key | Action |
|---|---|
| `1` `2` `3` `4` `7` | Front, back, right, left, top view |
| Arrow keys | Rotate |
| `+` / `-` | Zoom in / out |
| `F` | Reset view |
| `R` | Auto-rotate on/off |
| `W` | Next display mode |
| `G` | Floor grid on/off |
| `B` | Dark/light background |

### Toolbar

![Toolbar](docs/toolbar.png)

Hover over a button to see its name. From left to right:

| Button | What it does |
|---|---|
| View | Reset the view or jump to front, back, right, left or top |
| Auto-Rotate | Turn the model slowly like a turntable |
| Display Mode | Textured, Flat (unlit), Clay, Textured + Wireframe, Wireframe, Normals |
| Floor Grid | A fading grid and a soft shadow under the model |
| Background | Switch between a light and a dark background |
| Materials | List of materials: tick to show or hide, **Solo** to show only one, **Show All** / **Hide All** |
| Copy Image | Copy the current view to the clipboard; ⌥-click for a transparent background |
| Settings | See [Settings](#settings) |
| Controls | A short reference of the mouse, trackpad and keyboard controls |

If a texture cannot be found, an orange label appears in the top-left corner; click it to see which files are missing.

## Settings

Click the gear button. Settings are shared between Quick Look and the viewer app.

| Setting | Effect |
|---|---|
| Scrolling the wheel forward zooms out | Reverses the scroll-wheel zoom direction |
| Two-finger swipe on trackpad pans | Swipe pans instead of zooming (pinch still zooms) |
| Invert drag rotation | Drag turns the model the other way |
| Use dark background (on open) | Every model opens on a dark background |
| Show floor grid (on open) | Every model opens with the floor grid |

## FAQ

**How do I open a PMX file on a Mac?**
Install PMX Viewer, then select the `.pmx` file in Finder and press Space, or double-click it to open it in the viewer app.

**How do I see PMX thumbnails in Windows File Explorer?**
Install PMX Viewer for Windows with the one-line PowerShell command above. `.pmx` files then show a 3D render as their icon, and the preview pane shows the model in 3D.

**Is there a MikuMikuDance viewer for macOS?**
MikuMikuDance itself runs only on Windows. PMX Viewer is a native Mac app for viewing MMD models (PMX 2.0 and 2.1) without MikuMikuDance.

**Can Finder show thumbnails for PMX files?**
Yes. After installation, the icon of every `.pmx` file is a render of the model.

**Does it play VMD motions or physics?**
No. PMX Viewer is for looking at models. For animation, use MikuMikuDance, or Blender with the MMD Tools add-on.

**Does it open PMD files?**
Not yet. Only `.pmx` files are supported.

**Is it free?**
Yes, for any noncommercial use. Commercial use is not permitted by the license.

## Troubleshooting

**Pressing Space shows only a file icon, not the model.**
Open PMX Viewer once from Applications, then run `qlmanage -r` in Terminal. Make sure PMX Viewer is turned on in the Quick Look extensions settings (see [Installation](#installation)). If another PMX Quick Look plugin is installed, remove it — macOS uses only one.

**The model is white or some parts are missing textures.**
Textures are loaded from the paths stored inside the model, relative to the `.pmx` file. Click the orange label in the top-left corner to see which files are missing, and keep the model's texture folders next to it. DDS textures are not supported yet.

**Thumbnails still show the old icon.**
Run `qlmanage -r cache` in Terminal and reopen the Finder window.

**The model is very small, very large or off-centre.**
Double-click the view or press `F` to reset. Models with stray vertices far from the body are framed to include them; use zoom and pan to get closer.

**"PMX Viewer can't be opened" on first launch.**
Make sure you downloaded the DMG from the Releases page of this repository.

## Uninstall

1. Quit PMX Viewer and drag it from Applications to the Trash.
2. Optional: delete its settings folder `~/Library/Group Containers/<TeamID>.com.aniplot.pmxviewer`.
3. Run `qlmanage -r` in Terminal.

## Privacy and permissions

PMX Viewer works entirely offline and collects no data.

Quick Look extensions run in a sandbox, but a model's textures usually sit in folders next to it. The extensions therefore request read-only access to the disk. They read only the `.pmx` file you preview and the textures it refers to (at most two folders up from the model), and they write nothing except their own settings file. Because of this permission, PMX Viewer is distributed here rather than on the Mac App Store.

## License

PMX Viewer is released under the [PolyForm Noncommercial License 1.0.0](LICENSE.md). You may use, modify and share it for any noncommercial purpose — personal, hobby, research, education, or by charities and public institutions. Commercial use is not permitted.

Models you open with PMX Viewer keep their own licenses.
