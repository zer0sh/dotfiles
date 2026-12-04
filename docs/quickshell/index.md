# Quickshell & Control Center

Quickshell is the Wayland-native QML widget framework driving this desktop environment. It provides a One UI inspired control center featuring translucent cards, rounded pill toggles, and reactive sliders on top of the [Hyprland compositor](../hyprland/index.md).

---

## Modules Overview

* **Control Center (`modules/controlcenter/`):**
  * **Floating Card Architecture:** Centered floating glass card (`topMargin: shelfHeight + 14`, `radius: 28`, `border.width: 1.5`) with smooth spring emergence and click-outside dim backdrop.
  * **Layout Architecture:** Balanced two-column grid featuring a left widgets column (Analog Clock, Music Player, Weather) and a right control matrix (`4x3` circular quick toggle grid alongside 3 circular sliders for Audio, Mic, and Screen brightness).
  * **Live Telemetry on Toggles:** Wi-Fi and Bluetooth circular toggles dynamically display the active network SSID and connected Bluetooth device name (`bluetoothctl devices Connected`).
  * **Orbital Radar Submenus (`WifiSection.qml`, `BluetoothSection.qml`):** Concentric orbital radar views with active telemetry cards and persistent preferences.
  * **Energy & Performance Dashboard (`BatterySection.qml`):** Hardware battery metrics and power profile presets (Power Saver, Balanced, Performance).
  * **Waybar Sync:** Bidirectional state sync between quick toggles and Waybar status indicators via POSIX signals (`SIGRTMIN+11`).
* **Unified Top-Right Drawers (`BaseDrawerPanel.qml`, `modules/notifications/`, `modules/clipboard/`):**
  * Shared floating top-right drawer base (`radius: 24`, `topMargin: shelfHeight + 14`, `rightMargin: 16`, `width: 360px`) with unified header, optional search bar, and capsule "Clear all" action button.
  * **Notifications (`NotificationCenter.qml`, `NotificationToastLayer.qml`):** Native DBus notification server (`org.freedesktop.Notifications`) with independent floating toast cards and top-right notification center (`qs ipc call notifications toggle`).
  * **Clipboard Manager (`ClipboardPanel.qml`):** Real-time `cliphist` text & image history (`SUPER + V`, `qs ipc call clipboard toggle`) with fuzzy search and instant copy.
* **DeskClock & Calendar (`modules/deskclock/`, `modules/calendar/`):**
  * Ambient desktop clock surface with battery progress and expandable monthly calendar gadget.
* **Unified Application Launcher & Mini Music Player (`modules/launcher/`):**
  * Floating bottom launcher (`SUPER + Space`, `qs ipc call launcher toggle`) replacing Wofi completely, using circular capsule geometry (`radius: height / 2`) and concentric selection halos.
  * **Mini Music Player (`/music` or `SUPER + M`):** Non-modal floating controller featuring an animated irregular waveform progress bar (`waveRow`), album art, and Material Symbols playback controls.
  * Powers Application Drawer, Command Actions (`/`), Wallpaper Carousel (`/wallpaper`), Theme Carousel (`/theme`), Shader Carousel (`/shader`), and Desktop Gadgets (`/gadgets`).
* **Keyboard Shortcuts Overlay (`modules/shortcuts/`):**
  * Wayland-native cheat sheet modal triggered via `F1` featuring live search, circular capsule category pills, keycap badges, and two-column shortcut cards parsed from `binds.conf`. Detailed in the [Keyboard Shortcuts Guide](shortcuts-overlay.md).
* **System Settings & Weather (`modules/settings/`):**
  * Floating Material Design 3 modal dialog accessible via Control Center or `qs ipc call settings open`.
  * Includes **Profile**, **Theme & Style**, **System** (power profiles, live brightness & Hyprland gaps sliders, Night Light/Caffeine/DND toggles, service restarts, cache cleanup), **Lock Screen** (`hypridle`), **Weather & Location**, and **About**. Detailed in the [System Settings & Weather Guide](settings.md).

---

## Dynamic Palette Integration

Quickshell widgets consume Material Design 3 tokens generated dynamically by [Matugen](../apps/matugen.md):

* **Token source:** `~/.config/themes/current/palette.json`
* **Theme loader:** `Theme.qml` loads colors reactively, allowing instantaneous UI repaints when wallpapers change without restarting the shell.
* **Semantic roles:** Surface containers, primary accents, text variants, and outline borders are mapped directly to QML elements.

---

## Validation and Live Reload

To validate QML syntax or restart Quickshell without crashing your Wayland session:

```bash
# Validate QML syntax without restarting
~/.config/quickshell/restart-quickshell.sh --validate

# Restart Quickshell live
~/.config/quickshell/restart-quickshell.sh
```

---

## Related Documentation

* [Keyboard Shortcuts Overlay](shortcuts-overlay.md): Wayland modal cheat sheet, circular category pills, and live search.
* [Desktop Notifications](notifications.md): Floating notification toasts and top-right drawer history.
* [On-Screen Displays (OSD)](osd.md): Floating pill OSDs for volume, brightness, mic, status, and music.
* [Application Launcher](launcher.md): Floating bottom launcher, mode router, and mini music player.
* [System Settings & Weather](settings.md): Configuration modal, live system controls, profile, and screen lock timers.
* [Wallpaper Engine](wallpapers.md): Ping-pong background switching and horizontal carousel.
* [Waybar Status Bar](../apps/waybar.md): Top status bar shell integrating with Quickshell notification signals and launcher.
* [Hyprland Architecture](../hyprland/index.md): Compositor startup hooks, autostart services, and display arrangements.
* [Hyprland Keybindings](../hyprland/keybinds.md): Global hotkeys for invoking Quickshell panels, toggles, and tools.
* [GLSL Screen Shaders](../hyprland/shaders.md): Shader pipeline controlled directly from the Control Center.
* [Matugen Theming Engine](../apps/matugen.md): Central theme generator populating `palette.json`.
* [Alacritty Terminal](../terminals/alacritty.md): Main terminal sharing font and color styling.
