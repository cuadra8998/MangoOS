#!/usr/bin/env bash
# Runs inside the image build (as root, /usr writable).
set -euo pipefail

TAHOE_REPO="$1"
TAHOE_COMMIT="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC=/usr/share/mac-tahoe-liquid-kde-src

echo "==> Installing Tahoe build and runtime packages"
# Resolved from the installer's own dependency list for Fedora
# (all features except the Plymouth boot splash), plus the installer's
# own needs: git and PyQt6 for its graphical wizard.
bash "$HERE/install-packages.sh" "$HERE/packages.txt"

echo "==> FingerID: fingerprint reader drivers and the login rules"
bash "$HERE/fingerid.sh"

echo "==> Fetching Tahoe ${TAHOE_COMMIT}"
git clone --filter=blob:none --no-checkout "$TAHOE_REPO" "$SRC"
git -C "$SRC" checkout --quiet "$TAHOE_COMMIT"

echo "==> Applying MangoOS's changes to Tahoe"
python3 -I /usr/share/mangoos/patches.py "$SRC/src"
chmod +x /usr/share/mangoos/*.py /usr/share/mangoos/*.sh /usr/share/mangoos/sounds/*.py
ln -sf /usr/share/mangoos/about-info.py /usr/bin/mangoos-about-info
ln -sf /usr/share/mangoos/app-about-info.py /usr/bin/mangoos-app-about-info
ln -sf /usr/share/mangoos/sounds/import-mac-sounds.py /usr/bin/mangoos-import-mac-sounds

echo "==> Building and installing Tahoe system components"
python3 -I "$HERE/system-install.py" "$SRC"

echo "==> Installing Tahoe's per-user pieces for every user"
python3 -I "$HERE/promote-home.py" /tmp/tahoe-home
test -d /usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter
test -x /usr/bin/mac-tahoe-theme-switch

echo "==> Tinted icons: one glass plate for every app"
python3 -I "$HERE/tinted-icons.py" "$SRC" /usr/share/icons

echo "==> Pantry's icon: Finder eating a mango, in every Tahoe style"
python3 -I /usr/share/mangoos/pantry-icon/make-pantry-icon.py /usr/share/icons
test -f /usr/share/icons/MacTahoeLiquidKde-Icons-Regular-Light/apps/256/org.mangoos.Pantry.png

echo "==> Apps that ask for a different name than Tahoe's icon"
# tahoe-name:app-icon-name (Sober plays Roblox; Bazzite's setup portal;
# OpenBubbles gets Messages, which Tahoe files under a web app's name). Not
# Claude: Tahoe's "claude" is Anthropic's logo, so mangoos-app-icons makes the
# app's icon from its own (the orange spark).
for theme in /usr/share/icons/MacTahoeLiquidKde-Icons*; do
    for pair in roblox:org.vinegarhq.Sober \
            system-software-install:io.github.ublue_os.yafti_gtk \
            brave-lainlkmlgipednloilifbppmhdocjbda-Default:app.openbubbles.OpenBubbles; do
        find "$theme" -name "${pair%%:*}.*" | while read -r icon; do
            ln -sfn "$(basename "$icon")" "$(dirname "$icon")/${pair#*:}.${icon##*.}"
        done
    done
    if [ -f "$theme/icon-theme.cache" ]; then
        gtk-update-icon-cache -f -q "$theme" || true
    fi
done

# Bazzite's launchers point at image files, which no icon theme can restyle.
sed -i 's|^Icon=.*|Icon=help-browser|' /usr/share/applications/bazzite-documentation.desktop 2>/dev/null || true
sed -i 's|^Icon=.*|Icon=internet-chat|' /usr/share/applications/discourse.desktop 2>/dev/null || true

bash "$HERE/bootsplash.sh" "$SRC"

echo "==> Building the MangoOS Genie minimize effect"
cmake -S "$HERE/effects/mangoos-genie" -B /tmp/mangoos-genie-build \
    -DCMAKE_INSTALL_PREFIX=/usr -DKDE_INSTALL_USE_QT_SYS_PATHS=ON
cmake --build /tmp/mangoos-genie-build -j"$(nproc)"
cmake --install /tmp/mangoos-genie-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_genie.so

echo "==> Installing the MangoOS window-open effect"
install -d /usr/share/kwin/effects/mangoos_open/contents/code
install -m 644 "$HERE/effects/mangoos-open/metadata.json" /usr/share/kwin/effects/mangoos_open/
install -m 644 "$HERE/effects/mangoos-open/contents/code/main.js" /usr/share/kwin/effects/mangoos_open/contents/code/

echo "==> Installing the MangoOS HUD effect (the volume/brightness HUD comes and goes)"
install -d /usr/share/kwin/effects/mangoos_hud/contents/code
install -m 644 "$HERE/effects/mangoos-hud/metadata.json" /usr/share/kwin/effects/mangoos_hud/
install -m 644 "$HERE/effects/mangoos-hud/contents/code/main.js" /usr/share/kwin/effects/mangoos_hud/contents/code/
# ...and no HUD while Control Center is open (its sliders show the change).
install -d /usr/share/kwin/scripts/mangoos_quiethud/contents/code
install -m 644 /usr/share/mangoos/kwin-scripts/mangoos-quiet-hud/metadata.json /usr/share/kwin/scripts/mangoos_quiethud/
install -m 644 /usr/share/mangoos/kwin-scripts/mangoos-quiet-hud/contents/code/main.js /usr/share/kwin/scripts/mangoos_quiethud/contents/code/

echo "==> Building the MangoOS Vibrancy effect (the HUD's symbols add light to the glass)"
cmake -S "$HERE/effects/mangoos-vibrancy" -B /tmp/mangoos-vibrancy-build \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /tmp/mangoos-vibrancy-build -j"$(nproc)"
cmake --install /tmp/mangoos-vibrancy-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_vibrancy.so

echo "==> Building the MangoOS Green Button (click and hold for the tiling menu)"
cmake -S "$HERE/effects/mangoos-greenbutton" -B /tmp/mangoos-greenbutton-build \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /tmp/mangoos-greenbutton-build -j"$(nproc)"
cmake --install /tmp/mangoos-greenbutton-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_greenbutton.so

echo "==> Building MangoOS Text Replacements (typed out key by key)"
cmake -S "$HERE/effects/mangoos-textreplace" -B /tmp/mangoos-textreplace-build \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /tmp/mangoos-textreplace-build -j"$(nproc)"
/tmp/mangoos-textreplace-build/textreplace-test
cmake --install /tmp/mangoos-textreplace-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_textreplace.so
test -x /usr/libexec/mangoos-textreplace-bubble && test -f /usr/share/dbus-1/services/org.mangoos.TextReplace.service

# Windows of Flatpak apps that don't name their app show on its Dock icon.
cmake -S "$HERE/effects/mangoos-appids" -B /tmp/mangoos-appids-build \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /tmp/mangoos-appids-build -j"$(nproc)"
cmake --install /tmp/mangoos-appids-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_appids.so

# The trackpad's gestures as on macOS: three and four fingers in KWin, and
# the two-finger swipe in from the right edge for Notification Center.
cmake -S "$HERE/effects/mangoos-gestures" -B /tmp/mangoos-gestures-build \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /tmp/mangoos-gestures-build -j"$(nproc)"
cmake --install /tmp/mangoos-gestures-build
test -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_gestures.so
install -Dm755 /usr/share/mangoos/gestures/mangoos-edge-swipe /usr/libexec/mangoos-edge-swipe
install -Dm644 /usr/share/mangoos/gestures/70-mangoos-trackpad.rules /usr/lib/udev/rules.d/70-mangoos-trackpad.rules
install -Dm644 /usr/share/mangoos/gestures/mangoos-edge-swipe.service /usr/lib/systemd/user/mangoos-edge-swipe.service
systemctl --global enable mangoos-edge-swipe.service

echo "==> Apps from Flathub (OpenBubbles), installed once the network is up"
install -Dm644 /usr/share/mangoos/flatpak/mangoos.preinstall /usr/share/flatpak/preinstall.d/mangoos.preinstall
install -Dm644 /usr/share/mangoos/flatpak/mangoos-flatpak-preinstall.service /usr/lib/systemd/system/mangoos-flatpak-preinstall.service
systemctl enable mangoos-flatpak-preinstall.service

echo "==> MultiDrop: AirDrop, Quick Share and LocalSend for Finder's AirDrop"
bash "$HERE/multidrop.sh"

for app in dock system-settings pantry system-information auth-dialog alert tiling-menu setup-assistant location; do
    echo "==> Building MangoOS ${app}"
    cmake -S "$HERE/apps/${app}" -B "/tmp/mangoos-${app}-build" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
    cmake --build "/tmp/mangoos-${app}-build" -j"$(nproc)"
    cmake --install "/tmp/mangoos-${app}-build"
done
test -x /usr/bin/mangoos-dock && test -x /usr/bin/mangoos-system-settings && test -x /usr/bin/mangoos-pantry
test -x /usr/bin/mangoos-system-information && test -x /usr/libexec/mangoos/system-information-data
test -x /usr/libexec/mangoos-location-agent && test -f /etc/geoclue/conf.d/90-mangoos-location-agent.conf && test -f /etc/xdg/autostart/mangoos-location-agent.desktop && test -f /usr/share/dbus-1/services/org.mangoos.LocationAgent.service
test -f /etc/xdg/autostart/org.mangoos.Dock.desktop && test -f /etc/xdg/autostart/mangoos-pantry.desktop
test -f /usr/lib64/mangoos/libmangoos-auth-dialog.so && test -f /usr/lib/systemd/user/plasma-polkit-agent.service.d/mangoos-auth-dialog.conf
# The Setup Assistant: on a computer with no accounts (a fresh install), the
# login manager starts it in its own session before anyone logs in.
test -x /usr/libexec/mangoos-setup-assistant && test -x /usr/libexec/mangoos-setup-helper
test -f /usr/share/wayland-sessions/mangoos-setup.desktop && test -f /usr/lib/sysusers.d/mangoos-setup.conf
test -f /usr/share/polkit-1/rules.d/50-mangoos-setup.rules
systemctl enable mangoos-setup-check.service
# The green-button menu: the menu app (started over DBus) and the layouts.
test -x /usr/libexec/mangoos-tiling-menu && test -f /usr/share/dbus-1/services/org.mangoos.TilingMenu.service
test -f /usr/share/kwin/scripts/mangoos_tiling/contents/code/main.js

echo "==> MangoOS alerts: macOS 26's Shut Down / Restart / Log Out, Not Responding, Wi-Fi password"
# KWin starts kwin_killer_helper when a window stops answering: MangoOS's
# macOS alert answers instead (KDE's is kept beside it).
test -x /usr/libexec/mangoos-not-responding && test -f /usr/share/mangoos/alert/MacAlert.qml
if [ ! -L /usr/libexec/kwin_killer_helper ]; then
    mv /usr/libexec/kwin_killer_helper /usr/libexec/kwin_killer_helper.kde
fi
ln -sf mangoos-not-responding /usr/libexec/kwin_killer_helper
# The logout prompt is the desktop shell's logout screen.
install -m644 /usr/share/mangoos/logout/Logout.qml /usr/share/plasma/shells/org.kde.plasma.desktop/contents/logout/Logout.qml
grep -q MacAlert /usr/share/plasma/shells/org.kde.plasma.desktop/contents/logout/Logout.qml
# Wi-Fi passwords in MangoOS's prompt, not Plasma's KDE window: started with
# Plasma, after its network module, so NetworkManager asks it first.
test -x /usr/libexec/mangoos-wifi-agent
grep -qx 'Exec=/usr/libexec/mangoos-wifi-agent' /etc/xdg/autostart/org.mangoos.WifiAgent.desktop

echo "==> Installing MangoOS's Plasma widgets system-wide"
for widget in /usr/share/mangoos/plasmoids/*/; do
    cp -r "$widget" /usr/share/plasma/plasmoids/
