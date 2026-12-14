// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: Notification Center's small Calendar widget (macOS's month view):
// the month in red, then the days with today in a red circle.
import QtQuick
import org.kde.kirigami as Kirigami
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/ControlStyle.js" as Style

Controls.NotificationSurface {
    id: widget
    materialComponent: "notifications"
    cornerRadius: 22
    padding: 0; leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0

    property date today: new Date()
    readonly property date first: new Date(today.getFullYear(), today.getMonth(), 1, 12)
    readonly property int leading: first.getDay()
    readonly property int count: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    readonly property int weeks: Math.ceil((leading + count) / 7)
    readonly property bool dark: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    readonly property color red: dark ? "#ff494e" : "#ff383e"
    function refresh() { today = new Date() }
    function ink(item, base) {
        const window = item.Window.window;
        return window && typeof window.foregroundFor === "function" ? window.foregroundFor(item, base) : base;
    }

    // Midnight rolls the month over while Notification Center is open.
    Timer { interval: 60000; repeat: true; running: widget.visible; onTriggered: widget.refresh() }
    Accessible.role: Accessible.Grouping
    Accessible.name: today.toLocaleDateString(Qt.locale(), Locale.LongFormat)

    contentItem: Item {
        Text {
            id: month
            x: 16; y: 13
            text: Qt.locale().standaloneMonthName(widget.first.getMonth(), Locale.LongFormat).toLocaleUpperCase()
            color: widget.red
            font.family: Style.family
            font.pixelSize: 11
            font.weight: Font.Bold
        }
        Grid {
            x: 10; y: 30
            columns: 7
            Repeater {
                model: 7 + widget.weeks * 7
                delegate: Item {
                    required property int index
                    readonly property bool heading: index < 7
                    readonly property int weekday: index % 7
                    readonly property int day: index - 6 - widget.leading
                    readonly property bool valid: !heading && day > 0 && day <= widget.count
                    readonly property bool current: valid && day === widget.today.getDate()
                    width: (widget.width - 20) / 7
                    height: heading ? 18 : Math.min(19, (widget.height - 30 - 18 - 8) / widget.weeks)
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(18, parent.height); height: width; radius: width / 2
                        color: widget.red
                        visible: parent.current
                    }
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: parent.heading ? Qt.locale().standaloneDayName(parent.weekday, Locale.NarrowFormat)
                            : parent.valid ? Number(parent.day).toLocaleString(Qt.locale(), 'f', 0) : ""
                        color: parent.current ? "white" : widget.ink(label, Kirigami.Theme.textColor)
                        opacity: parent.heading ? 0.6 : (!parent.current && (parent.weekday === 0 || parent.weekday === 6) ? 0.55 : 1)
                        font.family: Style.family
                        font.pixelSize: 10
                        font.weight: parent.heading ? Font.DemiBold : Font.Medium
                    }
                }
            }
        }
    }
}
