# Keybindings

All keybindings are centralized in [`binds.conf`](file:///home/zero/.config/hypr/binds.conf). The primary modifier key is `SUPER` (`$mainMod`).

---

## Applications and System

| Shortcut | Action | Target / Command |
| :--- | :--- | :--- |
| `SUPER + Enter` | Open terminal | [`$terminal` (kitty)](../terminals/kitty.md) |
| `SUPER + SHIFT + Enter` | Open floating terminal | `[float] $terminal` |
| `SUPER + E` | Open file manager | `nautilus` |
| `SUPER + Space` | Application launcher | `scripts/toggle-menu` ([Quickshell Launcher](../quickshell/launcher.md)) |
| `SUPER + Q` | Close active window | `killactive` |
| `SUPER + SHIFT + R` | Reload Hyprland config | `hyprctl reload` |
| `SUPER + L` | Lock screen | [`hyprlock`](hyprlock.md) |
| `SUPER + P` | Display layout editor | `nwg-displays` |
| `SUPER + X` | Launch app as root | `scripts/sudo-launcher` |
| `SUPER + SHIFT + =` | Increase window gaps | `scripts/gaps up` |
| `SUPER + SHIFT + -` | Decrease window gaps | `scripts/gaps down` |

---

## Screen Capture and Recording

| Shortcut | Action | Tool / Helper Script |
| :--- | :--- | :--- |
| `Print` | Fullscreen screenshot | `scripts/screenshot` (saves to disk + copies to clipboard) |
| `SUPER + S` | Capture selected area | `scripts/screenshot area` |
| `SUPER + SHIFT + O` | Optical Character Recognition (OCR) | `scripts/ocr` (extracts text to clipboard) |
| `SUPER + ALT + R` | Toggle screen recording | `scripts/record` (saves MP4 with audio) |

---

## Quickshell and Desktop Overlays

| Shortcut | Action | IPC Command | Reference |
| :--- | :--- | :--- | :--- |
| `SUPER + Tab` | Application switcher (next window) | `qs ipc call appswitcher next` | [Control Center](../quickshell/index.md) |
| `SUPER + SHIFT + Tab` | Application switcher (previous window) | `qs ipc call appswitcher prev` | [Control Center](../quickshell/index.md) |
| `CTRL + ALT + Del` | Power menu | `quickshell ipc call powermenu toggle` | [Control Center](../quickshell/index.md) |
| `SUPER + W` | Wallpaper picker | `quickshell ipc call wallpaper toggle` | [Wallpaper Engine](../quickshell/wallpapers.md) |
| `SUPER + V` | Clipboard history | `quickshell ipc call clipboard toggle` | [Clipboard Manager](../quickshell/clipboard.md) |
| `SUPER + M` | Music player | `quickshell ipc call miniplayer toggle` | [Music Player](../quickshell/launcher.md#5-unified-mpris-music-player-mode-music) |
| `F1` | Shortcut cheatsheet overlay | `quickshell ipc call shortcuts toggle` | [Shortcuts Overlay](../quickshell/shortcuts-overlay.md) |

---

## Screen Filters and Shaders

| Shortcut | Applied Shader | Helper Script | Reference |
| :--- | :--- | :--- | :--- |
| `SUPER + B` | Toggle active shader ON / OFF | `scripts/filter toggle` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 1` | Vintage Sepia | `scripts/filter sepia` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 2` | Black & White | `scripts/filter bw` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 3` | Film Noir | `scripts/filter noir` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 4` | Aged Vintage | `scripts/filter vintage` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 5` | Vivid Colors | `scripts/filter vivid` | [GLSL Shaders](shaders.md) |
| `SUPER + CTRL + 0` | Disable shaders | `scripts/filter off` | [GLSL Shaders](shaders.md) |

---

## Related Documentation

* [Hyprland Architecture](index.md): Modular setup, display configuration, and startup daemons.
* [GLSL Screen Shaders](shaders.md): Detailed visual descriptions of all compositor color filters.
* [Screen Locking & Idle](hyprlock.md): Hyprlock security, PAM authentication, and Hypridle power states.
* [Quickshell Application Launcher](../quickshell/launcher.md): Unified floating app launcher, modes, and mini music player.
* [Kitty Terminal](../terminals/kitty.md): Default terminal emulator, font choice, and palette reload.
* [Alacritty Terminal](../terminals/alacritty.md): Secondary terminal emulator sharing the same visual settings.
* [Quickshell Overview](../quickshell/index.md): Desktop control center and reactive Wayland widgets.
