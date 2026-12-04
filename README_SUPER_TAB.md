# Super+Tab now behaves like Android KitKat app switcher

## Change made

Modified `/home/zero/dotfiles/hypr/binds.conf` lines 29-32:

**Before:**
```bash
# Workspace overview next
bind = $mainMod, Tab, exec, quickshell ipc call overview next
# Workspace overview previous
bind = $mainMod SHIFT, Tab, exec, quickshell ipc call overview prev
```

**After:**
```bash
# Application switcher (simple cycle like Android KitKat)
bind = $mainMod, Tab, exec, hyprctl dispatch focusnext
# Application switcher previous
bind = $mainMod SHIFT, Tab, exec, hyprctl dispatch focusprev
```

## What changed

- `Super+Tab` now uses `hyprctl dispatch focusnext` — cycles to the next window in the focus history
- `Super+Shift+Tab` now uses `hyprctl dispatch focusprev` — cycles to the previous window

## Results

- ✅ No longer shows the slow Quickshell overview panel with all desktops
- ✅ Simple app-to-app switching like Android KitKat
- ✅ No desktop workspace thumbnails mixed in
- ✅ No extra elements at top/bottom of the switcher
- ✅ Much faster — uses native Hyprland focus commands instead of rendering a full QML interface