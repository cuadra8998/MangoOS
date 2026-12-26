// SPDX-License-Identifier: GPL-3.0-or-later
// Linux: the settings macOS has no page for but Linux and KDE offer, so
// nothing configurable is missing from MangoOS. Each row opens KDE's own
// page. Left out on purpose: anything MangoOS's own pages already cover
// (displays, sound, notifications, users, keyboard...) and the theme pages
// that would undo MangoOS's look (colours, window decorations, icon and
// Plasma themes, splash screen; Appearance > Icons & Fonts and Window
// Style handle those).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Linux")

    // [title, KDE module, icon, tile colour]
    readonly property var groups: [
        { title: i18n("Windows & Desktops"), rows: [
            [i18n("Window Behavior"), "kcm_kwinoptions", "focus-windows-symbolic", "#1e88f6"],
            [i18n("Window Rules"), "kcm_kwinrules", "view-filter-symbolic", "#1e88f6"],
            [i18n("Task Switcher"), "kcm_kwintabbox", "window-keep-above-symbolic", "#1e88f6"],
            [i18n("Virtual Desktops"), "kcm_kwin_virtualdesktops", "desktop-symbolic", "#1e88f6"],
            [i18n("Desktop Effects"), "kcm_kwin_effects", "special-effects-symbolic", "#5e5ce6"],
            [i18n("Window Manager Scripts"), "kcm_kwin_scripts", "dialog-scripts-symbolic", "#5e5ce6"],
            [i18n("Animation Speed"), "kcm_animations", "animation-stage-symbolic", "#5e5ce6"],
            [i18n("General Behavior"), "kcm_workspace", "configure-symbolic", "#8e8e93"],
            [i18n("Activities"), "kcm_activities", "activities-symbolic", "#8e8e93"],
            [i18n("Legacy X11 App Support"), "kcm_kwinxwayland", "window-symbolic", "#8e8e93"],
        ] },
        { title: i18n("Fonts, Pointers & Sounds"), rows: [
            [i18n("Fonts"), "kcm_fonts", "preferences-desktop-font-symbolic", "#8e8e93"],
            [i18n("Font Management"), "kcm_fontinst", "font-select-symbolic", "#8e8e93"],
            [i18n("Cursors"), "kcm_cursortheme", "cursor-arrow-symbolic", "#8e8e93"],
            [i18n("Sound Theme"), "kcm_soundtheme", "preferences-desktop-sound-symbolic", "#ff2d55"],
        ] },
        { title: i18n("Apps & Files"), rows: [
            [i18n("Default Apps"), "kcm_componentchooser", "preferences-desktop-default-applications-symbolic", "#1e88f6"],
            [i18n("File Types"), "kcm_filetypes", "document-open-symbolic", "#1e88f6"],
            [i18n("File Search Indexing"), "kcm_baloofile", "file-search-symbolic", "#8e8e93"],
            [i18n("Spotlight Results"), "kcm_plasmasearch", "preferences-system-search-symbolic", "#8e8e93"],
            [i18n("Recent Files"), "kcm_recentFiles", "document-open-recent-symbolic", "#8e8e93"],
            [i18n("Web Search Keywords"), "kcm_webshortcuts", "internet-web-browser-symbolic", "#8e8e93"],
            [i18n("Spell Check"), "kcm_spellchecking", "tools-check-spelling-symbolic", "#8e8e93"],
            [i18n("Folder Locations"), "kcm_desktoppaths", "folder-symbolic", "#5ac8fa"],
        ] },
        { title: i18n("Accounts & Login"), rows: [
            [i18n("Internet Accounts"), "kcm_kaccounts", "applications-internet-symbolic", "#1e88f6"],
            [i18n("Login Screen"), "kcm_plasmalogin", "system-lock-screen-symbolic", "#1c1c1e"],
            [i18n("Passwords (KDE Wallet)"), "kcm_kwallet5", "wallet-closed-symbolic", "#8e8e93"],
            [i18n("Session"), "kcm_smserver", "session-properties-symbolic", "#8e8e93"],
        ] },
        { title: i18n("Network"), rows: [
            [i18n("Personal Hotspot"), "kcm_mobile_hotspot", "network-wireless-hotspot-symbolic", "#34c759"],
            [i18n("Mobile Data"), "kcm_cellular_network", "network-mobile-100-symbolic", "#34c759"],
            [i18n("Proxy"), "kcm_proxy", "preferences-system-network-proxy-symbolic", "#1e88f6"],
            [i18n("Connection Preferences"), "kcm_netpref", "preferences-system-network-symbolic", "#1e88f6"],
            [i18n("Push Notifications"), "kcm_push_notifications", "notifications-symbolic", "#ff3b30"],
        ] },
        { title: i18n("Hardware"), rows: [
            [i18n("Removable Storage"), "kcm_device_automounter", "drive-removable-media-symbolic", "#8e8e93"],
            [i18n("Device Actions"), "kcm_solid_actions", "device-notifier-symbolic", "#8e8e93"],
            [i18n("Thunderbolt"), "kcm_bolt", "network-wired-symbolic", "#8e8e93"],
            [i18n("Drawing Tablet"), "kcm_tablet", "input-tablet-symbolic", "#8e8e93"],
            [i18n("Touchscreen"), "kcm_touchscreen", "device-support-touch-symbolic", "#8e8e93"],
            [i18n("Touchscreen Gestures"), "kcm_kwintouchscreen", "hand-open-symbolic", "#8e8e93"],
            [i18n("On-Screen Keyboard"), "kcm_virtualkeyboard", "input-keyboard-virtual-symbolic", "#8e8e93"],
            [i18n("Cameras"), "kcm_kamera", "camera-photo-symbolic", "#8e8e93"],
            [i18n("Audio CDs"), "kcm_audiocd", "media-optical-audio-symbolic", "#8e8e93"],
        ] },
        { title: i18n("Advanced"), rows: [
            [i18n("Background Services"), "kcm_kded", "services-symbolic", "#8e8e93"],
            [i18n("Graphics Rendering"), "kcm_qtquicksettings", "video-display-symbolic", "#8e8e93"],
            [i18n("User Feedback"), "kcm_feedback", "help-feedback-symbolic", "#8e8e93"],
        ] },
    ]
    // Only modules this system has (a module may be left out of the image).
    function available(rows) { return rows.filter(r => host.moduleName(r[1]) !== ""); }

    SettingsGroup {
        Item {
            Layout.fillWidth: true
            implicitHeight: head.implicitHeight + 24
            RowLayout {
                id: head
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 30; implicitHeight: 30; radius: 7
                    color: "#1c1c1e"
                    Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: Qt.resolvedUrl("../images/linux-penguin.svg"); isMask: true; color: "white" }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    QQC2.Label { text: i18n("Linux"); font.weight: Font.DemiBold }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        text: i18n("More settings from Linux and KDE that macOS has no page for: window behaviour, default apps, file search, login, hardware and more.")
                    }
                }
            }
        }
    }

    Repeater {
        model: page.groups
        delegate: SettingsGroup {
            id: group
            required property var modelData
            readonly property var linkRows: page.available(modelData.rows)
            visible: linkRows.length > 0
            title: modelData.title
            Repeater {
                model: group.linkRows
                delegate: SettingsLinkRow {
                    required property var modelData
                    required property int index
                    label: modelData[0]
                    iconName: modelData[2]
                    tint: modelData[3]
                    separator: index < group.linkRows.length - 1
                    onClicked: applicationWindow().openSubpage(modelData[1], modelData[0])
                }
            }
        }
    }
}
