#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WALLPAPER="${1:-}"
MODE="${2:-}"
TYPE="${3:-}"
STATE_FILE="$HOME/.config/themes/current/wallpaper"
MODE_FILE="$HOME/.config/themes/current/mode"
TYPE_FILE="$HOME/.config/themes/current/scheme_type"

if [[ -z "$WALLPAPER" && -f "$STATE_FILE" ]]; then
    WALLPAPER="$(<"$STATE_FILE")"
fi

if [[ -z "$MODE" ]]; then
    if [[ -f "$MODE_FILE" ]]; then
        MODE="$(<"$MODE_FILE")"
    else
        MODE="dark"
    fi
fi

if [[ -z "$TYPE" ]]; then
    if [[ -f "$TYPE_FILE" ]]; then
        TYPE="$(<"$TYPE_FILE")"
    else
        TYPE="scheme-vibrant"
    fi
fi

if [[ -z "$WALLPAPER" || ! -f "$WALLPAPER" ]]; then
    echo "Wallpaper not found: ${WALLPAPER:-<empty>}" >&2
    exit 1
fi

mkdir -p "$HOME/.config/themes/current"
printf '%s\n' "$WALLPAPER" > "$STATE_FILE"
printf '%s\n' "$MODE" > "$MODE_FILE"
printf '%s\n' "$TYPE" > "$TYPE_FILE"

CONTRAST="-0.25"
if [[ "$MODE" == "light" ]]; then
    CONTRAST="0.15"
fi

matugen image "$WALLPAPER" \
    --config "$HOME/.config/matugen/config.toml" \
    -t "$TYPE" --contrast "$CONTRAST" \
    --mode "$MODE" --source-color-index 0 --quiet

hyprctl reload 2>/dev/null || true
pkill -SIGUSR2 waybar 2>/dev/null || true
# Alacritty watches the generated import and reloads its colors automatically.

# Keep the generated outputs in sync with the palette consumed by Quickshell.
printf '%s\n' "matugen" > "$HOME/.config/quickshell/current-theme"
qs ipc call theme setTheme "matugen" 2>/dev/null || true
qs ipc call theme reload 2>/dev/null || true

# Sync GTK color-scheme and force reload of gtk.css
if [[ "$MODE" == "light" ]]; then
    TARGET_GTK_THEME="custom-light"
    TARGET_ICON_THEME="Papirus-Matugen-Light"
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-light' 2>/dev/null || true
else
    TARGET_GTK_THEME="custom-dark"
    TARGET_ICON_THEME="Papirus-Matugen-Dark"
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
fi
gsettings set org.gnome.desktop.wm.preferences button-layout ":" 2>/dev/null || true
# Update GTK settings.ini files
for ver in gtk-3.0 gtk-4.0; do
    mkdir -p "$HOME/.config/$ver"
    cat > "$HOME/.config/$ver/settings.ini" << EOF
[Settings]
gtk-theme-name=$TARGET_GTK_THEME
gtk-icon-theme-name=$TARGET_ICON_THEME
gtk-cursor-theme-name=Bibata-Material-Slate-Light
gtk-cursor-theme-size=24
gtk-application-prefer-dark-theme=$([[ "$MODE" == "light" ]] && echo "0" || echo "1")
gtk-decoration-layout=:
EOF
done

# Toggle theme name briefly to trigger GTK stylesheet re-read in running apps
gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita' 2>/dev/null || true
gsettings set org.gnome.desktop.interface gtk-theme "$TARGET_GTK_THEME" 2>/dev/null || true
# Toggle icon theme briefly to trigger folder color re-read in running apps
gsettings set org.gnome.desktop.interface icon-theme 'Adwaita' 2>/dev/null || true
gsettings set org.gnome.desktop.interface icon-theme "$TARGET_ICON_THEME" 2>/dev/null || true

# Refresh Nautilus (GNOME Files) only when no window is open (idle background daemon),
# so active file copies/operations are never interrupted, then pre-warm the service
# so the next launch is instant instead of a slow cold start.
if pgrep -x nautilus >/dev/null 2>&1; then
    if ! command -v hyprctl >/dev/null 2>&1 || ! hyprctl clients 2>/dev/null | grep -q "class: org.gnome.Nautilus"; then
        nautilus -q 2>/dev/null || true
        nohup nautilus --gapplication-service </dev/null >/dev/null 2>&1 &
    fi
fi

# Refresh Spicetify theme colors in background if active theme is matugen
SPICETIFY_BIN="$(which spicetify 2>/dev/null || echo "$HOME/.spicetify/spicetify")"
if [[ -x "$SPICETIFY_BIN" ]] && [[ -f "$HOME/.config/spicetify/config-xpui.ini" ]] && grep -q "current_theme *= *matugen" "$HOME/.config/spicetify/config-xpui.ini" 2>/dev/null; then
    (
        exec 9>/tmp/spicetify-apply.lock
        flock -w 15 9 || exit 0
        if pgrep -x spotify >/dev/null 2>&1; then
            # Spotify is running: refresh styles and restart cleanly so CSS never loads half-baked
            "$SPICETIFY_BIN" refresh >/dev/null 2>&1 || "$SPICETIFY_BIN" apply >/dev/null 2>&1 || true
        else
            # Clean stale Chromium Singleton locks if Spotify is not running
            rm -f "$HOME/.cache/spotify/SingletonLock" "$HOME/.cache/spotify/SingletonCookie" "$HOME/.cache/spotify/SingletonSocket" 2>/dev/null || true
            "$SPICETIFY_BIN" refresh -n >/dev/null 2>&1 || "$SPICETIFY_BIN" apply -n >/dev/null 2>&1 || true
        fi
    ) &
fi

# Refresh wallpaper thumbnails after the color/theme change has been applied.
if [[ -x "$HOME/.config/themes/update-wallpaper-cache.sh" ]]; then
    "$HOME/.config/themes/update-wallpaper-cache.sh" 2>/dev/null || true
fi
