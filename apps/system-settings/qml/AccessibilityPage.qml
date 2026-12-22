// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility, as in macOS 26: a heading, then rows grouped by Vision,
// Hearing and Motor, each opening its own page. The pages are KDE's
// Accessibility module, opened on one category with its own sidebar hidden:
// at the window's fixed width there is no room for a second sidebar.
// Display is MangoOS's own page (its Pointer section, shake to locate included).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Accessibility")

    // KDE's categories, in the order its module lists them.
    function open(category, title) {
        applicationWindow().openSubpage("kcm_access", title, { kcmCategory: category });
    }

    hasHeader: true
    PageHeader {
        title: i18n("Accessibility")
        iconSource: Qt.resolvedUrl("../images/sidebar/accessibility.svg")
        tint: "#1e88f6"
        text: i18n("Personalize your computer in ways that work best for you, such as zooming in, filtering colors and making keys easier to use.")
    }

    SettingsGroup {
        title: i18n("Vision")
        SettingsLinkRow { label: i18n("Screen Reader"); iconName: "audio-speakers-symbolic"; tint: "#1e88f6"; onClicked: page.open(6, label) }
        SettingsLinkRow { label: i18n("Zoom"); iconName: "zoom-in-symbolic"; tint: "#1e88f6"; onClicked: page.open(0, label) }
        SettingsLinkRow { label: i18n("Display"); iconName: "video-display-symbolic"; tint: "#1e88f6"; onClicked: applicationWindow().openSubpage("AccessibilityDisplayPage.qml", label) }
        SettingsLinkRow { label: i18n("Color Filters"); iconName: "color-management-symbolic"; tint: "#1e88f6"; onClicked: page.open(7, label) }
        SettingsLinkRow { label: i18n("Invert Colors"); iconName: "contrast-symbolic"; tint: "#1e88f6"; separator: false; onClicked: page.open(8, label) }
    }
    SettingsGroup {
        title: i18n("Hearing")
        SettingsLinkRow { label: i18n("Flash the Screen"); value: i18n("System Bell"); iconName: "audio-volume-high-symbolic"; tint: "#ff3b30"; separator: false; onClicked: page.open(1, label) }
    }
    SettingsGroup {
        title: i18n("Motor")
        SettingsLinkRow { label: i18n("Sticky Keys"); value: i18n("Modifier Keys"); iconName: "input-keyboard-symbolic"; tint: "#34c759"; onClicked: page.open(2, label) }
        SettingsLinkRow { label: i18n("Slow & Bounce Keys"); value: i18n("Keyboard Filters"); iconName: "preferences-desktop-keyboard-symbolic"; tint: "#34c759"; onClicked: page.open(3, label) }
        SettingsLinkRow { label: i18n("Mouse Keys"); iconName: "input-mouse-symbolic"; tint: "#34c759"; onClicked: page.open(4, label) }
        SettingsLinkRow { label: i18n("Dwell Control"); iconName: "cursor-arrow-symbolic"; tint: "#34c759"; separator: false; onClicked: page.open(5, label) }
    }
}