done
test -f /usr/share/plasma/plasmoids/org.mangoos.spotlight/metadata.json
test -f /usr/share/plasma/plasmoids/org.mangoos.privacy/metadata.json
test -f /usr/share/plasma/plasmoids/org.mangoos.cellular/metadata.json
test -f /usr/share/plasma/plasmoids/org.mangoos.keyboard/metadata.json
# Existing menu bars get the privacy indicators once (Plasma runs each update
# script once per user); new accounts get them from the layout.
install -m644 /usr/share/mangoos/layout/updates/mangoos-privacy-indicators.js \
    /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/mangoos-privacy-indicators.js
# And existing desktops get the starter widgets (macOS's Calendar, Weather, Photos).
# Installed as "-2": the first name already ran on every account while the
# widgets weren't readable (so it found none), and Plasma runs a name once.
# It leaves a desktop that has any of these widgets alone.
install -m644 /usr/share/mangoos/layout/updates/mangoos-desktop-widgets.js \
    /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/mangoos-desktop-widgets-2.js
# And existing menu bars get the cellular bars, just before Wi-Fi.
install -m644 /usr/share/mangoos/layout/updates/mangoos-cellular.js \
    /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/mangoos-cellular.js
# And the on-screen keyboard item, hidden, just before Spotlight.
install -m644 /usr/share/mangoos/layout/updates/mangoos-keyboard.js \
    /usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/mangoos-keyboard.js
