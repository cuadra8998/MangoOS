// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: Notification Center's small Batteries widget (as on macOS): a ring
// per device, filled to its charge, the computer first, then anything with a
// battery that's connected (mouse, headphones...). Up to four, two by two.
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.battery as Power
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/ControlStyle.js" as Style

Controls.NotificationSurface {
    id: widget
    materialComponent: "notifications"
    cornerRadius: 22
    padding: 0; leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0

    Power.BatteryControlModel { id: power }
    // [{name, percent, charging, icon}], computer first.
    readonly property var devices: {
        const list = [];
        if (power.hasInternalBatteries)
            list.push({ name: i18n("This Computer"), percent: power.percent, icon: "computer-laptop",
                        charging: power.pluggedIn });
        for (let r = 0; r < peripherals.count && list.length < 4; ++r) {
            const item = peripherals.itemAt(r);
            if (item && item.shown)
                list.push({ name: item.name, percent: item.percent, icon: item.iconName, charging: false });
        }
        return list;
    }
    // The model's rows, read through a Repeater (it's a QAbstractListModel).
    Repeater {
        id: peripherals
        model: power
        delegate: Item {
            required property var model
            readonly property bool shown: model.IsPowerSupply === false && model.Percent !== undefined
            readonly property string name: model.PrettyName ?? ""
            readonly property int percent: model.Percent ?? 0
            readonly property string iconName: /mouse/i.test(name) ? "input-mouse" : /keyboard/i.test(name) ? "input-keyboard"
                : /head|buds|ear/i.test(name) ? "audio-headphones" : /pad|controller/i.test(name) ? "input-gamepad" : "battery"
        }
    }
    function ink(item, base) {
        const window = item.Window.window;
        return window && typeof window.foregroundFor === "function" ? window.foregroundFor(item, base) : base;
    }
    Accessible.role: Accessible.Grouping
    Accessible.name: devices.map(d => i18n("%1: %2%", d.name, d.percent)).join(", ")

    contentItem: Item {
        // No battery at all (a desktop): say so, as macOS does.
        Text {
            anchors.centerIn: parent
            visible: widget.devices.length === 0
            text: i18n("No Batteries")
            color: widget.ink(this, Kirigami.Theme.textColor)
            opacity: 0.6
            font.family: Style.family; font.pixelSize: 12
        }
        Grid {
            id: grid
            readonly property int ring: widget.devices.length > 1 ? 54 : 96
            anchors.centerIn: parent
            anchors.verticalCenterOffset: widget.devices.length === 1 ? -8 : 0
            columns: widget.devices.length > 1 ? 2 : 1
            columnSpacing: 18; rowSpacing: 14
            Repeater {
                model: widget.devices
                delegate: Item {
                    id: device
                    required property var modelData
                    readonly property color level: modelData.percent <= 20 && !modelData.charging ? "#ff453a" : "#30d158"
                    width: grid.ring; height: grid.ring
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)
                            strokeWidth: grid.ring > 60 ? 7 : 5
                            capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: grid.ring / 2; centerY: grid.ring / 2
                                radiusX: grid.ring / 2 - 4; radiusY: radiusX; startAngle: -90; sweepAngle: 360 }
                        }
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: device.level
                            strokeWidth: grid.ring > 60 ? 7 : 5
                            capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: grid.ring / 2; centerY: grid.ring / 2
                                radiusX: grid.ring / 2 - 4; radiusY: radiusX; startAngle: -90
                                sweepAngle: 360 * Math.max(0, Math.min(100, device.modelData.percent)) / 100 }
                        }
                    }
                    Kirigami.Icon {
                        id: glyph
                        anchors.centerIn: parent
                        width: grid.ring * 0.38; height: width
                        source: device.modelData.icon + "-symbolic"
                        fallback: device.modelData.icon
                        isMask: true
                        color: widget.ink(glyph, Kirigami.Theme.textColor)
                    }
                    Kirigami.Icon {
                        visible: device.modelData.charging
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: glyph.bottom
                        width: grid.ring * 0.16; height: width
                        source: Qt.resolvedUrl("../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/symbols/mttkde-control-battery-charging.svg")
                        isMask: true
                        color: device.level
                    }
                }
            }
        }
        // One device: its charge in large type under the ring, like macOS.
        Text {
            id: percent
            visible: widget.devices.length === 1
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: grid.bottom; anchors.topMargin: 6
            text: widget.devices.length === 1 ? i18n("%1%", widget.devices[0].percent) : ""
            color: widget.ink(percent, Kirigami.Theme.textColor)
            font.family: Style.family; font.pixelSize: 17; font.weight: Font.DemiBold
        }
    }
}
