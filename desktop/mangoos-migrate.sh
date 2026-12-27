# SPDX-License-Identifier: GPL-3.0-or-later
# MangoOS was called MacZite. Carry a user's settings across to the new
# names, once, before Plasma starts. Plasma sources this file from
# /etc/xdg/plasma-workspace/env at every login, so it must stay quick and
# quiet, never exit, and only act while old names are still around.
# (POSIX sh: it is sourced, not run.)

_mangoos_migrate() {
    cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    cache="${XDG_CACHE_HOME:-$HOME/.cache}"

    # Settings files and folders: move, unless the new one already exists.
    for pair in "$cfg/macziterc:$cfg/mangoosrc" \
                "$cfg/maczite:$cfg/mangoos" \
                "$data/maczite:$data/mangoos" \
                "$cache/maczite:$cache/mangoos" \
                "$cfg/fontconfig/conf.d/70-maczite-macos-rendering.conf:$cfg/fontconfig/conf.d/70-mangoos-macos-rendering.conf"; do
        old="${pair%%:*}"; new="${pair#*:}"
        if [ -e "$old" ] && [ ! -e "$new" ]; then
            mv "$old" "$new"
        fi
    done

    # Old names inside settings: the panel (Spotlight widget, empty desktop
    # folder), the default file manager, Dock pins, the Genie effect, and
    # the marker on renamed app launchers.
    for file in "$cfg/plasma-org.kde.plasma.desktop-appletsrc" \
                "$cfg/mimeapps.list" \
                "$data/applications/mimeapps.list" \
                "$data/mangoos/dock-apps" \
                "$cfg/kwinrc" \
                "$cfg/fontconfig/conf.d/70-mangoos-macos-rendering.conf" \
                "$data"/applications/*.desktop; do
        [ -f "$file" ] || continue
        grep -qi 'maczite' "$file" 2>/dev/null || continue
        sed -i 's/MacZite/MangoOS/g; s/maczite/mangoos/g' "$file"
    done

    # The old-name Spotlight widget (installed per user before the rename).
    rm -rf "$data/plasma/plasmoids/org.maczite.spotlight"

    # MacZite's own launchers in the user folder are replaced by the system's.
    for old in "$data"/applications/org.maczite.*.desktop "$cfg"/autostart/*maczite*.desktop; do
        [ -f "$old" ] && rm -f "$old"
    done
}

if [ -e "${XDG_CONFIG_HOME:-$HOME/.config}/macziterc" ] || [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/maczite" ] \
   || grep -qs 'maczite' "${XDG_CONFIG_HOME:-$HOME/.config}/kwinrc" "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"; then
    _mangoos_migrate
fi
unset -f _mangoos_migrate

# Coming from bazzite-vista (VistaThemePlasma): its per-user setup stays in
# the home folder and fights MangoOS's. The Command Prompt banner and C:\>
# prompt, Konsole's Command Prompt profile, the hidden greeting, and Aero/SMOD
# KWin effects (with KDE's own effects it switched off). Once, keeping a copy.
_mangoos_from_vista() {
    cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    state="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos"
    mark="$state/vista-cleanup-done"
    [ -e "$mark" ] && return
    backup="$state/vista-backup"
    mkdir -p "$backup"
    for f in "$HOME/.bashrc.d/vista-cmd.sh" \
             "$data/konsole/CommandPrompt.profile" "$data/konsole/CommandPrompt.colorscheme" \
             "$cfg/vistathemeplasmarc" "$cfg/plasma-io.gitgud.catpswin56.desktop-appletsrc"; do
        [ -e "$f" ] && mv "$f" "$backup/"
    done
    if grep -qs '^DefaultProfile=CommandPrompt.profile$' "$cfg/konsolerc"; then
        cp "$cfg/konsolerc" "$backup/"
        sed -i '/^DefaultProfile=CommandPrompt.profile$/d' "$cfg/konsolerc"
    fi
    # Vista hid Bazzite's greeting; MangoOS's own greeting takes its place.
    [ -e "$backup/vistathemeplasmarc" ] && [ -e "$cfg/no-show-user-motd" ] \
        && mv "$cfg/no-show-user-motd" "$backup/"
    # Every key in the [Plugins] group came from Vista: drop the group, so
    # the image's effects (Liquid Glass, corners, Genie) apply again.
    if grep -qs -E '^(aeroglassblur|smodglow|smodpeekeffect|squashaero)Enabled=' "$cfg/kwinrc"; then
        cp "$cfg/kwinrc" "$backup/"
        awk '/^\[/ { skip = ($0 == "[Plugins]" || $0 == "[Effect-aeroglassblur]") } !skip' \
            "$backup/kwinrc" > "$cfg/kwinrc.mangoos" && mv "$cfg/kwinrc.mangoos" "$cfg/kwinrc"
    fi
    # Vista's fonts (Segoe UI, not installed) instead of MangoOS's Inter.
    if grep -qs '^font=Segoe UI' "$cfg/kdeglobals"; then
        cp "$cfg/kdeglobals" "$backup/"
        # Remove the lines (not kwriteconfig6 --delete: with a system default
        # present that writes "key[$d]", which hides Inter as well).
        sed -i -E '/^(font|menuFont|smallestReadableFont|toolBarFont|activeFont)=Segoe UI/d' "$cfg/kdeglobals"
    fi
    # ...and GTK apps' copy of it (Firefox's interface font).
    for gtk in "$cfg/gtk-3.0/settings.ini" "$cfg/gtk-4.0/settings.ini"; do
        grep -qs '^gtk-font-name=Segoe UI' "$gtk" && sed -i 's/^gtk-font-name=Segoe UI.*/gtk-font-name=Inter,  10/' "$gtk"
    done
    case "$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null)" in
        *Segoe*) gsettings set org.gnome.desktop.interface font-name 'Inter 10' ;;
    esac
    rmdir "$backup" 2>/dev/null
    touch "$mark"
}
_mangoos_from_vista
unset -f _mangoos_from_vista

