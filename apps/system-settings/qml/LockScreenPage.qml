// SPDX-License-Identifier: GPL-3.0-or-later
// Lock Screen, as on macOS: a preview of the lock screen, when the screen
// turns off and locks, and the large clock's style and weight. Backed by
// KDE's screen locker (kscreenlockerrc) and power manager (powerdevilrc);
// the clock is MangoOS's lock screen clock.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Lock Screen")

    // ---- Reading and writing -------------------------------------------------------------
    function read(file, groups, key, fallback) {
        const args = ["--file", file];
        for (const g of groups) args.push("--group", g);
        args.push("--key", key);
        const v = host.runText("kreadconfig6", args);
        return v === "" ? fallback : v;
    }
    function write(file, groups, key, value, then) {
        const args = ["--notify", "--file", file];
        for (const g of groups) args.push("--group", g);
        args.push("--key", key, String(value));
        host.runAsync("kwriteconfig6", args, then || (() => {}));
    }
    function reloadLocker() { host.launch("qdbus-qt6", ["org.kde.screensaver", "/ScreenSaver", "org.kde.screensaver.configure"]); }
    function reloadPower() {
        host.runAsync("qdbus-qt6", ["org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement.reparseConfiguration"], () =>
            host.launch("qdbus-qt6", ["org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement.refreshStatus"]));
    }

    // ---- Locking (kscreenlockerrc [Daemon]) --------------------------------------------------
    property bool autolock: read("kscreenlockerrc", ["Daemon"], "Autolock", "true") !== "false"
    property int timeout: Number(read("kscreenlockerrc", ["Daemon"], "Timeout", "5"))
    property int grace: Number(read("kscreenlockerrc", ["Daemon"], "LockGrace", "5"))
    property bool lockOnResume: read("kscreenlockerrc", ["Daemon"], "LockOnResume", "true") !== "false"
    readonly property var lockChoices: [0, 1, 2, 5, 10, 15, 30]          // minutes; 0 = never
    readonly property var graceChoices: [0, 5, 60, 300, 900, 3600]      // seconds
    function minutesName(m) { return m === 0 ? i18n("Never") : m === 1 ? i18n("After 1 minute") : i18n("After %1 minutes", m); }
    function graceName(s) {
        return s === 0 ? i18n("Immediately") : s < 60 ? i18n("After %1 seconds", s)
            : s === 60 ? i18n("After 1 minute") : s < 3600 ? i18n("After %1 minutes", s / 60) : i18n("After 1 hour");
    }

    // ---- Display off (powerdevilrc [AC|Battery][Display]) ------------------------------------
    readonly property var offChoices: [-1, 60, 120, 300, 600, 900, 1800]   // -1 never
    function offName(s) {
        return s === -1 ? i18n("Never")
            : s === 60 ? i18n("For 1 minute") : i18n("For %1 minutes", s / 60);
    }
    // Nothing saved means PowerDevil's own defaults (ProfileDefaults in
    // Plasma 6): 10 minutes on the power adapter, 5 on battery. Shown as
    // those times, never as an unknown "Default".
    readonly property var offDefaults: ({ AC: 600, Battery: 300, LowBattery: 120 })
    property int powerRevision: 0       // re-read after a change
    function displayOff(source) {
        powerRevision;
        const when = read("powerdevilrc", [source, "Display"], "TurnOffDisplayWhenIdle", "true");
        if (when === "false") return -1;
        const secs = Number(read("powerdevilrc", [source, "Display"], "TurnOffDisplayIdleTimeoutSec", ""));
        return secs > 0 ? secs : offDefaults[source];
    }
    // A value set elsewhere (KDE's own settings allow any) joins the menu
    // as itself, rather than showing as the first choice.
    function withValue(choices, value) {
        return choices.indexOf(value) >= 0 ? choices : choices.concat([value]).sort((a, b) => a - b);
    }
    readonly property var offShownBattery: withValue(offChoices, displayOff("Battery"))
    readonly property var offShownAC: withValue(offChoices, displayOff("AC"))
    readonly property var lockShown: withValue(lockChoices, autolock ? timeout : 0)
    readonly property var graceShown: withValue(graceChoices, grace)
    function setDisplayOff(source, secs) {
        write("powerdevilrc", [source, "Display"], "TurnOffDisplayWhenIdle", secs !== -1, () => {
            if (secs > 0) write("powerdevilrc", [source, "Display"], "TurnOffDisplayIdleTimeoutSec", secs, () => { page.powerRevision++; page.reloadPower(); });
            else { page.powerRevision++; page.reloadPower(); }
        });
    }
    readonly property bool hasBattery: host.runText("sh", ["-c", "ls /sys/class/power_supply 2>/dev/null | grep -q '^BAT' && echo yes"]) === "yes"

    // ---- The clock (kscreenlockerrc [Greeter][LnF][General]) -----------------------------------
    readonly property var clockStyles: [
        // macOS 26's: heavy rounded Liquid Glass (desktop/lockscreen/MangoClock.qml).
        { family: "Nunito", outline: false },
        { family: "Cantarell", outline: false },
        { family: "Noto Serif", outline: false },
        { family: "Inter", outline: false },
        { family: "Fira Code", outline: false },
        { family: "Adwaita Sans", outline: true },
    ]
    readonly property var lnf: ["Greeter", "LnF", "General"]
    property bool largeClock: read("kscreenlockerrc", lnf, "alwaysShowClock", "true") !== "false"
    property int clockStyle: Math.max(0, Math.min(5, Number(read("kscreenlockerrc", lnf, "clockStyle", "0"))))
    property int clockWeight: Number(read("kscreenlockerrc", lnf, "clockWeight", "900"))
    property bool showUser: read("kscreenlockerrc", lnf, "showUserNameAndPhoto", "true") !== "false"
    property bool showMessage: read("kscreenlockerrc", lnf, "showLockMessage", "false") === "true"
    property string message: read("kscreenlockerrc", lnf, "lockMessage", "")

    // ---- Preview: the lock screen wallpaper, clock and user --------------------------------------
    // The lock screen's wallpaper: the desktop's while they are synced
    // (Wallpaper > Use on Lock Screen), otherwise its own.
    property bool syncLock: host.readConfig("mangoosrc", "Appearance", "SyncLockWallpaper", "true") !== "false"
    property string wallpaper: ""
    property string wallpaperColor: ""
    property string wallpaperName: ""
    function thumbFor(image) {
        const entry = host.wallpapers().find(w => w.url === image || w.lightImage === image || w.darkImage === image
                                                  || (w.variants || []).some(v => v.url === image || v.image === image));
        page.wallpaperName = entry ? entry.name : decodeURIComponent(String(image).split("/").filter(p => p).pop() || "");
        // Plasma may store a photo as a plain path; an Image needs a URL.
        if (!entry) return String(image).startsWith("/") ? "file://" + image : image;
        // Pinned to one version (Light/Dark Still), or following the appearance.
        if (image === entry.lightImage || image === entry.darkImage) return image;
        const still = (entry.variants || []).find(v => v.url === image || v.image === image);
        if (still) return still.image;
        return page.dark && entry.dark ? entry.darkImage : entry.thumb;
    }
    function readWallpaper() {
        syncLock = host.readConfig("mangoosrc", "Appearance", "SyncLockWallpaper", "true") !== "false";
        let plugin, image, color;
        if (syncLock) {
            const state = plasma('const d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
                + 'const image = String(d.readConfig("Image", "")); d.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];'
                + 'print(JSON.stringify({ plugin: d.wallpaperPlugin, image: image, color: String(d.readConfig("Color", "")) }));') || {};
            plugin = state.plugin; image = state.image; color = state.color;
        } else {
            plugin = read("kscreenlockerrc", ["Greeter"], "WallpaperPlugin", "org.kde.image");
            image = read("kscreenlockerrc", ["Greeter", "Wallpaper", "org.kde.image", "General"], "Image", "");
            color = read("kscreenlockerrc", ["Greeter", "Wallpaper", "org.kde.color", "General"], "Color", "");
        }
        if (plugin === "org.kde.color") {
            wallpaper = ""; wallpaperColor = color; wallpaperName = i18n("Color");
        } else {
            wallpaperColor = ""; wallpaper = image ? thumbFor(image) : "";
        }
    }
    Component.onCompleted: readWallpaper()
    // Back from choosing a wallpaper: show the new one.
    onVisibleChanged: if (visible) readWallpaper()
    function setSync(on) {
        syncLock = on;
        host.writeConfig("mangoosrc", "Appearance", "SyncLockWallpaper", on ? "true" : "false");
        if (on) {
            // The lock screen takes the desktop's wallpaper again.
            const state = plasma('const d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
                + 'const image = String(d.readConfig("Image", "")); d.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];'
                + 'print(JSON.stringify({ plugin: d.wallpaperPlugin, image: image, color: String(d.readConfig("Color", "")) }));') || {};
            const plugin = state.plugin === "org.kde.color" ? "org.kde.color" : "org.kde.image";
            host.runText("kwriteconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--key", "WallpaperPlugin", plugin]);
            host.runText("kwriteconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper", "--group", plugin, "--group", "General",
                                           "--key", plugin === "org.kde.color" ? "Color" : "Image", plugin === "org.kde.color" ? state.color : state.image]);
            // The login screen at boot follows the lock screen.
            host.launch("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; exec \"$(command -v mangoos-login-wallpaper-sync || echo /usr/libexec/mangoos-login-wallpaper-sync)\""]);
        }
        readWallpaper();
    }
    function chooseWallpaper() {
        if (syncLock) setSync(false);
        applicationWindow().openSubpage("WallpaperPage.qml", i18n("Lock Screen Wallpaper"), { target: "lock" });
    }
    readonly property string userName: host.runText("sh", ["-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]) || host.runText("whoami", [])
    property date now: new Date()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: page.now = new Date() }

    Item {
        Layout.fillWidth: true
        Layout.topMargin: 10
        implicitHeight: 230
        Rectangle {
            id: preview
            anchors.horizontalCenter: parent.horizontalCenter
            width: 368; height: 230
            radius: 14
            clip: true
            color: page.wallpaperColor || "#3a4a7a"
            border.color: Qt.rgba(0.5, 0.5, 0.5, 0.3)
            Image {
                anchors.fill: parent
                visible: !page.wallpaperColor
                source: page.wallpaper
                sourceSize: Qt.size(736, 460)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Column {
                visible: page.largeClock
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                spacing: -4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(page.now, "ddd MMM d")
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(page.now, "h:mm")
                    color: page.clockStyles[page.clockStyle].outline ? "transparent" : Qt.rgba(1, 1, 1, 0.58)
                    style: page.clockStyles[page.clockStyle].outline ? Text.Outline : Text.Normal
                    styleColor: Qt.rgba(1, 1, 1, 0.9)
                    font.family: page.clockStyles[page.clockStyle].family
                    font.pixelSize: 52
                    font.weight: page.clockWeight
                }
            }
            Text {
                visible: page.showMessage && page.message !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.70
                width: parent.width * 0.7
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: page.message
                color: Qt.rgba(1, 1, 1, 0.92)
                font.pixelSize: 8; font.weight: Font.DemiBold
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                spacing: 2
                Rectangle {
                    visible: page.showUser
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 22; height: 22; radius: 11
                    color: Qt.rgba(1, 1, 1, 0.85)
                    Kirigami.Icon { anchors.centerIn: parent; width: 14; height: 14; source: "user-symbolic"; isMask: true; color: "#555" }
                }
                Text { visible: page.showUser; anchors.horizontalCenter: parent.horizontalCenter; text: page.userName; color: "white"; font.pixelSize: 9; font.weight: Font.DemiBold }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n("Enter Password"); color: Qt.rgba(1, 1, 1, 0.8); font.pixelSize: 7 }
            }
        }
    }

    // ---- Lock screen wallpaper --------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Lock Screen Wallpaper")
            description: page.syncLock ? i18n("Same as Desktop") : page.wallpaperName
            separator: false
            RowLayout {
                spacing: 8
                QQC2.Button {
                    visible: !page.syncLock
                    text: i18n("Use Desktop Wallpaper")
                    onClicked: page.setSync(true)
                }
                QQC2.Button {
                    text: page.syncLock ? i18n("Choose Different…") : i18n("Choose…")
                    onClicked: page.chooseWallpaper()
                }
            }
        }
    }

    // ---- Screen and locking -------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            visible: page.hasBattery
            label: i18n("Turn display off on battery when inactive")
            MacComboBox {
                implicitWidth: 180
                model: page.offShownBattery.map(s => page.offName(s))
                currentIndex: page.offShownBattery.indexOf(page.displayOff("Battery"))
                onActivated: page.setDisplayOff("Battery", page.offShownBattery[currentIndex])
            }
        }
        SettingsRow {
            label: page.hasBattery ? i18n("Turn display off on power adapter when inactive") : i18n("Turn display off when inactive")
            MacComboBox {
                implicitWidth: 180
                model: page.offShownAC.map(s => page.offName(s))
                currentIndex: page.offShownAC.indexOf(page.displayOff("AC"))
                onActivated: page.setDisplayOff("AC", page.offShownAC[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Lock screen automatically")
            MacComboBox {
                implicitWidth: 180
                model: page.lockShown.map(m => page.minutesName(m))
                currentIndex: page.lockShown.indexOf(page.autolock ? page.timeout : 0)
                onActivated: {
                    const m = page.lockShown[currentIndex];
                    page.autolock = m > 0;
                    page.write("kscreenlockerrc", ["Daemon"], "Autolock", m > 0, () => {
                        if (m > 0) page.write("kscreenlockerrc", ["Daemon"], "Timeout", m, () => page.reloadLocker());
                        else page.reloadLocker();
                    });
                    if (m > 0) page.timeout = m;
                }
            }
        }
        SettingsRow {
            label: i18n("Require password after screen saver begins or display is turned off")
            MacComboBox {
                implicitWidth: 180
                model: page.graceShown.map(s => page.graceName(s))
                currentIndex: page.graceShown.indexOf(page.grace)
                onActivated: { page.grace = page.graceShown[currentIndex]; page.write("kscreenlockerrc", ["Daemon"], "LockGrace", page.grace, () => page.reloadLocker()); }
            }
        }
        SettingsRow {
            label: i18n("Lock after waking from sleep")
            MacSwitch {
                checked: page.lockOnResume
                onToggled: { page.lockOnResume = checked; page.write("kscreenlockerrc", ["Daemon"], "LockOnResume", checked, () => page.reloadLocker()); }
            }
        }
    }

    // ---- What the lock screen shows ------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Show user name and photo")
            MacSwitch {
                checked: page.showUser
                onToggled: { page.showUser = checked; page.write("kscreenlockerrc", page.lnf, "showUserNameAndPhoto", checked); }
            }
        }
        SettingsRow {
            label: i18n("Show message when locked")
            description: page.showMessage && page.message ? "“" + page.message + "”" : ""
            separator: false
            RowLayout {
                spacing: 8
                MacSwitch {
                    checked: page.showMessage
                    onToggled: {
                        page.showMessage = checked;
                        page.write("kscreenlockerrc", page.lnf, "showLockMessage", checked);
                        if (checked && !page.message) messageDialog.open();
                    }
                }
                QQC2.Button { text: i18n("Set…"); onClicked: messageDialog.open() }
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        Layout.topMargin: 6
        QQC2.Button {
            text: i18n("Accessibility Options…")
            onClicked: applicationWindow().openPage("accessibility")
        }
    }

    // macOS: "Set a message to appear on the lock screen".
    Kirigami.Dialog {
        id: messageDialog
        title: i18n("Message When Locked")
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        padding: Kirigami.Units.largeSpacing
        preferredWidth: Kirigami.Units.gridUnit * 24
        onOpened: messageField.text = page.message
        onAccepted: {
            page.message = messageField.text.trim();
            page.write("kscreenlockerrc", page.lnf, "lockMessage", page.message);
            if (page.message && !page.showMessage) {
                page.showMessage = true;
                page.write("kscreenlockerrc", page.lnf, "showLockMessage", true);
            }
        }
        ColumnLayout {
            QQC2.Label { text: i18n("Set a message to appear on the lock screen:"); Layout.fillWidth: true; wrapMode: Text.Wrap }
            QQC2.TextArea { id: messageField; Layout.fillWidth: true; Layout.preferredHeight: 80; wrapMode: TextEdit.Wrap }
        }
    }

    // ---- The clock -------------------------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Clock")
        SettingsRow {
            label: i18n("Show large clock")
            MacComboBox {
                implicitWidth: 180
                model: [i18n("On Lock Screen"), i18n("Never")]
                currentIndex: page.largeClock ? 0 : 1
                onActivated: { page.largeClock = currentIndex === 0; page.write("kscreenlockerrc", page.lnf, "alwaysShowClock", page.largeClock); }
            }
        }
        // The styles, each shown as "12" in its own type, as on macOS.
        Item {
            Layout.fillWidth: true
            implicitHeight: 84
            enabled: page.largeClock
            opacity: page.largeClock ? 1 : 0.45
            RowLayout {
                anchors.centerIn: parent
                spacing: 10
                Repeater {
                    model: page.clockStyles
                    delegate: Rectangle {
                        id: styleTile
                        required property var modelData
                        required property int index
                        implicitWidth: 66; implicitHeight: 66
                        radius: 10
                        color: styleHover.hovered ? Qt.rgba(0.5, 0.5, 0.5, 0.12) : "transparent"
                        border.width: page.clockStyle === index ? 2 : 0
                        border.color: Kirigami.Theme.highlightColor
                        Text {
                            anchors.centerIn: parent
                            text: "12"
                            color: styleTile.modelData.outline ? "transparent" : Kirigami.Theme.textColor
                            style: styleTile.modelData.outline ? Text.Outline : Text.Normal
                            styleColor: Kirigami.Theme.textColor
                            font.family: styleTile.modelData.family
                            font.pixelSize: 36
                            font.weight: page.clockWeight
                        }
                        HoverHandler { id: styleHover }
                        TapHandler { onTapped: { page.clockStyle = styleTile.index; page.write("kscreenlockerrc", page.lnf, "clockStyle", styleTile.index); } }
                    }
                }
            }
        }
        SettingsRow {
            label: i18n("Weight")
            separator: false
            enabled: page.largeClock
            MacSliderBar {
                implicitWidth: 280
                from: 200; to: 900
                stepSize: 100
                snapMode: QQC2.Slider.SnapAlways
                value: page.clockWeight
                onMoved: page.clockWeight = value
                onPressedChanged: if (!pressed) page.write("kscreenlockerrc", page.lnf, "clockWeight", page.clockWeight)
            }
        }
    }
}
