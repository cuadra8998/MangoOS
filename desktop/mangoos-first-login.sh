#!/usr/bin/env bash
# MangoOS: the last touches for a new user, the first time they log in.
#
# Most of MangoOS is already there before this runs: the image sets the
# defaults every new account starts with (Tahoe's look, Inter, the MangoOS
# sounds, the Genie, no splash; /etc/xdg) and Plasma builds the MangoOS
# menu bar and wallpaper on the first start (the look-and-feel's layout).
# The MangoOS Dock gives new users its default apps. What's left needs the
# user's own session:
#
#   1. Tahoe's theme switcher: light, dark or following the time of day (as
#      picked in the Setup Assistant; light otherwise), glass, Kvantum
#      and GTK
#   2. macOS app names, text rendering, Pantry as the file manager
#   3. Pantry restarted, so its menus go to the menu bar
#
# Runs once (autostart). People who set up their desktop with Tahoe's
# installer before are left as they are.
set -u

STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
MARK="$STATE/mangoos/first-login-done"
[[ -e "$MARK" ]] && exit 0
mkdir -p "$STATE/mangoos"
LOG="$STATE/mangoos/first-login.log"
exec >>"$LOG" 2>&1
echo "== MangoOS first login: $(date)"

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

# The menu bar should be there already. If this account's desktop was made
# some other way (it existed before MangoOS), build MangoOS's now.
has_bar='print(panels().some(p => p.widgets().some(w => w.type === "org.kde.mac.tahoe.liquid.globalmenu")))'
if [[ "$("$QDBUS" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$has_bar")" != "true" ]]; then
    echo "-> No MangoOS menu bar yet: applying MangoOS's layout"
    plasma-apply-lookandfeel --apply org.kde.mac-tahoe-liquid-kde.light --resetLayout
    sleep 3
fi
# The clock's font is Medium, as macOS's, at 9 (see the layout). Plasma's
# update scripts run on a new account after the layout and turn that weight
# (500) into Regular.
clock='for (const p of panels()) for (const w of p.widgets()) if (w.type === "org.kde.plasma.digitalclock") {
    w.currentConfigGroup = ["Appearance"]; w.writeConfig("fontWeight", 500); w.writeConfig("fontSize", 9); w.reloadConfig(); }'
"$QDBUS" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$clock" >/dev/null || true

# A Plasma dock left over from Tahoe hands its apps to the MangoOS Dock.
bash "$OURS/dock-handover.sh" || true

# What the person chose in the Setup Assistant (on a fresh install).
CHOICES="${XDG_CONFIG_HOME:-$HOME/.config}/mangoos/setup-choices.json"
choice() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$CHOICES" "$1" 2>/dev/null; }
look=light   # as macOS starts; Setup can choose dark or auto
if [[ -f "$CHOICES" ]]; then
    case "$(choice appearance)" in light|dark|auto) look=$(choice appearance) ;; esac
fi

# Icons: Tahoe's "regular" style, the same in light and dark as macOS's
# default icons, as on MangoOS's own desktops (it has MangoOS's icons,
# Pantry's mango too).
# With no style saved the switcher picks Tahoe's older sets, which don't.
TAHOE_STATE="$STATE/mac-tahoe-liquid-kde"
if [[ ! -s "$TAHOE_STATE/personalization.json" ]]; then
    mkdir -p "$TAHOE_STATE"
    printf '{"icons": "regular", "icon_appearance": "auto"}\n' > "$TAHOE_STATE/personalization.json"
fi

echo "-> Theme switcher ($look; auto follows the time of day)"
mac-tahoe-theme-switch "$look" install || echo "   theme switcher reported a problem"

echo "-> App names, text rendering, Pantry as the file manager"
bash "$OURS/rename-apps.sh" || true
bash "$OURS/font-rendering.sh" || true
xdg-mime default org.mangoos.Pantry.desktop inode/directory || true

echo "-> Pantry's menus in the menu bar"
# Pantry started with the session, possibly before the menu bar could take
# its menus; started again, it hands them over.
# By command line: the app names its process "Pantry", so -x on the name never matched.
if pgrep -f -x '(/usr/bin/)?mangoos-pantry( .*)?' >/dev/null; then
    pkill -f -x '(/usr/bin/)?mangoos-pantry( .*)?'
    sleep 1
fi
setsid mangoos-pantry --desktop >/dev/null 2>&1 < /dev/null &

# Online accounts picked in the Setup Assistant: open where they're added.
if [[ -f "$CHOICES" ]]; then
    if [[ "$(choice onlineAccounts)" != "[]" && -n "$(choice onlineAccounts)" ]]; then
        echo "-> Online Accounts"
        setsid systemsettings kcm_kaccounts >/dev/null 2>&1 < /dev/null &
    fi
    rm -f "$CHOICES"
fi

touch "$MARK"
echo "== done: $(date)"