# Vista's Firefox look: its Aero stylesheets (loaded after Tahoe's, painting
# over them), their prefs, and the "Vista Aero Glass" theme add-on. Firefox
# rewrites its prefs when it quits, so only while it isn't running; it is
# tried again at the next login until then.
_mangoos_firefox_from_vista() {
    state="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos"
    mark="$state/vista-firefox-cleanup-done"
    [ -e "$mark" ] && return
    pgrep -x firefox >/dev/null 2>&1 || pgrep -f '/firefox/firefox( |$)' >/dev/null 2>&1 && return
    vista_theme='{89742fca-e164-480a-918c-c6dacae56381}'
    for root in "$HOME/.mozilla/firefox" "${XDG_CONFIG_HOME:-$HOME/.config}/mozilla/firefox" \
                "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox" \
                "$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox"; do
        for profile in "$root"/*/; do
            profile="${profile%/}"
            [ -f "$profile/prefs.js" ] || continue
            [ -d "$profile/chrome/Aero" ] || grep -qs "$vista_theme" "$profile/prefs.js" || continue
            backup="$state/vista-backup/firefox-$(basename "$profile")"
            mkdir -p "$backup"
            for f in chrome/Aero chrome/CSS/aero_button_glow.uc.css chrome/JS/aero_button_glow.uc.js chrome/GTK/shadow.css; do
                [ -e "$profile/$f" ] && mv "$profile/$f" "$backup/"
            done
            rmdir "$profile/chrome/CSS" "$profile/chrome/GTK" "$profile/chrome/JS" 2>/dev/null
            for f in userChrome.css userContent.css; do
                if grep -qs 'url("Aero/' "$profile/chrome/$f"; then
                    cp "$profile/chrome/$f" "$backup/"
                    sed -i '/@import url("Aero\//d' "$profile/chrome/$f"
                fi
            done
            if grep -qs 'aero-userchrome\|Aero UserChrome' "$profile/user.js"; then
                cp "$profile/user.js" "$backup/"
                sed -i '/Aero UserChrome/d; /aero-userchrome/d' "$profile/user.js"
            fi
            if grep -qs "\"extensions.activeThemeID\", \"$vista_theme\"" "$profile/prefs.js"; then
                cp "$profile/prefs.js" "$backup/"
                sed -i "s/\"extensions.activeThemeID\", \"$vista_theme\"/\"extensions.activeThemeID\", \"default-theme@mozilla.org\"/" "$profile/prefs.js"
                [ -e "$profile/extensions/$vista_theme.xpi" ] && mv "$profile/extensions/$vista_theme.xpi" "$backup/"
            fi
        done
    done
    mkdir -p "$state" && touch "$mark"
}
_mangoos_firefox_from_vista
unset -f _mangoos_firefox_from_vista

# Tahoe's widgets installed in the home folder (people who ran Tahoe's
# installer): their "Settings…" items open MangoOS's System Settings.
for _f in "${XDG_DATA_HOME:-$HOME/.local/share}"/plasma/plasmoids/*/contents/ui/main.qml \
          "${XDG_DATA_HOME:-$HOME/.local/share}"/plasma/plasmoids/*/contents/ui/SettingsEntry.qml \
          "${XDG_DATA_HOME:-$HOME/.local/share}"/plasma/plasmoids/*/qml/SystemMenuSettingsLink.qml; do
    [ -f "$_f" ] || continue
    grep -q 'mac-tahoe-settings' "$_f" 2>/dev/null || continue
    grep -q 'mangoos-settings-open' "$_f" && continue
    if grep -q 'command -v mac-tahoe-settings || echo' "$_f"; then
        sed -i 's/command -v mac-tahoe-settings || echo/command -v mangoos-settings-open || command -v mac-tahoe-settings || echo/' "$_f"
    else
        # Older copies run it by its home path.
        sed -i 's|\$HOME/\.local/bin/mac-tahoe-settings|$(command -v mangoos-settings-open \|\| echo $HOME/.local/bin/mac-tahoe-settings)|' "$_f"
    fi
done
unset _f

# Accounts set up before MangoOS's own defaults (Tahoe's installer, or an
# earlier MangoOS) get them once: MangoOS's sounds instead of Tahoe's, and no
# login splash. Anything else the user chose stays.
_mangoos_account() {
    cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    mark="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos/account-defaults-1"
    [ -e "$mark" ] && return
    [ -f "$cfg/kdeglobals" ] || return   # a new account: the image's defaults apply
    sounds=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme 2>/dev/null)
    case "$sounds" in
        MacTahoeLiquidKde|ocean|"") kwriteconfig6 --file kdeglobals --group Sounds --key Theme MangoOS ;;
    esac
    for rc in "$cfg/ksplashrc" "$cfg/kdedefaults/ksplashrc"; do
        [ -e "$rc" ] && kwriteconfig6 --file "$rc" --group KSplash --key Engine none \
            && kwriteconfig6 --file "$rc" --group KSplash --key Theme None
    done
    # Tahoe's look in the home folder (Tahoe's installer) shadows the image's.
    for defaults in "$data"/plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.*/contents/defaults; do
        [ -f "$defaults" ] || continue
        grep -q '^\[ksplashrc\]' "$defaults" || printf '\n[ksplashrc][KSplash]\nEngine=none\nTheme=None\n' >> "$defaults"
    done
    mkdir -p "$(dirname "$mark")" && touch "$mark"
}
_mangoos_account
unset -f _mangoos_account

