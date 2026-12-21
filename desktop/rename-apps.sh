#!/usr/bin/env bash
# MangoOS: show apps under their macOS names (Konsole -> Terminal, ...).
#
# Writes per-user launcher overrides in ~/.local/share/applications, which
# take precedence over the system ones. Runs at every login (see
# /etc/xdg/autostart/mangoos-rename-apps.desktop) so overrides follow app
# updates. Launchers the user created or edited themselves (no MangoOS
# marker) are never touched. Set MANGOOS_RENAME_APPS=0 to turn it off.
set -euo pipefail

[[ "${MANGOOS_RENAME_APPS:-1}" == "0" ]] && exit 0

USER_APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
MARKER="X-MangoOS-Renamed=true"

declare -A NAMES=(
    [org.gnome.Nautilus]="Pantry"
    [org.kde.konsole]="Terminal"
    [org.kde.gwenview]="Photos"
    [org.kde.kwrite]="TextEdit"
    [org.kde.kcalc]="Calculator"
    [org.kde.okular]="Preview"
    [org.kde.haruna]="QuickTime Player"
    [org.kde.ark]="Archive Utility"
    [org.kde.spectacle]="Screenshot"
    [org.kde.plasma-systemmonitor]="Activity Monitor"
    [org.kde.kinfocenter]="System Information"
    [org.gnome.DiskUtility]="Disk Utility"
)

# System locations in XDG precedence order (user dir excluded on purpose).
SEARCH=(
    /var/lib/flatpak/exports/share/applications
    /usr/local/share/applications
    /usr/share/applications
)

mkdir -p "$USER_APPS"
changed=0
for id in "${!NAMES[@]}"; do
    target="$USER_APPS/$id.desktop"
    # Leave launchers the user owns alone.
    if [[ -e "$target" ]] && ! grep -qx "$MARKER" "$target"; then
        continue
    fi
    src=""
    for dir in "${SEARCH[@]}"; do
        [[ -f "$dir/$id.desktop" ]] && { src="$dir/$id.desktop"; break; }
    done
    if [[ -z "$src" ]]; then
        # App removed: drop our stale override.
        [[ -e "$target" ]] && { rm -f "$target"; changed=1; }
        continue
    fi
    tmp="$(mktemp "$USER_APPS/.mangoos.XXXXXX")"
    # Rename only the main [Desktop Entry] name; drop its translations so the
    # macOS name shows in every language. Action sections keep their names.
    # With MangoOS's own Pantry installed, Nautilus stays only as a helper.
    hide=0
    [[ "$id" == org.gnome.Nautilus ]] && command -v mangoos-pantry >/dev/null && hide=1
    awk -v name="${NAMES[$id]}" -v marker="$MARKER" -v hide="$hide" '
        /^\[/ { section = $0 }
        section == "[Desktop Entry]" && /^Name=/      { print "Name=" name; next }
        section == "[Desktop Entry]" && /^Name\[/     { next }
        section == "[Desktop Entry]" && $0 == marker  { next }
        section == "[Desktop Entry]" && hide == 1 && /^NoDisplay=/ { next }
        { print }
        section == "[Desktop Entry]" && /^\[Desktop Entry\]$/ { print marker; if (hide == 1) print "NoDisplay=true" }
    ' "$src" > "$tmp"
    if [[ -f "$target" ]] && cmp -s "$tmp" "$target"; then
        rm -f "$tmp"
    else
        mv "$tmp" "$target"
        changed=1
    fi
done

# One System Settings: the Tahoe theme's own settings launcher (installed
# per user by its installer, and rewritten when it updates) stays hidden;
# its options open from MangoOS System Settings > Appearance > More.
tahoe="$USER_APPS/org.kde.mac-tahoe-liquid-kde.settings.desktop"
if [[ -f "$tahoe" ]] && ! grep -qx "NoDisplay=true" "$tahoe"; then
    tmp="$(mktemp "$USER_APPS/.mangoos.XXXXXX")"
    awk '
        /^\[/ { main = ($0 == "[Desktop Entry]") }
        main && /^NoDisplay=/ { next }
        { print }
        $0 == "[Desktop Entry]" { print "NoDisplay=true" }
    ' "$tahoe" > "$tmp" && mv "$tmp" "$tahoe"
    changed=1
fi

# MangoOS's widgets come with the system; an older copy in the user folder
# (from the old per-user install) would hide the system's newer one.
for widget in /usr/share/plasma/plasmoids/org.mangoos.*; do
    [[ -d "$widget" ]] || continue
    user_copy="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/$(basename "$widget")"
    [[ -d "$user_copy" ]] && rm -rf "$user_copy"
done

if (( changed )); then
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
    command -v update-desktop-database >/dev/null && update-desktop-database "$USER_APPS" >/dev/null 2>&1 || true
fi
