// SPDX-License-Identifier: GPL-3.0-or-later
// Notifications, as on macOS Tahoe: general options, then every app that
// has sent notifications, each opening its own page. Backed by Plasma's
// notification settings (the same as Focus and Notification Center).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notifications

SettingsPage {
    id: page
    title: i18n("Notifications")

    Notifications.Settings { id: settings; live: true }
    function save() { settings.save(); }

    // Background services have no app entry: their everyday names.
    readonly property var services: ({
        "org.kde.powerdevil": { name: i18n("Power Management"), icon: "preferences-system-power-management" },
        "org.kde.kdeconnect.daemon": { name: i18n("Phone Link (KDE Connect)"), icon: "kdeconnect" },
        "org.kde.drkonqi": { name: i18n("Crash Reporter"), icon: "tools-report-bug" },
        "vlc": { name: "VLC", icon: "vlc" },
        "@other": { name: i18n("Other Apps"), icon: "applications-other" },
    })
    function info(id) { return services[id] || host.appInfo(id); }
    // macOS's summary under each app: what it may do.
    function summary(id) {
        const b = settings.applicationBehavior(id);
        const parts = [];
        // KDE's flags: 2 banners, 4 during Do Not Disturb, 8 Notification Center, 16 badges.
        if (b & 2) parts.push(i18n("Banners"));
        if (b & 8) parts.push(i18n("Notification Center"));
        if (b & 16) parts.push(i18n("Badges"));
        return parts.length ? parts.join(", ") : i18n("Off");
    }
    readonly property var apps: (settings.knownApplications || [])
        .map(id => ({ id: id, name: info(id).name, icon: info(id).icon }))
        .sort((a, b) => a.name.localeCompare(b.name))
    property int revision: 0   // re-read summaries after a change on an app's page
    onVisibleChanged: if (visible) revision++

    // ---- Heading card, as on macOS ------------------------------------------------------
    SettingsGroup {
        Item {
            Layout.fillWidth: true
            implicitHeight: headRow.implicitHeight + 24
            RowLayout {
                id: headRow
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 30; implicitHeight: 30; radius: 7
                    color: "#ff3b30"
                    Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: "notifications-symbolic"; isMask: true; color: "white" }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    QQC2.Label { text: i18n("Notifications"); font.weight: Font.DemiBold }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        text: i18n("Customize when and how notifications appear, if they play a sound, and which apps can send them.")
                    }
                }
            }
        }
    }

    // ---- Notification Center -------------------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 14
        Layout.leftMargin: 4
        spacing: 2
        QQC2.Label { text: i18n("Notification Center"); font.weight: Font.DemiBold }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            opacity: 0.6
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            text: i18n("Notification Center shows your notifications in the top-right corner of your screen. You can show and hide it by clicking the clock in the menu bar.")
        }
    }
    SettingsGroup {
        Layout.topMargin: 2
        SettingsRow { label: i18n("Show Notifications:") }
        SettingsRow {
            label: "     " + i18n("when mirroring or sharing the display")
            MacComboBox {
                implicitWidth: 190
                model: [i18n("Notifications Off"), i18n("Notifications On")]
                currentIndex: !settings.inhibitNotificationsWhenScreensMirrored && !settings.inhibitNotificationsWhenScreenSharing ? 1 : 0
                onActivated: {
                    settings.inhibitNotificationsWhenScreensMirrored = currentIndex === 0;
                    settings.inhibitNotificationsWhenScreenSharing = currentIndex === 0;
                    page.save();
                }
            }
        }
        SettingsRow {
            label: i18n("Play sound for notifications")
            MacSwitch {
                checked: !settings.notificationSoundsInhibited
                onToggled: { settings.notificationSoundsInhibited = !checked; page.save(); }
            }
        }
        SettingsRow {
            label: i18n("Show less important notifications")
            description: i18n("Such as an app's background tasks finishing")
            separator: false
            MacSwitch {
                checked: settings.lowPriorityPopups
                onToggled: { settings.lowPriorityPopups = checked; page.save(); }
            }
        }
    }

    SettingsGroup {
        title: i18n("Application Notifications")
        Repeater {
            model: page.apps
            delegate: QQC2.ItemDelegate {
                id: appRow
                required property var modelData
                required property int index
                Layout.fillWidth: true
                implicitHeight: 48
                leftPadding: 12; rightPadding: 12
                background: Rectangle {
                    color: Kirigami.Theme.textColor
                    opacity: appRow.down ? 0.10 : appRow.hovered ? 0.05 : 0
                    Rectangle {
                        visible: appRow.index < page.apps.length - 1
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left; anchors.leftMargin: 52
                        anchors.right: parent.right; anchors.rightMargin: 12
                        height: 1
                        color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
                    }
                }
                contentItem: RowLayout {
                    spacing: 12
                    Kirigami.Icon { implicitWidth: 28; implicitHeight: 28; source: appRow.modelData.icon }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        QQC2.Label { text: appRow.modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                        QQC2.Label {
                            text: { page.revision; return page.summary(appRow.modelData.id); }
                            opacity: 0.55
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                        }
                    }
                    Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "go-next-symbolic"; opacity: 0.45 }
                }
                onClicked: applicationWindow().openSubpage("NotificationAppPage.qml", modelData.name,
                    { appId: modelData.id, appName: modelData.name, appIcon: modelData.icon })
            }
        }
    }
}
