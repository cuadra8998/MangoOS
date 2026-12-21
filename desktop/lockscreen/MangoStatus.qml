// SPDX-License-Identifier: GPL-3.0-or-later
// The top right of the lock and login screens, as macOS 26 draws it: the
// keyboard layout ("U.S." and a keyboard), the battery and Wi-Fi - the
// same battery glyph and Wi-Fi symbols as MangoOS's menu bar. The keyboard
// is drawn here (the icon theme's "keyboard" is a ⌘). Shared by the lock screen and
// the login screen (build/login-greeter.py copies it there).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.private.battery as Power

RowLayout {
    id: status
    // Scale: the screen's height / 1500 (as the lock screen's own unit).
    property real unit: 1
    // The glyphs' height, and the colour (macOS's slightly see-through white).
    readonly property real s: Math.max(13, Math.round(21 * unit))
    readonly property color ink: Qt.rgba(1, 1, 1, 0.9)
    spacing: Math.round(34 * unit)

    // ---- Keyboard layout: "U.S." then a keyboard; click to switch ------------------------------
    Item {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: layoutRow.implicitWidth
        implicitHeight: layoutRow.implicitHeight
      Row {
        id: layoutRow
        spacing: Math.round(9 * status.unit)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            // A two-letter code, with dots for the US layout as macOS writes it.
            text: {
                const code = String(layouts.layoutNames.shortName || "").toUpperCase();
                return code === "US" ? "U.S." : code;
            }
            color: status.ink
            font.family: "Inter"
            font.weight: Font.DemiBold
            font.pixelSize: Math.round(status.s * 1.02)
        }
        Canvas {
            id: keyboard
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(status.s * 1.45); height: Math.round(status.s * 0.98)
            onWidthChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), w = width, h = height, lw = Math.max(1, h * 0.09);
                c.reset();
                c.strokeStyle = status.ink; c.fillStyle = status.ink; c.lineWidth = lw;
                const r = h * 0.18;
                c.beginPath(); c.roundedRect(lw / 2, lw / 2, w - lw, h - lw, r, r); c.stroke();
                // Three rows of keys, the last a space bar between two keys.
                const padX = w * 0.14, padY = h * 0.2, rows = 3, cols = 7;
                const kw = (w - 2 * padX) / cols, kh = (h - 2 * padY) / rows, dot = Math.max(1, Math.min(kw, kh) * 0.7);
                for (let row = 0; row < 2; ++row)
                    for (let col = 0; col < cols; ++col)
                        c.fillRect(padX + col * kw + (kw - dot) / 2, padY + row * kh + (kh - dot) / 2, dot, dot);
                const y = padY + 2 * kh + (kh - dot) / 2;
                c.fillRect(padX + (kw - dot) / 2, y, dot, dot);
                c.fillRect(padX + kw * 1.5, y, kw * 4, dot);
                c.fillRect(padX + 6 * kw + (kw - dot) / 2, y, dot, dot);
            }
        }
      }
        // Over the row, not in it (a Row would lay it out, and loop).
        PW.KeyboardLayoutSwitcher {
            id: layouts
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: keyboardLayout.switchToNextLayout()
        }
    }

    // ---- Battery: the menu bar's glyph (its battery widget), scaled up -------------------------
    // Body 25 x 12 with a 1.5 x 4 nub; the charge, red when low; while on
    // power, the bolt cut out of the fill with a thin gap around it.
    Item {
        id: battery
        Layout.alignment: Qt.AlignVCenter
        Power.BatteryControlModel { id: power }
        visible: power.hasInternalBatteries
        readonly property real k: status.s / 12
        readonly property int level: power.percent
        readonly property bool low: !power.pluggedIn && level <= 10
        implicitWidth: 27.5 * k; implicitHeight: 12 * k
        Rectangle {
            id: body
            width: 25 * battery.k; height: 12 * battery.k
            radius: 3.5 * battery.k
            color: "transparent"
            border.width: battery.k
            border.color: Qt.rgba(1, 1, 1, 0.45)
            antialiasing: true
            Canvas {
                anchors.fill: parent
                readonly property int level: battery.level
                readonly property bool bolt: power.pluggedIn
                readonly property bool low: battery.low
                onLevelChanged: requestPaint()
                onBoltChanged: requestPaint()
                onLowChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d"), k = battery.k;
                    ctx.reset();
                    ctx.scale(k, k);
                    const W = 25, H = 12;
                    const w = Math.max(level > 0 ? 2 : 0, (W - 4) * level / 100);
                    if (w > 0) {
                        ctx.fillStyle = low ? "#ff453a" : status.ink;
                        ctx.beginPath();
                        ctx.roundedRect(2, 2, w, H - 4, 1.8, 1.8);
                        ctx.fill();
                    }
                    if (!bolt) return;
                    const ox = (W - 8) / 2, oy = (H - 11) / 2;
                    ctx.beginPath();
                    ctx.moveTo(ox + 4.9, oy + 0.0);
                    ctx.lineTo(ox + 0.4, oy + 6.2);
                    ctx.lineTo(ox + 3.6, oy + 6.2);
                    ctx.lineTo(ox + 2.9, oy + 11.0);
                    ctx.lineTo(ox + 7.6, oy + 4.6);
                    ctx.lineTo(ox + 4.4, oy + 4.6);
                    ctx.closePath();
                    ctx.lineJoin = "round";
                    ctx.globalCompositeOperation = "destination-out";
                    ctx.lineWidth = 2.4;
                    ctx.strokeStyle = "black";
                    ctx.stroke();
                    ctx.fillStyle = "black";
                    ctx.fill();
                    ctx.globalCompositeOperation = "source-over";
                    ctx.fillStyle = status.ink;
                    ctx.fill();
                }
            }
        }
        Rectangle {
            x: body.width + battery.k
            width: 1.5 * battery.k; height: 4 * battery.k
            radius: width / 2
            anchors.verticalCenter: body.verticalCenter
            color: Qt.rgba(1, 1, 1, 0.45)
        }
    }

    // ---- Wi-Fi (or wired), in a file of its own so a missing network module hides only this ------
    Loader {
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: Math.round(status.s * 1.3)
        Layout.preferredHeight: Layout.preferredWidth
        source: "MangoWifi.qml"
        onLoaded: item.ink = Qt.binding(() => status.ink)
    }
}
