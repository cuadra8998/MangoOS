// SPDX-License-Identifier: GPL-3.0-or-later
// Focus, as on macOS Tahoe: Do Not Disturb, when it turns on by itself, and
// which notifications still get through. Backed by Plasma's notification
// settings, so Control Center's Focus tile and this page agree.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notifications

SettingsPage {
    id: page
    title: i18n("Focus")

    Notifications.Settings { id: settings; live: true }
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: page.now = new Date() }

    readonly property bool byApp: settings.notificationsInhibitedByApplication
    readonly property bool on: settings.notificationsInhibitedUntil > now || byApp
    readonly property bool untilOff: settings.notificationsInhibitedUntil.getTime() - now.getTime() > 365 * 86400000

    function save() { settings.save(); }
    function setOn(enabled) {
        settings.notificationsInhibitedUntil = enabled ? new Date(Date.now() + 100 * 365 * 86400000) : new Date(0);
        save();
    }
    // Background services have no app entry: give them their everyday names.
    readonly property var services: ({
        "org.kde.powerdevil": { name: i18n("Power Management"), icon: "preferences-system-power-management" },
        "org.kde.kdeconnect.daemon": { name: i18n("Phone Link (KDE Connect)"), icon: "kdeconnect" },
    })
    function info(id) { return services[id] || host.appInfo(id); }
    function appName(id) { return info(id).name; }

    // ---- Heading ---------------------------------------------------------------------------
    hasHeader: true
    PageHeader {
        title: i18n("Focus")
        tint: "#5e5ce6"
        iconSource: Qt.resolvedUrl("../images/focus-moon.svg")
        iconScale: 0.54
        text: i18n("Silence notifications while you work or play. Focus can turn on by itself when you start a game or share your screen.")
    }

    // ---- Do Not Disturb ------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Do Not Disturb")
            description: page.byApp ? i18n("Turned on by %1", (settings.notificationInhibitionApplications || []).map(a => page.appName(a)).join(", ") || i18n("an app"))
                : !page.on ? i18n("Off")
                : page.untilOff ? i18n("On")
                : i18n("On until %1", Qt.formatTime(settings.notificationsInhibitedUntil, Qt.locale().timeFormat(Locale.ShortFormat)))
            separator: false
            QQC2.Switch {
                checked: page.on
                enabled: !page.byApp
                onToggled: page.setOn(checked)
            }
        }
    }

    // ---- Turns on by itself ----------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Turn On Automatically")
        SettingsRow {
            label: i18n("When playing a game or using an app in full screen")
            QQC2.Switch {
                checked: settings.inhibitNotificationsWhenFullscreen
                onToggled: { settings.inhibitNotificationsWhenFullscreen = checked; page.save(); }
            }
        }
        SettingsRow {
            label: i18n("When mirroring the display")
            QQC2.Switch {
                checked: settings.inhibitNotificationsWhenScreensMirrored
                onToggled: { settings.inhibitNotificationsWhenScreensMirrored = checked; page.save(); }
            }
        }
        SettingsRow {
            label: i18n("When sharing the screen")
            separator: false
            QQC2.Switch {
                checked: settings.inhibitNotificationsWhenScreenSharing
                onToggled: { settings.inhibitNotificationsWhenScreenSharing = checked; page.save(); }
            }
        }
    }

    // ---- What still gets through -------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Allowed Notifications")
        footer: i18n("These apps can still show notifications while Do Not Disturb is on.")
        SettingsRow {
            label: i18n("Time Sensitive Notifications")
            description: i18n("Critical alerts, such as a low battery")
            QQC2.Switch {
                checked: settings.criticalPopupsInDoNotDisturbMode
                onToggled: { settings.criticalPopupsInDoNotDisturbMode = checked; page.save(); }
            }
        }
        Repeater {
            id: allowedApps
            model: settings.doNotDisturbPopupWhitelistedApplications || []
            delegate: SettingsRow {
                id: appRow
                required property string modelData
                readonly property var info: page.info(modelData)
                label: info.name
                RowLayout {
                    spacing: 8
                    Kirigami.Icon { implicitWidth: 20; implicitHeight: 20; source: appRow.info.icon }
                    QQC2.Button {
                        icon.name: "list-remove-symbolic"
                        display: QQC2.AbstractButton.IconOnly
                        flat: true
                        QQC2.ToolTip.text: i18n("Don't allow")
                        QQC2.ToolTip.visible: hovered
                        onClicked: {
                            settings.doNotDisturbPopupWhitelistedApplications = (settings.doNotDisturbPopupWhitelistedApplications || []).filter(a => a !== modelData);
                            page.save();
                        }
                    }
                }
            }
        }
        SettingsRow {
            label: i18n("Allow an app")
            separator: false
            QQC2.ComboBox {
                id: addApp
                implicitWidth: 220
                // Apps that have sent notifications before, not yet allowed.
                readonly property var choices: (settings.knownApplications || [])
                    .filter(a => !(settings.doNotDisturbPopupWhitelistedApplications || []).includes(a))
                    .map(a => ({ id: a, name: page.appName(a) }))
                    .sort((a, b) => a.name.localeCompare(b.name))
                model: [i18n("Choose…")].concat(choices.map(c => c.name))
                onActivated: index => {
                    if (index > 0) {
                        settings.doNotDisturbPopupWhitelistedApplications = (settings.doNotDisturbPopupWhitelistedApplications || []).concat([choices[index - 1].id]);
                        page.save();
                    }
                    currentIndex = 0;
                }
            }
        }
    }
}