# Spotlight's menu-bar button is Tahoe's PanelButton: give it its own copy
# (Control Center may be installed elsewhere, per user).
CC_UI="$SRC/src/offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui"
cp "$CC_UI/PanelButton.qml" "$CC_UI/PanelCapsule.qml" "$CC_UI/ControlStyle.js" /usr/share/plasma/plasmoids/org.mangoos.spotlight/contents/ui/
test -f /usr/share/plasma/plasmoids/org.mangoos.spotlight/contents/ui/PanelButton.qml

echo "==> MangoOS lock screen (macOS layout: clock at the top, user below)"
python3 "$HERE/lockscreen-patch.py"

echo "==> MangoOS volume and brightness HUD (macOS 26's, as Plasma's OSD)"
python3 "$HERE/osd-hud.py"

echo "==> MangoOS terminal greeting and fastfetch (the cat, MangoOS links)"
# Bazzite's greeting script (run from /etc/profile.d/user-motd.sh) becomes
# MangoOS's; ujust toggle-user-motd still turns it off.
install -m755 /usr/share/mangoos/terminal/mangoos-motd /usr/libexec/ublue-motd
install -Dm644 /usr/share/mangoos/terminal/mangoos-fastfetch.sh /etc/profile.d/zz-mangoos-fastfetch.sh
grep -q mangoos /usr/libexec/ublue-motd

