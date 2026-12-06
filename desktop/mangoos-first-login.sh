#!/usr/bin/env bash
# MangoOS: set up a new user's desktop the first time they log in, from the
# pieces the image installs for everyone (nothing is downloaded or copied
# into the home folder). Runs once (autostart); people who set up their
# desktop with Tahoe's installer before are left as they are.
#
#   1. Tahoe's look (dark): colours, icons, cursor, window decorations,
#      Plasma theme, and its menu bar layout
#   2. Tahoe's theme switcher: light/dark following the system, glass,
#      Kvantum and GTK
#   3. MangoOS's own touches: macOS app names, text rendering, Spotlight,
#      Finder as the file manager, the MangoOS Dock, the Genie effect,
#      the Mango wallpaper and the MangoOS sounds
set -u

STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
MARK="$STATE/mangoos/first-login-done"
[[ -e "$MARK" ]] && exit 0
mkdir -p "$STATE/mangoos"
LOG="$STATE/mangoos/first-login.log"
exec >>"$LOG" 2>&1
echo "== MangoOS first login: $(date)"

# Set up before (Tahoe's installer, or an earlier MangoOS): leave it.
if [[ -e "$STATE/mac-tahoe-liquid-kde/layout-installed" ]]; then
    echo "already set up by Tahoe's installer; nothing to do"
    touch "$MARK"
    exit 0
fi

OURS=/usr/share/mangoos
QDBUS=$(command -v qdbus6 || command -v qdbus-qt6 || command -v qdbus)

# Wait for the desktop (plasmashell) to be up.
for _ in $(seq 1 60); do
    "$QDBUS" org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && break
    sleep 1
done

echo "-> Tahoe's look and menu bar"
plasma-apply-lookandfeel --apply org.kde.mac-tahoe-liquid-kde.dark --resetLayout
sleep 3

echo "-> Theme switcher (light/dark follows the system)"
mac-tahoe-theme-switch auto install || echo "   theme switcher reported a problem"

echo "-> MangoOS's touches"
bash "$OURS/rename-apps.sh" || true
bash "$OURS/font-rendering.sh" || true
xdg-mime default org.mangoos.Finder.desktop inode/directory || true
bash "$OURS/dock-handover.sh" || true
bash "$OURS/add-spotlight.sh" || true
kwriteconfig6 --file kwinrc --group Plugins --key magiclampEnabled false
kwriteconfig6 --file kwinrc --group Plugins --key squashEnabled false
kwriteconfig6 --file kwinrc --group Plugins --key mangoos_genieEnabled true
kwriteconfig6 --file kwinrc --group Effect-mangoos_genie --key AnimationDuration 400
kwriteconfig6 --file kdeglobals --group Sounds --key Theme MangoOS
plasma-apply-wallpaperimage /usr/share/wallpapers/MangoOS-Mango || true
dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure || true

touch "$MARK"
echo "== done: $(date)"