# Steam and Bazaar (as the App Store) joined MangoOS's default Dock: Docks
# set up before get them once, before System Settings, unless already there
# (or taken off since: this runs only once). The rest of the Dock stays.
_mangoos_dock_apps() {
    dock="${XDG_DATA_HOME:-$HOME/.local/share}/mangoos/dock-apps"
    mark="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos/dock-steam-bazaar"
    [ -e "$mark" ] && return
    if [ -f "$dock" ]; then
        for app in steam.desktop io.github.kolunmi.Bazaar.desktop; do
            grep -qx "applications:$app" "$dock" && continue
            if grep -qx 'applications:org.mangoos.SystemSettings.desktop' "$dock"; then
                sed -i "/^applications:org\.mangoos\.SystemSettings\.desktop\$/i applications:$app" "$dock"
            else
                echo "applications:$app" >> "$dock"
            fi
        done
    fi
    mkdir -p "$(dirname "$mark")" && touch "$mark"
}
_mangoos_dock_apps
unset -f _mangoos_dock_apps

# System Information draws its own 16-point corners (macOS's for a window
# with no toolbar): accounts made before it get it added to the windows
# Rounded Corners leaves alone. Whatever else is on that list stays.
_ex=$(kreadconfig6 --file kwinrc --group Round-Corners --key Exclusions 2>/dev/null)
case ",$_ex," in
    *,mangoos-system-information,*) ;;
    ,,) [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/kwinrc" ] && grep -q '^\[Round-Corners\]' "${XDG_CONFIG_HOME:-$HOME/.config}/kwinrc" \
            && kwriteconfig6 --file kwinrc --group Round-Corners --key Exclusions "plasmashell,mangoos-system-information,org.mangoos.SystemInformation" ;;
    *) kwriteconfig6 --file kwinrc --group Round-Corners --key Exclusions "$_ex,mangoos-system-information,org.mangoos.SystemInformation" ;;
esac
unset _ex