echo "==> MangoOS startup chime (on by default; System Settings > Sound)"
install -Dm644 /usr/share/mangoos/startup-chime/mangoos-startup-chime.service /usr/lib/systemd/system/mangoos-startup-chime.service
install -Dm755 /usr/share/mangoos/startup-chime/mangoos-startup-chime /usr/libexec/mangoos-startup-chime
install -Dm644 /usr/share/mangoos/startup-chime/startup-chime.wav /usr/share/mangoos/sounds/startup-chime.wav
systemctl enable mangoos-startup-chime.service
test -L /etc/systemd/system/sysinit.target.wants/mangoos-startup-chime.service

echo "==> Toughbook CF-33: the rear camera's light as a flash for camera apps"
install -Dm755 /usr/share/mangoos/camera-light/mangoos-camera-light /usr/libexec/mangoos-camera-light
install -Dm755 /usr/share/mangoos/camera-light/mangoos-camera-light-apps /usr/libexec/mangoos-camera-light-apps
install -Dm644 /usr/share/mangoos/camera-light/mangoos-camera-light.service /usr/lib/systemd/system/mangoos-camera-light.service
install -Dm644 /usr/share/mangoos/camera-light/70-mangoos-camera-light.rules /usr/lib/udev/rules.d/70-mangoos-camera-light.rules
install -d /usr/lib64/mangoos
g++ -std=c++20 -O2 -Wall -fPIC -shared -static-libgcc -Wl,-z,lazy \
    /usr/share/mangoos/camera-light/back-camera.cpp -o /usr/lib64/mangoos/libmangoos-back-camera.so
nm -D --defined-only /usr/lib64/mangoos/libmangoos-back-camera.so | grep _ZNK9libcamera6Camera10propertiesEv
udevadm verify /usr/lib/udev/rules.d/70-mangoos-camera-light.rules
test -n "$(find /usr/lib/modules -name 'uleds.ko*')"

echo "==> MangoOS login screen (the lock screen's look at boot)"
python3 "$HERE/login-greeter.py"
# Set in the greeter's own unit, not a drop-in: at boot the greeter's
# service manager ran it without the drop-in's setting, so it showed KDE's
# stock login screen. The unit keeps its own SELinux label (xdm_unit_file_t).
sed -i '/^\[Service\]/a Environment=QML_IMPORT_PATH=/usr/share/mangoos/login-qml' /usr/lib/systemd/user/plasma-login.service
grep -qx 'Environment=QML_IMPORT_PATH=/usr/share/mangoos/login-qml' /usr/lib/systemd/user/plasma-login.service
test -f /usr/share/mangoos/login-qml/org/kde/breeze/components/MangoClock.qml
# Its wallpaper: MangoOS's Golden Gate by default, then the lock screen's (synced
# from each user's session; no password for the person at the computer).
sed -i 's|^Image=.*|Image=file:///usr/share/wallpapers/MangoOS-GoldenGate/contents/images/2000x1055.jpg|; s|^PreviewImage=.*|PreviewImage=file:///usr/share/wallpapers/MangoOS-GoldenGate/contents/images/2000x1055.jpg|' /usr/lib/plasmalogin/defaults.conf
grep -q MangoOS-GoldenGate /usr/lib/plasmalogin/defaults.conf
install -m755 /usr/share/mangoos/login/mangoos-login-wallpaper /usr/libexec/mangoos-login-wallpaper
install -m755 /usr/share/mangoos/login/mangoos-login-wallpaper-sync /usr/libexec/mangoos-login-wallpaper-sync
install -Dm644 /usr/share/mangoos/login/org.mangoos.login-wallpaper.policy /usr/share/polkit-1/actions/org.mangoos.login-wallpaper.policy
install -Dm644 /usr/share/mangoos/login/mangoos-login-wallpaper-sync.desktop /etc/xdg/autostart/mangoos-login-wallpaper-sync.desktop

