import Quickshell
import QtQuick
import Quickshell.Io

import "modules/powermenu" as PowerMenu
import "modules/controlcenter" as ControlCenter
import "modules/notifications" as Notifications
import "modules/clipboard" as Clipboard
import "modules/launcher" as Launcher
import "modules/osd" as Osd
import "modules/shortcuts" as Shortcuts
import "modules/deskclock" as DeskClock
import "modules/calendar" as Calendar
import "modules/background" as Background
import "modules/weathergadget" as WeatherGadget
import "modules/hardwarepulse" as HardwarePulse
import "modules/scratchpad" as Scratchpad
import "modules/dailyspark" as DailySpark
import "modules/appswitcher" as AppSwitcher
import "modules/mediaselector" as MediaSelector
import "modules/settings" as Settings

ShellRoot {
    id: root

    Component.onCompleted: {
        var _ = Notifications.NotificationService.count
        var _gm = GadgetsManager.availableGadgets
    }

    // Event-driven hardware connection watcher (D-Bus BlueZ/UPower + udev, zero polling)
    Process {
        id: deviceWatcherProc
        command: ["/home/zero/.config/quickshell/scripts/device-watcher.py"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var line = data.trim()
                if (line === "") return
                try {
                    var ev = JSON.parse(line)
                    if (ev && ev.summary) {
                        Notifications.NotificationService.pushLocalNotification(
                            ev.app || "System",
                            ev.summary,
                            ev.body || "Connected",
                            "NORMAL",
                            4500
                        )
                    }
                } catch (e) {}
            }
        }
    }

    FontLoader {
        source: "fonts/MaterialSymbolsRounded.ttf"
    }

    // --- Module Instances ---
    // Each component manages its own visibility and IPC handler internally.
    // Nothing auto-opens on startup.

    Background.Background {
        id: desktopBackground
        onRequestWallpaperPicker: appLauncher.openWallpapers()
    }

    GadgetDragGrid {
        id: gadgetDragGrid
    }

    PowerMenu.PowerMenu {
        id: powerMenu
    }

    AppSwitcher.AppSwitcher {
        id: appSwitcher
    }

    ControlCenter.ControlCenter {
        id: controlCenter
        powerMenuRef: powerMenu
    }

    // Eagerly instantiate NotificationService singleton
    readonly property var notifService: Notifications.NotificationService

    Notifications.NotificationToastLayer {
        id: notificationToasts
    }

    Notifications.NotificationCenter {
        id: notificationCenter
    }

    Clipboard.ClipboardPanel {
        id: clipboardPanel
    }

    Launcher.Launcher {
        id: appLauncher
        backgroundRef: desktopBackground
    }

    Osd.VolumeOsd {
        id: volumeOsd
    }

    Osd.BrightnessOsd {
        id: brightnessOsd
    }

    Osd.MicOsd {
        id: micOsd
    }

    Osd.StatusOsd {
        id: statusOsd
        controlCenterRef: controlCenter
    }

    Osd.MusicOsd {
        id: musicOsd
        miniPlayerRef: appLauncher
    }

    Osd.CameraOsd {
        id: cameraOsd
    }

    Osd.RecordingIndicator {
        id: recordingIndicator
    }

    Shortcuts.ShortcutsOverlay {
        id: shortcutsOverlay
    }

    DeskClock.DeskClock {
        id: deskClock
    }

    Calendar.Calendar {
        id: calendar
    }

    WeatherGadget.WeatherGadget {
        id: weatherGadget
    }

    HardwarePulse.HardwarePulse {
        id: hardwarePulse
    }

    Scratchpad.Scratchpad {
        id: scratchpad
    }

    DailySpark.DailySpark {
        id: dailySpark
    }

    MediaSelector.MediaSelector {
        id: mediaSelector
    }

    Settings.SettingsWindow {
        id: settingsWindow
    }

    // --- Mutual Exclusivity ---

    Connections {
        target: powerMenu
        function onMenuOpenChanged() {
            if (powerMenu.menuOpen) {
                controlCenter.panelVisible = false;
                appLauncher.panelVisible = false;
                clipboardPanel.panelVisible = false;
                notificationCenter.panelVisible = false;
                settingsWindow.visible = false;
            }
        }
    }

    Connections {
        target: controlCenter
        function onPanelVisibleChanged() {
            if (controlCenter.panelVisible) {
                powerMenu.menuOpen = false;
                appLauncher.panelVisible = false;
                clipboardPanel.panelVisible = false;
                notificationCenter.panelVisible = false;
                settingsWindow.visible = false;
            }
        }
        function onSettingsClicked() {
            controlCenter.panelVisible = false;
            settingsWindow.visible = true;
        }
    }

    Connections {
        target: appLauncher
        function onPanelVisibleChanged() {
            if (appLauncher.panelVisible) {
                powerMenu.menuOpen = false;
                controlCenter.panelVisible = false;
                clipboardPanel.panelVisible = false;
                notificationCenter.panelVisible = false;
                settingsWindow.visible = false;
            }
        }
    }

    Connections {
        target: clipboardPanel
        function onPanelVisibleChanged() {
            if (clipboardPanel.panelVisible) {
                powerMenu.menuOpen = false;
                controlCenter.panelVisible = false;
                appLauncher.panelVisible = false;
                notificationCenter.panelVisible = false;
                settingsWindow.visible = false;
            }
        }
    }

    Connections {
        target: notificationCenter
        function onPanelVisibleChanged() {
            if (notificationCenter.panelVisible) {
                powerMenu.menuOpen = false;
                controlCenter.panelVisible = false;
                appLauncher.panelVisible = false;
                clipboardPanel.panelVisible = false;
                settingsWindow.visible = false;
            }
        }
    }

    Connections {
        target: settingsWindow
        function onVisibleChanged() {
            if (settingsWindow.visible) {
                powerMenu.menuOpen = false;
                controlCenter.panelVisible = false;
                appLauncher.panelVisible = false;
                clipboardPanel.panelVisible = false;
                notificationCenter.panelVisible = false;
            }
        }
    }

}