# About This Mac's glass (macOS 26): accounts whose glass was set up before
# it get the About material's blur, saturation and dark transparency, once.
_mark="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos/about-glass-done"
if [ ! -e "$_mark" ]; then
    _cm=$(kreadconfig6 --file kwinrc --group Effect-liquidglass --key ComponentMaterials 2>/dev/null)
    if [ -n "$_cm" ]; then
        _cm=$(printf '%s' "$_cm" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
d.setdefault("about", dict(d.get("general", {}))).update(BlurStrength=15, Saturation=1.7, SurfaceTransparencyDark=97)
print(json.dumps(d, separators=(",", ":")))' 2>/dev/null) \
            && [ -n "$_cm" ] && kwriteconfig6 --file kwinrc --group Effect-liquidglass --key ComponentMaterials "$_cm"
    fi
    mkdir -p "$(dirname "$_mark")" && touch "$_mark"
fi
unset _mark _cm

# macOS keeps the black pointer in Dark mode; Tahoe's switcher and dark look
# in the home folder (Tahoe's installer) swap in a white one.
_bin="$HOME/.local/bin/mac-tahoe-theme-switch"
if [ -f "$_bin" ] && grep -q 'cursor = "MacTahoeLiquidKde-Dark" if mode == "dark"' "$_bin"; then
    sed -i 's/cursor = "MacTahoeLiquidKde-Dark" if mode == "dark" else "MacTahoeLiquidKde"/cursor = "MacTahoeLiquidKde"   # MangoOS: black pointer in Dark mode too/' "$_bin"
fi
for _d in "${XDG_DATA_HOME:-$HOME/.local/share}"/plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.*/contents/defaults \
          "${XDG_CONFIG_HOME:-$HOME/.config}/kdedefaults/kcminputrc" "${XDG_CONFIG_HOME:-$HOME/.config}/kcminputrc"; do
    [ -f "$_d" ] && grep -q '^cursorTheme=MacTahoeLiquidKde-Dark$' "$_d" && sed -i 's/^cursorTheme=MacTahoeLiquidKde-Dark$/cursorTheme=MacTahoeLiquidKde/' "$_d"
done
unset _bin _d

# The Frosted glass preset gave About This Mac (and Pantry's desktop menus,
# which share its glass) a light-mode transparency of 0, which the glass
# effect reads as "opaque": no blur at all, the window see-through. Accounts
# that saved that value get 91, as in the other presets.
_kwinrc="${XDG_CONFIG_HOME:-$HOME/.config}/kwinrc"
if [ -f "$_kwinrc" ] && command -v kreadconfig6 >/dev/null; then
    _m="$(kreadconfig6 --file "$_kwinrc" --group Effect-liquidglass --key ComponentMaterials)"
    _n="$(printf '%s' "$_m" | python3 -I -c '
import json, sys
try:
    d = json.load(sys.stdin)
    a = d.get("about")
    if isinstance(a, dict) and a.get("SurfaceTransparencyLight") == 0:
        a["SurfaceTransparencyLight"] = 91
        print(json.dumps(d, separators=(",", ":")))
except Exception:
    pass' 2>/dev/null)"
    [ -n "$_n" ] && kwriteconfig6 --file "$_kwinrc" --group Effect-liquidglass --key ComponentMaterials "$_n"
fi
unset _kwinrc _m _n

# The Vista clean-up above used to write "font[$d]" (and menuFont, toolBar,
# smallest, window title): KDE reads that as "no font here or below", so
# instead of the image's Inter everything fell back to KDE's built-in Noto
# Sans, the lock screen's password field included. Drop those markers, and
# move GTK apps (Firefox's interface font) off Bazzite's Noto Sans.
_kg="${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals"
if [ -f "$_kg" ] && grep -qE '^(font|menuFont|smallestReadableFont|toolBarFont|taskbarFont|activeFont)\[\$d\]$' "$_kg"; then
    sed -i -E '/^(font|menuFont|smallestReadableFont|toolBarFont|taskbarFont|activeFont)\[\$d\]$/d' "$_kg"
fi
for _gtk in "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0/settings.ini"; do
    grep -qs '^gtk-font-name=Noto Sans,  10$' "$_gtk" && sed -i 's/^gtk-font-name=Noto Sans,  10$/gtk-font-name=Inter,  10/' "$_gtk"
done
[ "$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null)" = "'Noto Sans  10'" ] \
    && gsettings set org.gnome.desktop.interface font-name 'Inter 10'
unset _kg _gtk

# Golden Gate's glossy window buttons became MangoOS's default. Accounts that
# never picked a style in Settings (no saved window_controls) move to them
# once; a Flat choice saved in Settings stays.
_mark="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos/golden-gate-buttons-done"
if [ ! -e "$_mark" ]; then
    _pz="${XDG_STATE_HOME:-$HOME/.local/state}/mac-tahoe-liquid-kde/personalization.json"
    if ! grep -qs '"window_controls"' "$_pz"; then
        _th=$(kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme 2>/dev/null)
        case "$_th" in
            __aurorae__svg__MacTahoeLiquidKde-Light|__aurorae__svg__MacTahoeLiquidKde-Dark)
                kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme \
                    "__aurorae__svg__MacGoldenGateLiquidKde-${_th##*-}" ;;
        esac
    fi
    mkdir -p "$(dirname "$_mark")" && touch "$_mark"
