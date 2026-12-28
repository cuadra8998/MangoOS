// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS lock screen clock, as on macOS 26: the date, and below it a large
// time in one of six styles at a chosen weight (System Settings > Lock
// Screen > Clock Appearance). The first style is macOS 26's own: heavy
// rounded digits of Liquid Glass, lit from the top and letting the
// wallpaper show through; the others are plain see-through white.
import QtQuick
import Qt5Compat.GraphicalEffects

Column {
    id: clock
    property int clockStyle: 0
    property int clockWeight: 700
    property int timeSize: 150
    // The styles: font family, drawn as glass, or as an outline.
    readonly property var styles: [
        // Nunito's ss01: a plain "1" (no foot), as SF Pro Rounded draws it.
        { family: "Nunito", glass: true, outline: false, spacing: -0.05, features: { "ss01": 1 } },
        { family: "Cantarell", glass: false, outline: false, spacing: -2 },
        { family: "Noto Serif", glass: false, outline: false, spacing: -2 },
        { family: "Inter", glass: false, outline: false, spacing: -6 },
        { family: "Fira Code", glass: false, outline: false, spacing: -4 },
        { family: "Adwaita Sans", glass: false, outline: true, spacing: -4 },
    ]
    readonly property var style: styles[Math.max(0, Math.min(styles.length - 1, clockStyle))]
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: clock.now = new Date() }
    spacing: -Math.round(timeSize * 0.201)

    // 12-hour where the locale is (Qt writes US time as "h:mm Ap"), without
    // the AM/PM, as macOS's lock screen shows it.
    // (Qt's "h" is 0-23 unless the format also has AM/PM, so the 12-hour
    // hour is worked out here.)
    readonly property bool twelveHour: /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
    readonly property string timeText: twelveHour
        ? (clock.now.getHours() % 12 || 12) + Qt.formatTime(clock.now, ":mm")
        : Qt.formatTime(clock.now, "H:mm")

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Qt.formatDate(clock.now, "ddd MMM d")
        color: Qt.rgba(1, 1, 1, 0.86)
        font.family: "Inter"
        font.pixelSize: Math.round(clock.timeSize * 0.19)
        font.letterSpacing: -clock.timeSize * 0.006
        font.weight: Font.DemiBold
        layer.enabled: true
        layer.effect: DropShadow { radius: 12; samples: 25; color: Qt.rgba(0, 0, 0, 0.18); verticalOffset: 1 }
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        // (The spacing also follows the last digit: centre the digits themselves.)
        anchors.horizontalCenterOffset: -digits.font.letterSpacing / 2
        width: digits.implicitWidth
        height: digits.implicitHeight

        // The digits themselves (the glass's shape; drawn directly for the
        // plain styles).
        Text {
            id: digits
            text: clock.timeText
            visible: !clock.style.glass
            color: clock.style.outline ? "transparent" : Qt.rgba(1, 1, 1, 0.58)
            style: clock.style.outline ? Text.Outline : Text.Normal
            styleColor: Qt.rgba(1, 1, 1, 0.9)
            font.family: clock.style.family
            font.pixelSize: clock.timeSize
            font.weight: clock.clockWeight
            // (A spacing over -1 is a share of the size.)
            font.letterSpacing: clock.style.spacing > -1 ? clock.style.spacing * clock.timeSize : clock.style.spacing
            font.features: clock.style.features || ({})
        }

        // Liquid Glass: a soft shadow under the digits, a body that's
        // brighter at the top and clearer below, and a bright rim.
        DropShadow {
            visible: clock.style.glass
            anchors.fill: digits
            source: digits
            radius: 24; samples: 49
            verticalOffset: 3
            color: Qt.rgba(0, 0, 0, 0.16)
        }
        LinearGradient {
            visible: clock.style.glass
            anchors.fill: digits
            source: digits
            start: Qt.point(0, 0)
            end: Qt.point(0, digits.height)
            gradient: Gradient {
                GradientStop { position: 0.15; color: Qt.rgba(1, 1, 1, 0.94) }
                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.74) }
                GradientStop { position: 0.9; color: Qt.rgba(0.88, 0.94, 1, 0.62) }
            }
        }
        // The rim: the digits' outline, lit.
        Text {
            visible: clock.style.glass
            text: digits.text
            font: digits.font
            color: "transparent"
            style: Text.Outline
            styleColor: Qt.rgba(1, 1, 1, 0.55)
        }
    }
}
