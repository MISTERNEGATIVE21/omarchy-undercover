# Omarchy Undercover (v8.9.0)

[![Omarchy Verified](https://img.shields.io/badge/omarchy-verified_plugin-00c853?style=flat-square&logo=archlinux)](https://github.com/MISTERNEGATIVE21/omarchy-undercover)
[![Version](https://img.shields.io/badge/version-v8.9.0-blue?style=flat-square)](https://github.com/MISTERNEGATIVE21/omarchy-undercover/releases/tag/v8.9.0)
[![Omarchy](https://img.shields.io/badge/omarchy-4.5%20%7C%204.6%2B%20(Qt%206.12)-89b4fa?style=flat-square)](https://omarchy.org)
[![Compositor](https://img.shields.io/badge/compositor-Hyprland-00f2fe?style=flat-square)](https://hyprland.org)
[![Engine](https://img.shields.io/badge/engine-Quickshell%20%7C%20Waybar-ff2d55?style=flat-square)](https://github.com/MISTERNEGATIVE21/omarchy-undercover)
[![Security Policy](https://img.shields.io/badge/security-policy-informational?style=flat-square&logo=shield)](SECURITY.md)
[![License](https://img.shields.io/badge/license-GPL--3.0--or--later-green?style=flat-square)](LICENSE)

![Omarchy Undercover Preview](preview.png)

A complete, non-destructive desktop camouflage suite for [Omarchy](https://omarchy.org) Hyprland. Switch cleanly between **Apple macOS**, **Windows 11 Fluent**, and your exact **Omarchy** desktop on demand—without losing custom plugins, bar positions, or compositor config.

---

## Highlights

- **Omarchy 4.5 / 4.6+ (Qt 6.12) Ready** — Uses `import qs.Commons as Commons` and qualified `Commons.Color.*` across the plugin and macOS bar widgets so nothing collides with Qt 6.12's `QtQuick.Color`.
- **Non-Destructive Round-Trips** — Snapshots `~/.config/omarchy/shell.json` to `${XDG_STATE_HOME}/omarchy/undercover/previous_shell.json` and only the specific config files modified by camouflage (`waybar/{config.jsonc,style.css}`, `fontconfig/fonts.conf`, `gtk-3.0/{settings.ini,gtk.css,gtk-dark.css}`, `gtk-4.0/{settings.ini,gtk.css,gtk-dark.css}`, `xsettingsd/xsettingsd.conf`, `~/.gtkrc-2.0`) to `previous_configs/` on every switch away from Omarchy (never overwritten while disguised). Restoring uses exact shipped widget ID matching in `.bar.layout`, preserving unrelated third-party plugins (even those containing `mac-` or `win11-`), `disabledPlugins`, bar transparency/position, and untouched desktop directories.
- **Smooth Mode Transition Overlay** — Fullscreen multi-monitor Quickshell overlay (`WlrLayer.Overlay`) with mode-matched calming messages and spinners for Windows 11, macOS (dark/light), and Omarchy revert, hiding bar/dock teardown and Hyprland reload flicker while deduplicating revert reloads.
- **Reliable Window Controls & Minimize** — XDG-aware `mac-mode.lua` and `windows-mode.lua` Hyprbars configuration with single-registration guards (authentic left-aligned macOS traffic lights and right-aligned Windows 11 controls), GTK3/GTK4/Libadwaita traffic light CSS deployment, and explicit `minimize`/`restore` semantics interoperable with `omarchy-minimized-from-<ws>` tags.
- **Safe Installer & Uninstaller** — Checks ownership before touching `~/.local/bin` (preserving existing user scripts, foreign symlinks, and directories) and skips internal helpers (`common.sh`, `bump-version`). Uninstall never replaces whole desktop config directories with old backups, preserves live configs when already in Omarchy mode, removes only undercover-owned symlinks, and keeps backups unless `--purge` is passed.
- **Reliable Apple macOS Dock** — Native Quickshell floating dock with responsive scaling, magnification, active indicators, fullscreen hiding, and explicit `FileView` fallback loading so stale plugin-directory state never quits or overrides the dock.
- **Apple macOS Mode** — Latest official Apple macOS light & dark wallpapers, frosted top menu bar, global app menu, Control Center, Stage Manager with live `ScreencopyView` thumbnails, Spotlight, Hidden Bar, and Apple Aerial looping video screen savers.
- **Windows 11 Fluent** — Centered Mica taskbar (or transparent glass preset), Start menu, Action Center, Task View, Snap Assist, live weather flyout, and Segoe UI styling.
- **Stock Dock & Lock Safety** — Hides `omarchy.dock` while disguised and restores its previous enabled/disabled state on return. `omarchy.lock` and `omarchy.idle` always remain active as the compositor security boundary.
- **Reload-Loop Free & XDG Isolated** — Runtime state and user config live outside the watched plugin directory (`${XDG_STATE_HOME}/omarchy/undercover/` and `${XDG_CONFIG_HOME}/omarchy-undercover/`), with direct Hyprland Lua dispatch (`hl.dsp.focus`) for zero idle daemon overhead.
- **Dual Backend** — Native Quickshell (`omarchy-shell`) on Omarchy 4.0+ with Waybar fallback for legacy setups.

---

## Screenshots

### Apple macOS Mode

| Dark | Light |
| :---: | :---: |
| [![macOS Dark](assets/screenshots/MacOS_Dark.png)](assets/screenshots/MacOS_Dark.png) | [![macOS Light](assets/screenshots/MacOS_Light.png)](assets/screenshots/MacOS_Light.png) |
| *Frosted menu bar, Control Center, and dynamic floating dock* | *Daylight frosted menu bar, light dock, and bright wallpaper* |

### Windows 11 Fluent Mode

| Dark | Light |
| :---: | :---: |
| [![Windows 11 Dark](assets/screenshots/Windows11_Dark.png)](assets/screenshots/Windows11_Dark.png) | [![Windows 11 Light](assets/screenshots/Windows11_Light.png)](assets/screenshots/Windows11_Light.png) |
| *Centered taskbar, Start menu, live weather, and dark Bloom wallpaper* | *Daylight acrylic taskbar with Segoe UI styling* |

| Transparent Taskbar |
| :---: |
| [![Windows 11 Transparent Taskbar](assets/screenshots/Windows11_Transparent.png)](assets/screenshots/Windows11_Transparent.png) |
| *Zero-border glass taskbar with floating centered icons* |

---

## Installation

### Standard Omarchy Plugin Install (Recommended)

```bash
omarchy plugin add https://github.com/MISTERNEGATIVE21/omarchy-undercover.git --enable --yes
~/.config/omarchy/plugins/omarchy-undercover/install.sh
```

Pick the status bar widget placement directly when running `install.sh`:

```bash
~/.config/omarchy/plugins/omarchy-undercover/install.sh --left      # Left section
~/.config/omarchy/plugins/omarchy-undercover/install.sh --middle    # Center section
~/.config/omarchy/plugins/omarchy-undercover/install.sh --right     # Right section (default)
```

`install.sh` safely symlinks undercover executables into `~/.local/bin` (preserving any existing user scripts or foreign symlinks and skipping internal helpers), registers the dynamic Hyprland toggle shortcut (`SUPER + ALT + U`), initializes user settings in `~/.config/omarchy-undercover/settings.conf`, and places the bar widget.

Change widget placement anytime:

```bash
omarchy-undercover --bar-position <left|middle|right>
```

---

## Usage

### Bar Widget

| Action | Behavior |
| :--- | :--- |
| **Left-Click** | Open the Undercover Control Center panel |
| **Right-Click** | Cycle macOS → Windows 11 → Omarchy |
| **Middle-Click** | Toggle between active disguise and Omarchy |
| **Scroll** | Step through presets |

### CLI

```bash
omarchy-undercover -mac                # Apple macOS (Dark)
omarchy-undercover -mac-light          # Apple macOS (Light)
omarchy-undercover -w11                # Windows 11 Fluent (Dark)
omarchy-undercover -w11-light          # Windows 11 Fluent (Light)
omarchy-undercover --toggle            # Toggle disguise ↔ Omarchy
omarchy-undercover --disable           # Return to previous Omarchy snapshot
omarchy-undercover --restore           # Force restore from install-time baseline
omarchy-undercover --status            # Show active mode, backend, and bar slot
omarchy-undercover --verify            # Verify installation & config integrity

omarchy-mac-stagemanager --toggle      # Toggle macOS Stage Manager
omarchy-mac-screensaver --preview      # Preview Apple Aerial screensaver
```

---

## Keyboard Shortcuts

Core Omarchy bindings (such as <kbd>Super</kbd> + <kbd>W</kbd> to close windows) are protected from collisions. Customize bindings in **Settings → Shortcuts**.

### Global
| Shortcut | Action |
| :--- | :--- |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>U</kbd> | Toggle Undercover mode |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>B</kbd> | Toggle edge auto-hide |

### Apple macOS Mode
| Shortcut | Action |
| :--- | :--- |
| <kbd>Super</kbd> + <kbd>Space</kbd> | Spotlight Search |
| <kbd>Super</kbd> + <kbd>Tab</kbd> | Mission Control / Stage Manager |
| <kbd>Super</kbd> + <kbd>N</kbd> | Notifications & Widgets |
| <kbd>Super</kbd> + <kbd>,</kbd> | System Settings |
| <kbd>Super</kbd> + <kbd>E</kbd> | Finder |
| <kbd>Super</kbd> + <kbd>M</kbd> | Minimize active window |
| <kbd>Super</kbd> + <kbd>D</kbd> | Show Desktop |
| <kbd>Super</kbd> + <kbd>Q</kbd> | Quit active window |
| <kbd>Super</kbd> + <kbd>Ctrl</kbd> + <kbd>Q</kbd> | Lock screen |
| <kbd>Super</kbd> + <kbd>Ctrl</kbd> + Arrows | Tile left / right / zoom |

### Windows 11 Fluent Mode
| Shortcut | Action |
| :--- | :--- |
| <kbd>Super</kbd> / <kbd>Super</kbd> + <kbd>Space</kbd> | Start Menu |
| <kbd>Super</kbd> + <kbd>E</kbd> | File Explorer |
| <kbd>Super</kbd> + <kbd>Tab</kbd> | Task View |
| <kbd>Super</kbd> + <kbd>A</kbd> | Quick Settings / Action Center |
| <kbd>Super</kbd> + <kbd>N</kbd> | Notifications |
| <kbd>Super</kbd> + <kbd>Alt</kbd> + <kbd>W</kbd> | Widgets Board |
| <kbd>Super</kbd> + <kbd>I</kbd> | Settings |
| <kbd>Super</kbd> + <kbd>D</kbd> | Show Desktop |
| <kbd>Super</kbd> + <kbd>Z</kbd> | Snap Assist |
| <kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>S</kbd> | Snipping Tool |
| <kbd>Super</kbd> + <kbd>V</kbd> | Clipboard History |
| <kbd>Alt</kbd> + <kbd>F4</kbd> | Close active window |
| <kbd>Super</kbd> + Arrows | Snap window halves / maximize |

---

## Configuration & File Layout

All mutable user configuration and state live outside the plugin directory:

| Path | Purpose |
| :--- | :--- |
| `${XDG_CONFIG_HOME:-~/.config}/omarchy-undercover/settings.conf` | User settings (mode, flavor, dock, taskbar, autohide, shortcut) |
| `${XDG_STATE_HOME:-~/.local/state}/omarchy/undercover/state` | Active mode (`omarchy`, `mac-dark`, `mac-light`, `win11-dark`, `win11-light`) |
| `${XDG_STATE_HOME:-~/.local/state}/omarchy/undercover/previous_shell.json` | Snapshot of your latest Omarchy `shell.json` taken when switching away |
| `${XDG_STATE_HOME:-~/.local/state}/omarchy/undercover/backups/` | Install-time baseline backup (used by `--restore`) |
| `~/.local/state/omarchy/toggles/hypr/undercover.lua` | Hot-reloaded Hyprland toggle bindings and rules |

Example `settings.conf`:

```ini
MODE=omarchy
THEME_VARIANT=dark
SHELL_BACKEND=auto

ENABLE_MAC_DOCK=true
DOCK_SIZE=44
DOCK_MAX_ITEMS=24
DOCK_TRANSPARENCY=76

TASKBAR_ALIGNMENT=center
WIN11_TRANSPARENCY=false
AUTOHIDE=false
DISGUISE_PERSISTENT=false
BIND_UNDERCOVER_TOGGLE=SUPER + ALT + U
```

Pinned dock/taskbar apps are configured in `defaults.json`.

---

## Repository Overview

| Path | Description |
| :--- | :--- |
| `manifest.json` | Omarchy Plugin Manifest Schema v1 (`bar-widget`, `panel`, `service`) |
| `Widget.qml` | Multi-state bar switcher widget (Qt 6.12 `Commons.Color` safe) |
| `Panel.qml` | Control Center flyout with dynamic flavor display and quick actions |
| `Service.qml` | Background service for screensaver idle monitor and IPC endpoints |
| `MacScreensaverOverlay.qml` | Wayland overlay playing looping Apple Aerial video |
| `configs/quickshell/` | Standalone macOS/Windows docks, flyouts, settings, and Stage Manager |
| `widgets/` | Modular macOS and Windows 11 top bar / taskbar widgets |
| `scripts/` | CLI switcher, dock/flyout launchers, wallpaper, audio, and window helpers |
| `tests/` | Automated checks for restore, plugin preservation, security, and modes |
| `install.sh` / `uninstall.sh` | Installer with bar placement flags and clean uninstaller |

---

## Requirements

- **Omarchy Linux** (4.0+ Quattro; tested with 4.5 / 4.6+ on Qt 6.12)
- **Hyprland** (Wayland compositor)
- **Quickshell** (`omarchy-shell`) or **Waybar** (fallback)
- **Folio** (built-in Omarchy file manager) and **jq**, **PipeWire / WirePlumber** (`wpctl`), **NetworkManager** (`nmcli`), **BlueZ** (`bluetoothctl`)
- Optional: **Rofi-Wayland**

---

## Uninstall

```bash
omarchy-undercover --uninstall
omarchy plugin disable omarchy-undercover
omarchy plugin remove omarchy-undercover
```

`--uninstall` restores pre-camouflage state only if a disguise is currently active, removes only undercover-owned `~/.local/bin` symlinks and `omarchy-undercover` entries in `shell.json`, leaves untouched desktop config directories intact, and preserves historical backups (`${XDG_STATE_HOME}/omarchy/undercover/backups`). Use `omarchy-undercover --purge` to also delete backups, plugin settings, downloaded media, and the plugin directory.

---

## Security & Community

- Strict `Text.PlainText` rendering on external SSIDs, Bluetooth names, audio descriptors, and window titles.
- Canonical XDG icon token validation preventing path traversal and untrusted image decoding.
- `omarchy.lock` and `omarchy.idle` are never disabled or shadowed.
- See [SECURITY.md](SECURITY.md), [CONTRIBUTING.md](CONTRIBUTING.md), and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

---

## Credits

Created and maintained by **misternegative21** ([@MISTERNEGATIVE21](https://github.com/MISTERNEGATIVE21)), with inspiration and integrated foundations from:
- **crmne** — [omarchy-hyprmoncfg](https://github.com/crmne/omarchy-hyprmoncfg) (multi-monitor management)
- **twiking** — [omasettings](https://github.com/twiking/omasettings) (settings architecture)
- **ssupt** — [omarchy-audio-control](https://github.com/ssupt/omarchy-audio-control) (PipeWire/WirePlumber audio daemon & mixer)
- **Omarchy**, **Hyprland**, and **Quickshell** communities.

---

## License

Copyright (C) 2026 misternegative21 <supergogetavegito21@gmail.com>

Licensed under the GNU General Public License v3.0 or later ([GPL-3.0-or-later](LICENSE)).