fi
unset _mark _pz _th
# A switcher Tahoe's installer put in the home folder picks the buttons again
# at every Light/Dark switch: give it the same Golden Gate fallback.
_bin="$HOME/.local/bin/mac-tahoe-theme-switch"
if [ -f "$_bin" ] && grep -q 'return "glassy" if default_wallpaper() == "MacGoldenGate" else "flat"' "$_bin"; then
    sed -i 's/return "glassy" if default_wallpaper() == "MacGoldenGate" else "flat"/return "glassy"   # MangoOS: Golden Gate buttons unless Flat is chosen/' "$_bin"
fi
unset _bin

# Menu rows and selections follow the accent colour: the Tahoe Kvantum themes
# get per-user copies with the accent as their highlight (mangoos-appearance,
# run by Settings when the accent changes). Refresh them so image updates
# come through, and make them for accounts that chose an accent before.
_kv="${XDG_CONFIG_HOME:-$HOME/.config}"
if [ -x /usr/libexec/mangoos-appearance ] && { grep -qs '^AccentColor=' "$_kv/kdeglobals" \
        || ls "$_kv"/Kvantum/mac-tahoe-liquid-kde*/.mangoos-accent >/dev/null 2>&1; }; then
    /usr/libexec/mangoos-appearance kvantum-accent >/dev/null 2>&1
fi
unset _kv

# Apps that draw their own window buttons (Bazaar and other GTK apps,
# Firefox) get the traffic lights from Tahoe's GTK and Firefox themes, which
# Tahoe applies only from per-user copies. Make them for new accounts, again
# when an image update changes Tahoe's theme code, and for a Firefox profile
# made since. In the background: logins stay quick.
_ac="${XDG_STATE_HOME:-$HOME/.local/state}/mangoos/app-controls"
_tsrc=/usr/share/mac-tahoe-liquid-kde-src/src/scripts
if [ -x /usr/libexec/mangoos-appearance ] && [ -d "$_tsrc" ]; then
    _sum=$(cat "$_tsrc"/steps/gtk.py "$_tsrc"/steps/firefox.py "$_tsrc"/window_controls.py \
        "$_tsrc"/theme_switch.py 2>/dev/null | cksum)
    # The profile each Firefox install opens (as Tahoe's step picks them).
    _ff=
    for _r in "$HOME"/.mozilla/firefox \
              "$HOME"/.var/app/org.mozilla.firefox/.mozilla/firefox \
              "$HOME"/.var/app/org.mozilla.firefox/config/mozilla/firefox \
              "${XDG_CONFIG_HOME:-$HOME/.config}"/mozilla/firefox; do
        [ -f "$_r/profiles.ini" ] || continue
        for _p in $(sed -n '/^\[Install/,/^\[/s/^Default=//p' "$_r/profiles.ini"); do
            case "$_p" in /*) ;; *) _p="$_r/$_p" ;; esac
            [ -d "$_p" ] && [ ! -d "$_p/chrome/MacTahoeLiquidKde" ] && _ff=1
        done
    done
    if [ "$(cat "$_ac" 2>/dev/null)" != "$_sum" ] || [ -n "$_ff" ]; then
        mkdir -p "$(dirname "$_ac")"
        (setsid sh -c '/usr/libexec/mangoos-appearance app-controls >/dev/null 2>&1 && echo "$1" > "$2"' \
            sh "$_sum" "$_ac" &)
    fi
fi
unset _ac _tsrc _sum _ff _r _p

# Pointer colours (Accessibility > Display): the recoloured pointer is a
# per-user copy of the image's theme. Remake it when the image ships a new
# one, and put it back if Tahoe's light/dark switch set the stock pointer.
# Only accounts that chose colours, in the background: logins stay quick.
if grep -qs '^\(OutlineColor\|FillColor\)=' "${XDG_CONFIG_HOME:-$HOME/.config}/mangoosrc" \
        || ls -d "$HOME"/.icons/MangoOS-Pointer-* >/dev/null 2>&1; then
    _ptr="$(command -v mangoos-pointer 2>/dev/null || echo /usr/libexec/mangoos-pointer)"
    [ -x "$_ptr" ] && (setsid "$_ptr" refresh >/dev/null 2>&1 &)
    unset _ptr
fi
