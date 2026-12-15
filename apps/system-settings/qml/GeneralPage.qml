// SPDX-License-Identifier: GPL-3.0-or-later
// General, as in macOS Tahoe: a heading, then grouped rows that each open
// their own page.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("General")

    function open(target, title) { applicationWindow().openSubpage(target, title); }

    hasHeader: true
    PageHeader {
        title: i18n("General")
        iconSource: Qt.resolvedUrl("../images/sidebar/general.svg")
        iconScale: 0.82
        text: i18n("Manage your overall setup and preferences, such as software updates, language, startup items and more.")
    }

    SettingsGroup {
        SettingsLinkRow { label: i18n("About"); iconName: "computer-symbolic"; tint: "#8e8e93"; onClicked: page.open("AboutPage.qml", label) }
        SettingsLinkRow { label: i18n("Software Update"); iconName: "system-software-update-symbolic"; tint: "#8e8e93"; onClicked: page.open("SoftwareUpdatePage.qml", label) }
        SettingsLinkRow { label: i18n("Storage"); iconName: "drive-harddisk-symbolic"; tint: "#8e8e93"; separator: false; onClicked: page.open("StoragePage.qml", label) }
    }
    SettingsGroup {
        SettingsLinkRow { label: i18n("Date & Time"); iconName: "preferences-system-time-symbolic"; tint: "#1e88f6"; onClicked: page.open("DateTimePage.qml", label) }
        SettingsLinkRow { label: i18n("Language & Region"); iconName: "preferences-desktop-locale-symbolic"; tint: "#1e88f6"; onClicked: page.open("kcm_regionandlang", label) }
        SettingsLinkRow { label: i18n("Login Items & Extensions"); iconName: "system-run-symbolic"; tint: "#8e8e93"; onClicked: page.open("kcm_autostart", label) }
        SettingsLinkRow { label: i18n("Sharing"); iconName: "folder-remote-symbolic"; tint: "#8e8e93"; separator: false; onClicked: page.open("SharingPage.qml", label) }
    }
    SettingsGroup {
        SettingsLinkRow { label: i18n("Startup Disk"); iconName: "drive-harddisk-root-symbolic"; tint: "#8e8e93"; separator: false; onClicked: page.open("StartupDiskPage.qml", label) }
    }
}
