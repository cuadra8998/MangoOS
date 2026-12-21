// SPDX-License-Identifier: GPL-3.0-or-later
// The desktop's Show View Options (Ctrl+J), as on macOS: stack or sort,
// icon size, grid spacing, text size, label position, item info and icon
// preview. Changes apply at once.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Window {
    id: options
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: qsTr("Desktop")
    width: 280
    height: content.implicitHeight + 56
    onVisibleChanged: if (visible) { x = Screen.width - width - 160; y = 120; requestActivate(); }

    function value(key, fallback) { return host.setting(key, fallback); }
    function set(key, v) { host.setSetting(key, v); }

    Native.ControlGlass {
        window: options
        maskWindow: false
        surfaces: [{ x: 0, y: 0, width: options.width, height: options.height, radius: 18 }]
    }
    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Ink.tint(0.88)
        border.color: Ink.wash(0.12)
    }
    Item {
        width: parent.width
        height: 36
        DragHandler { target: null; onActiveChanged: if (active) options.startSystemMove() }
        Rectangle {
            x: 14; anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13; radius: 6.5
            color: "#ff5f57"
            TapHandler { onTapped: options.close() }
        }
        Text { anchors.centerIn: parent; text: options.title; color: Ink.text; font.pixelSize: 13; font.weight: Font.DemiBold }
    }
    component Label: Text { color: Ink.text; font.pixelSize: 12 }
    component Line: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Ink.wash(0.1) }
    readonly property var sortKeys: [["none", qsTr("None")], ["name", qsTr("Name")], ["kind", qsTr("Kind")],
        ["opened", qsTr("Date Last Opened")], ["added", qsTr("Date Added")], ["modified", qsTr("Date Modified")],
        ["created", qsTr("Date Created")], ["size", qsTr("Size")], ["tags", qsTr("Tags")]]

    ColumnLayout {
        id: content
        x: 16; y: 42
        width: parent.width - 32
        spacing: 8
        QQC2.CheckBox {
            text: qsTr("Use Stacks")
            checked: options.value("DesktopStacks", false)
            onToggled: options.set("DesktopStacks", checked)
            palette.windowText: Ink.text
        }
        RowLayout {
            Label { text: options.value("DesktopStacks", false) ? qsTr("Group by:") : qsTr("Sort by:") }
            QQC2.ComboBox {
                Layout.fillWidth: true
                readonly property bool stacks: options.value("DesktopStacks", false)
                readonly property var keys: stacks ? options.sortKeys.filter(k => ["kind", "opened", "added", "modified", "created", "tags"].indexOf(k[0]) >= 0) : options.sortKeys
                model: keys.map(k => k[1])
                currentIndex: Math.max(0, keys.findIndex(k => k[0] === options.value(stacks ? "DesktopStackGroup" : "DesktopSortBy", stacks ? "kind" : "none")))
                onActivated: options.set(stacks ? "DesktopStackGroup" : "DesktopSortBy", keys[currentIndex][0])
            }
        }
        Line {}
        Label { text: qsTr("Icon size: %1 × %1").arg(iconSlider.value) }
        QQC2.Slider {
            id: iconSlider
            Layout.fillWidth: true
            from: 16; to: 128; stepSize: 4
            value: options.value("DesktopIconSize", 84)
            onMoved: options.set("DesktopIconSize", value)
        }
        Label { text: qsTr("Grid spacing:") }
        QQC2.Slider {
            Layout.fillWidth: true
            from: 0; to: 100; stepSize: 5
            value: options.value("DesktopGridSpacing", 40)
            onMoved: options.set("DesktopGridSpacing", value)
        }
        Line {}
        RowLayout {
            Label { text: qsTr("Text size:") }
            QQC2.ComboBox {
                Layout.fillWidth: true
                model: [10, 11, 12, 13, 14, 15, 16]
                currentIndex: Math.max(0, model.indexOf(Number(options.value("DesktopTextSize", 13))))
                onActivated: options.set("DesktopTextSize", model[currentIndex])
            }
        }
        Label { text: qsTr("Label position:") }
        RowLayout {
            QQC2.RadioButton {
                text: qsTr("Bottom")
                checked: options.value("DesktopLabelPosition", "bottom") === "bottom"
                onToggled: if (checked) options.set("DesktopLabelPosition", "bottom")
                palette.windowText: Ink.text
            }
            QQC2.RadioButton {
                text: qsTr("Right")
                checked: options.value("DesktopLabelPosition", "bottom") === "right"
                onToggled: if (checked) options.set("DesktopLabelPosition", "right")
                palette.windowText: Ink.text
            }
        }
        QQC2.CheckBox {
            text: qsTr("Show item info")
            checked: options.value("DesktopItemInfo", true)
            onToggled: options.set("DesktopItemInfo", checked)
            palette.windowText: Ink.text
        }
        QQC2.CheckBox {
            text: qsTr("Show icon preview")
            checked: options.value("DesktopIconPreview", true)
            onToggled: options.set("DesktopIconPreview", checked)
            palette.windowText: Ink.text
        }
    }
}