echo "==> Naming the system MangoOS"
bash "$HERE/branding.sh"

echo "==> One app per job: hiding duplicates"
bash "$HERE/one-of-everything.sh"
grep -q MangoOS /usr/bin/systemsettings

echo "==> Settings… in widget menus opens MangoOS System Settings"
install -m755 /usr/share/mangoos/mangoos-settings-open /usr/bin/mangoos-settings-open
install -m755 /usr/share/mangoos/appearance/mangoos-appearance /usr/libexec/mangoos-appearance
install -m755 /usr/share/mangoos/appearance/mangoos-pointer /usr/libexec/mangoos-pointer

echo "==> A Tahoe icon for every app (made from its own, per user)"
install -m755 /usr/share/mangoos/app-icons/mangoos-app-icons /usr/libexec/mangoos-app-icons
ln -sf /usr/libexec/mangoos-app-icons /usr/bin/mangoos-app-icons
install -Dm644 /usr/share/mangoos/app-icons/mangoos-app-icons.desktop /etc/xdg/autostart/mangoos-app-icons.desktop
install -Dm644 /usr/share/mangoos/app-icons/mangoos-app-icons.service /usr/lib/systemd/user/mangoos-app-icons.service
install -Dm644 /usr/share/mangoos/app-icons/mangoos-app-icons.path /usr/lib/systemd/user/mangoos-app-icons.path
systemctl --global enable mangoos-app-icons.path

echo "==> Firefox: Tahoe's Safari-style theme for every user (at login)"
install -m755 /usr/share/mangoos/firefox/mangoos-firefox-theme /usr/libexec/mangoos-firefox-theme
install -Dm644 /usr/share/mangoos/firefox/mangoos-firefox-theme.desktop /etc/xdg/autostart/mangoos-firefox-theme.desktop
# And as soon as Firefox is installed, mid-session (a user service watching Flatpak's apps).
install -Dm644 /usr/share/mangoos/firefox/mangoos-firefox-theme.path /usr/lib/systemd/user/mangoos-firefox-theme.path
install -Dm644 /usr/share/mangoos/firefox/mangoos-firefox-theme.service /usr/lib/systemd/user/mangoos-firefox-theme.service
systemctl --global enable mangoos-firefox-theme.path
# And MangoOS's Firefox defaults (desktop/firefox/02-mangoos.js), put where
# the Flatpak reads them at every boot.
install -Dm644 /usr/share/mangoos/firefox/mangoos-firefox-defaults.service /usr/lib/systemd/system/mangoos-firefox-defaults.service
systemctl enable mangoos-firefox-defaults.service

echo "==> MangoOS first-login setup for new users"
install -m755 /usr/share/mangoos/mangoos-first-login.sh /usr/libexec/mangoos-first-login
install -Dm644 /usr/share/mangoos/mangoos-first-login.desktop /etc/xdg/autostart/mangoos-first-login.desktop

echo "==> Free fonts, wallpapers and sounds; no Apple files"
bash "$HERE/free-assets.sh" "$SRC"

echo "==> Tahoe's desktop widgets for everyone, without Apple's fonts"
python3 "$HERE/desktop-widgets.py" "$SRC"

echo "==> MangoOS for new users from the first frame"
bash "$HERE/new-user-defaults.sh" "$SRC"

echo "==> Icon caches, now that every icon is in"
# Every file in the image has the same 1970 date, so apps can't tell a cache
# is out of date: one made before an icon was added hides that icon for good
# (System Information's, on fresh installs). Rebuilt last, and checked.
for theme in /usr/share/icons/*/; do
    [ -f "$theme/index.theme" ] && gtk-update-icon-cache -f -q "$theme" || true
done
for icon in /usr/share/icons/hicolor/256x256/apps/org.mangoos.*.png; do
    name=$(basename "$icon" .png)
    grep -q -a "$name" /usr/share/icons/hicolor/icon-theme.cache \
        || { echo "hicolor icon cache is missing $name" >&2; exit 1; }
done

echo "==> Cleaning up"
rm -rf "$SRC/build" /tmp/tahoe-home /tmp/tahoe-build /tmp/mangoos-*-build
chmod -R a+rX "$SRC"   # readable by the desktop-side installer run
dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/tmp/* /tmp/tahoe-image-build
