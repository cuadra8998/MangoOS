// SPDX-License-Identifier: GPL-3.0-or-later
// The top right of the lock and login screens, as macOS 26 draws it: the
// keyboard layout ("U.S." and a keyboard), the battery, cellular bars (with
// a modem) and Wi-Fi - the same battery, bars and Wi-Fi symbols as MangoOS's
// menu bar. The keyboard
// is drawn here (the icon theme's "keyboard" is a ⌘). Shared by the lock screen and
// the login screen (build/login-greeter.py copies it there).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.workspace.components as PW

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

    // ---- Battery: the menu bar's (MangoBattery.qml), scaled up ------------------------------------
    MangoBattery {
        Layout.alignment: Qt.AlignVCenter
        k: status.s / 12
        ink: status.ink
    }

    // ---- Cellular bars, just left of Wi-Fi as in the menu bar (MangoCellular.qml) ----------------
    // Only with a modem; 7.8 menu-bar points from the Wi-Fi glyph.
    Loader {
        id: cellular
        Layout.alignment: Qt.AlignVCenter
        visible: !!item && item.present
        // (Wi-Fi's glyph sits 0.27 of its height in from its square's edge.)
        Layout.rightMargin: visible ? -(status.spacing + 0.27 * status.s - 7.8 * status.s / 12) : 0
        // Bottoms level with the Wi-Fi glyph's, as in the menu bar.
        transform: Translate { y: -2.75 * status.s / 12 }
        source: "MangoCellular.qml"
        onLoaded: {
            item.k = Qt.binding(() => status.s / 12);
            item.ink = Qt.binding(() => status.ink);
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
