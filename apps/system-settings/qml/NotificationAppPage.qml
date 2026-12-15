// SPDX-License-Identifier: GPL-3.0-or-later
// One app's notifications, as on macOS: allow them at all, banners, Notification
// Center, during Do Not Disturb, and the badge on its icon.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notifications

SettingsPage {
    id: page
    property string appId
    property string appName
    property string appIcon
    title: appName

    Notifications.Settings { id: settings; live: true }
    // KDE's flags: 2 banners, 4 during Do Not Disturb, 8 Notification Center, 16 badges.
    property int behavior: settings.applicationBehavior(appId)
    function has(flag) { return (behavior & flag) !== 0; }
    function set(flag, on) {
        behavior = on ? (behavior | flag) : (behavior & ~flag);
        settings.setApplicationBehavior(appId, behavior);
        settings.save();
    }
    readonly property bool allowed: has(2) || has(8)

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Layout.bottomMargin: 4
        spacing: 12
        Kirigami.Icon { implicitWidth: 40; implicitHeight: 40; source: page.appIcon }
        QQC2.Label { text: page.appName; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3; font.weight: Font.DemiBold }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Allow notifications")
            separator: false
            MacSwitch {
                checked: page.allowed
                // Off: nothing at all. On: banners and Notification Center.
                onToggled: {
                    page.behavior = checked ? (page.behavior | 2 | 8) : 0;
                    settings.setApplicationBehavior(page.appId, page.behavior);
                    settings.save();
                }
            }
        }
    }

    SettingsGroup {
        enabled: page.allowed
        opacity: page.allowed ? 1 : 0.5
        SettingsRow {
            label: i18n("Show banners")
            description: i18n("Notifications appear in the top-right corner and go away by themselves")
            MacSwitch { checked: page.has(2); onToggled: page.set(2, checked) }
        }
        SettingsRow {
            label: i18n("Show in Notification Center")
            MacSwitch { checked: page.has(8); onToggled: page.set(8, checked) }
        }
        SettingsRow {
            label: i18n("Show during Do Not Disturb")
            MacSwitch { checked: page.has(4); onToggled: page.set(4, checked) }
        }
        SettingsRow {
            label: i18n("Badge app icon")
            separator: false
            MacSwitch { checked: page.has(16); onToggled: page.set(16, checked) }
        }
    }
}
