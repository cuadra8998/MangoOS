// SPDX-License-Identifier: GPL-3.0-or-later
// General > About, laid out like macOS Tahoe's System Settings About page:
// picture, model name and subtitle, a rounded group of details, then the OS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    // The window's body shows through (macOS's wallpaper tinting in dark mode).
    background: null
    title: i18n("About")
    required property var host
    property var info: ({})
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    Component.onCompleted: Qt.callLater(() => { page.info = page.host.runJson("mangoos-about-info"); })

    component Group: Rectangle {
        default property alias rows: column.data
        Layout.fillWidth: true
        Layout.maximumWidth: 520
        Layout.alignment: Qt.AlignHCenter
        implicitHeight: column.implicitHeight
        radius: 10
        color: page.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
        ColumnLayout {
            id: column
            anchors.fill: parent
            spacing: 0
        }
    }
    component Row: Item {
        property string label
        property string value
        property bool last: false
        Layout.fillWidth: true
        // A long value (the processor's name) wraps onto a second line
        // rather than being cut off.
        implicitHeight: Math.max(40, valueLabel.implicitHeight + 18)
        QQC2.Label {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label
        }
        QQC2.Label {
            id: valueLabel
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.62)
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: parent.value
            opacity: 0.7
        }
        Rectangle {
            visible: !parent.last
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 1
            color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
        }
    }

    ColumnLayout {
        width: page.width
        spacing: 6

        Image {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            Layout.preferredWidth: page.info.laptop === false ? 96 : 128
            Layout.preferredHeight: page.info.laptop === false ? 96 : 78
            sourceSize.width: 256
            fillMode: Image.PreserveAspectFit
            source: page.info.laptop === false ? "qrc:/images/about-computer.svg" : "qrc:/images/about-laptop.svg"
        }
        Kirigami.Heading {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            level: 1
            font.weight: Font.Bold
            text: page.info.family || " "
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 10
            text: page.info.subtitle || " "
            opacity: 0.55
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }

        Group {
            Row { label: i18n("Name"); value: page.info.family || "" }
            Row { label: i18n("Processor"); value: page.info.processor || "" }
            Row { label: i18n("Graphics"); value: page.info.graphics || "" }
            Row { label: i18n("Memory"); value: page.info.memory || "" }
            Row { label: i18n("Startup disk"); value: page.info.disk_name || "" }
            Row { label: i18n("Serial number"); value: page.info.serial || ""; last: true }
        }

        Kirigami.Heading {
            Layout.fillWidth: true
            Layout.maximumWidth: 520
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 18
            level: 4
            text: page.info.os_label || "MangoOS"
        }
        Group {
            // MangoOS's logo in a circle beside its name and version, as macOS shows its own.
            Item {
                Layout.fillWidth: true
                implicitHeight: 56
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12
                    Rectangle {
                        implicitWidth: 38; implicitHeight: 38; radius: 19
                        color: "#1c1c1e"
                        border.color: Qt.rgba(1, 1, 1, 0.12)
                        Image {
                            anchors.centerIn: parent
                            width: 30; height: 30
                            sourceSize: Qt.size(90, 90)
                            source: Qt.resolvedUrl("../images/mangoos-logo.svg")
                        }
                    }
                    QQC2.Label { text: page.info.os_label || "MangoOS"; font.weight: Font.DemiBold; Layout.fillWidth: true }
                    QQC2.Label { text: page.info.os_version || ""; opacity: 0.7 }
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 14
            spacing: 10
            QQC2.Button {
                text: i18n("Software Update…")
                onClicked: applicationWindow().openSubpage("SoftwareUpdatePage.qml", text)
            }
            QQC2.Button {
                text: i18n("System Report…")
                onClicked: page.host.launch("mangoos-system-information")
            }
        }
    }
}
