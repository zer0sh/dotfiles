# Desktop Notifications & Toast Architecture

Quickshell implements a native notification daemon (`NotificationService.qml`), a floating toast presentation layer (`NotificationToastLayer.qml`), and a unified top-right notification drawer (`NotificationCenter.qml` built on `BaseDrawerPanel.qml`).

---

## Visual Reference

![Notifications Drawer](../assets/images/quickshell/notifications-toast.png)

---

## Design Parameters and Dynamics

All floating notification cards and drawers follow a unified floating geometry contract:

1. **Floating Cards & Top-Right Drawer:**
   * **Notification Toasts (`NotificationPopup.qml`):** Independent floating rounded cards (`radius: 24`, `border.width: 1.5`) stacked cleanly beneath Waybar (`topMargin: Root.Theme.shelfHeight + 14`) without concave shoulders.
   * **Notification Center (`NotificationCenter.qml`):** Top-right floating drawer (`BaseDrawerPanel`, `radius: 24`, `topMargin: shelfHeight + 14`, `rightMargin: 16`) with unified header, item count, and "Clear all" capsule button.
   * **Surface Finish:** Translucent dark glass (`Root.Theme.panelBg`) with semantic borders (`Root.Theme.panelBorder` normally, `Root.Theme.error` on critical urgency).
2. **Theming:** Colors, translucency, and accents are rendered dynamically using [Matugen Dynamic Palette Tokens](../apps/matugen.md#core-color-roles) (`_shelfBgColor`, `primary`, `textPrimary`, `textSecondary`).
3. **Entrance Animation (Emergence from Waybar):**
   * Encapsulated within a clipped viewport (`clip: true`) so notifications physically slide out from beneath Waybar.
   * Translates from `_slideY: -height` to `0` over 280 ms using `Easing.OutCubic` acceleration.
   * Fades in opacity from `0` to `1` over 200 ms using `Easing.OutQuad`.
4. **Queue Dynamics:** When a new notification arrives, it prepends to the stack (`insert(0)`) and fluidly pushes older active notifications downward using `move: Transition`.
5. **Dismissal Animation:** Gently moves upward (`to: -height`) and fades out (`opacity: 0`) before unmounting from the model.
6. **LayerShell Surface Lifecycle & Input Masking:**
   * **Dynamic Loader Lifecycle:** The `PanelWindow` is instantiated via a `Loader { active: toastModel.count > 0 }`. When no toasts are active, the surface is completely unmapped from the Wayland compositor, eliminating stale layer surfaces.
   * **Targeted Surface Dimensions:** Anchored at `anchors.top: true` with `implicitWidth: 440` and dynamic height (`Math.min(700, Root.Theme.shelfHeight + toastCol.implicitHeight + 40)`).
   * **Layer `Top`:** Placed on `WlrLayer.Top`, preventing pointer grabs and focus disruption on normal desktop windows.
   * **Input Masking:** Uses `mask: Region { item: toastWrapper }` to restrict mouse interaction strictly to active notification cards and their concave fillets. All surrounding monitor areas pass pointer events directly through to underlying windows.

---

## File Structure

```text
quickshell/
└── modules/
    ├── notifications/
    │   ├── NotificationService.qml      # DBus service (org.freedesktop.Notifications) & store
    │   ├── NotificationToastLayer.qml   # Floating toast window with concave fillets
    │   ├── NotificationPopup.qml        # Single toast card delegate with action buttons
    │   └── NotificationItem.qml         # Card delegate for notification drawer in Control Center
    └── controlcenter/
        └── ControlCenter.qml            # Contains the collapsible notification history drawer
```

---

## History & Control Center Integration

* **Collapsible Drawer:** Inside `ControlCenter.qml`, notifications are aggregated into an expandable section titled `Notifications • ( # )`.
* **Action Header:** Includes a rotating chevron (180° transition) to collapse or expand the feed, alongside a "Clear All" action button.
* **Waybar Sync:** `NotificationService.qml` syncs the unread notification count with Waybar via custom signals, dynamically updating the notification badge in the status bar.

---

## Battery & System Daemon Alerts

Low-level hardware alerts are monitored by `~/.config/hypr/scripts/battery-notify` (started via `autostart.conf`). The script emits native Quickshell Dynamic Island notifications:

* **Charger Connection:** `󰂄 Charger Connected`
* **Charger Disconnection:** `󰂃 Charger Disconnected`
* **Low Battery (20%):** `󰁺 Low Battery (20%)` (Normal urgency)
* **Critical Battery (10%):** `󰂎 Critical Battery (10%)!` (Critical urgency, rendered with Material Design 3 error red styling)

---

## Testing & Verification

Send test notifications from terminal:

```bash
# Standard normal notification
notify-send "System Update" "All packages are synchronized with upstream repositories."

# Critical urgency alert (renders with error accent)
notify-send -u critical "Warning" "Core temperature exceeded normal operating thresholds."

# Notification with action buttons
notify-send --action="reboot=Restart Now" "Reboot Required" "A new kernel was installed."
```

---

## Related Documentation

* [On-Screen Displays (OSD)](osd.md): Volume, brightness, and MPRIS track transition overlays.
* [Control Center](index.md): Quickshell One UI Control Center and notification drawer.
* [Waybar Status Bar](../apps/waybar.md): Top status bar geometry and dock alignment.
* [Matugen Theming](../apps/matugen.md): Dynamic color generation and token mapping.
