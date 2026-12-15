// SPDX-License-Identifier: GPL-3.0-or-later
// Privacy & Security, as on macOS Tahoe: the Privacy card, the kinds of
// access apps can have (each opening the apps that have asked), then
// Security. Backed by Flatpak's sandbox: overrides and the portal
// permission store. macOS rows with nothing behind them on Linux are left
// out (Calendars, Contacts, Photos, Microphone, Local Network, Lockdown
// Mode, Analytics...).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Privacy & Security")

    FlatpakPermissions { id: perms; host: page.host }
    Component.onCompleted: perms.load()
    // Back from an app list: show its changes.
    onVisibleChanged: if (visible && perms.loaded) perms.load()

    readonly property var categories: [
        { key: "location", title: i18n("Location Services"), icon: "location-services-active-symbolic", tint: "#0a84ff", countRight: true },
        { key: "bluetooth", title: i18n("Bluetooth"), icon: "network-bluetooth-symbolic", tint: "#0a84ff" },
        { key: "camera", title: i18n("Camera"), icon: "camera-photo-symbolic", tint: "#8e8e93" },
        { key: "files", title: i18n("Files & Folders"), icon: "folder-symbolic", tint: "#5ac8fa" },
        { key: "fulldisk", title: i18n("Full Disk Access"), icon: "drive-harddisk-symbolic", tint: "#8e8e93" },
    ]
    function summary(key) {
        if (!perms.loaded) return "";
        const n = perms.count(key);
        return n === 0 ? i18n("None") : i18np("%1 app", "%1 apps", n);
    }

    property bool encrypted: false
    Timer {
        running: true; interval: 1
        onTriggered: host.runAsync("lsblk", ["-rno", "TYPE"], (code, out) => page.encrypted = out.split("\n").includes("crypt"))
    }

    // ---- Privacy card --------------------------------------------------------------------------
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
                    color: "#0a84ff"
                    Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: "security-high-symbolic"; isMask: true; color: "white" }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    QQC2.Label { text: i18n("Privacy"); font.weight: Font.DemiBold }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        text: i18n("Control which apps can access your location, camera, files and devices. These settings apply to apps from Flathub, which run in their own sandbox.")
                    }
                }
            }
        }
    }

    // ---- Kinds of access ------------------------------------------------------------------------
    SettingsGroup {
        Repeater {
            model: page.categories
            delegate: QQC2.ItemDelegate {
                id: row
                required property var modelData
                required property int index
                Layout.fillWidth: true
                implicitHeight: modelData.countRight ? 44 : 52
                leftPadding: 12; rightPadding: 12
                background: Rectangle {
                    color: Kirigami.Theme.textColor
                    opacity: row.down ? 0.10 : row.hovered ? 0.05 : 0
                    Rectangle {
                        visible: row.index < page.categories.length - 1
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left; anchors.leftMargin: 48
                        anchors.right: parent.right; anchors.rightMargin: 12
                        height: 1
                        color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
                    }
                }
                contentItem: RowLayout {
                    spacing: 12
                    Rectangle {
                        implicitWidth: 24; implicitHeight: 24; radius: 6
                        color: row.modelData.tint
                        Kirigami.Icon { anchors.centerIn: parent; width: 15; height: 15; source: row.modelData.icon; isMask: true; color: "white" }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        QQC2.Label { text: row.modelData.title; Layout.fillWidth: true; elide: Text.ElideRight }
                        QQC2.Label {
                            visible: !row.modelData.countRight
                            text: page.summary(row.modelData.key)
                            opacity: 0.55
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                        }
                    }
                    QQC2.Label {
                        visible: !!row.modelData.countRight && perms.loaded
                        text: perms.loaded ? perms.count(row.modelData.key) : ""
                        opacity: 0.55
                    }
                    Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "go-next-symbolic"; opacity: 0.45 }
                }
                onClicked: applicationWindow().openSubpage("PrivacyAppsPage.qml", modelData.title,
                    { category: modelData.key, categoryTitle: modelData.title, categoryIcon: modelData.icon, categoryTint: modelData.tint })
            }
        }
    }

    // ---- Security -------------------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Security")
        footer: i18n("Apps installed with MangoOS itself aren't sandboxed, so they don't appear in these lists.")
        SettingsRow {
            label: i18n("Disk Encryption")
            description: page.encrypted ? i18n("Your startup disk is encrypted. It's unlocked with your password when the computer starts.")
                                        : i18n("Your startup disk isn't encrypted. Encryption can only be turned on when MangoOS is installed.")
            separator: false
            QQC2.Label { text: page.encrypted ? i18n("On") : i18n("Off"); opacity: 0.55 }
        }
    }
}
