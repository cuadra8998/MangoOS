// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS's battery, as the menu bar draws it (its battery widget,
// desktop/tahoe-overrides/offline/plasmoids/org.kde.mac-tahoe-liquid-kde.battery,
// to MangoOS's own design: desktop/branding/menubar/battery-design.png), for
// the screens outside the desktop: the lock and login screens, Setup and
// Recovery. A solid body, the charge in the ink and the rest dimmed, a rounded
// nub; while charging, a big bolt taller than the body; red when low, yellow
// in Low Power Mode. Hidden on a computer without a battery.
// k scales it: 1 is the menu bar's size (body 23 x 12).
import QtQuick
import org.kde.plasma.private.battery as Power

Canvas {
    id: glyph
    property real k: 1
    property color ink: "white"
    // macOS's Low Power Mode (power-saver): yellow. Set by whoever knows it.
    property bool lowPowerMode: false

    Power.BatteryControlModel { id: power }
    readonly property int level: Math.max(0, Math.min(100, Math.round(power.percent)))
    readonly property bool charging: power.pluggedIn
    readonly property bool low: level <= 10 && !power.pluggedIn

    readonly property bool present: power.hasInternalBatteries
    visible: present
    width: 26 * k
    height: 16 * k          // the charging bolt sticks out of the body
    implicitWidth: width
    implicitHeight: height

    readonly property real bodyW: 23
    readonly property real bodyH: 12
    readonly property real bodyY: (16 - bodyH) / 2
    readonly property color fill: low ? "#ff453a" : lowPowerMode ? "#ffd600" : ink
    onInkChanged: requestPaint()
    onFillChanged: requestPaint()
    onLevelChanged: requestPaint()
    onChargingChanged: requestPaint()
    onKChanged: requestPaint()

    Accessible.role: Accessible.Indicator
    Accessible.name: qsTr("Battery — %1%").arg(level)

    // The bolt of MangoOS's design, in a w x h box.
    function boltPath(ctx, x, y, w, h) {
        const pts = [[0.70, 0], [0.62, 0.36], [1, 0.36],
                     [0.30, 1], [0.38, 0.64], [0, 0.64]];
        ctx.beginPath();
        ctx.moveTo(x + pts[0][0] * w, y + pts[0][1] * h);
        for (let i = 1; i < pts.length; ++i)
            ctx.lineTo(x + pts[i][0] * w, y + pts[i][1] * h);
        ctx.closePath();
    }
    function bodyPath(ctx) {
        ctx.beginPath();
        ctx.roundedRect(0, bodyY, bodyW, bodyH, 2.6, 2.6);
    }
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.scale(k, k);
        ctx.lineJoin = "round";
        // The body, dimmed: the part not charged.
        ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.48);
        bodyPath(ctx);
        ctx.fill();
        // The charge, from the left.
        const w = level >= 100 ? bodyW : Math.max(level > 0 ? 1.5 : 0, bodyW * level / 100);
        if (w > 0) {
            ctx.save();
            bodyPath(ctx);
            ctx.clip();
            ctx.fillStyle = fill;
            ctx.fillRect(0, bodyY, w, bodyH);
            ctx.restore();
        }
        // The nub: flat against the body, round on the outside.
        const nx = bodyW + 0.8, nh = 3.8, ny = bodyY + (bodyH - nh) / 2;
        ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.58);
        ctx.beginPath();
        ctx.moveTo(nx, ny);
        ctx.bezierCurveTo(nx + 2.3, ny, nx + 2.3, ny + nh, nx, ny + nh);
        ctx.closePath();
        ctx.fill();
        if (!charging)
            return;
        // A big bolt, taller than the body: a thin gap cut round it inside
        // the body, then the bolt in ink.
        ctx.fillStyle = "black";
        ctx.strokeStyle = "black";
        const bh = bodyH * 1.22, bw = bodyH * 0.865;
        const bx = (bodyW - bw) / 2, by = bodyY + (bodyH - bh) / 2;
        ctx.save();
        bodyPath(ctx);
        ctx.clip();
        ctx.globalCompositeOperation = "destination-out";
        boltPath(ctx, bx, by, bw, bh);
        ctx.lineWidth = 2.4;
        ctx.stroke();
        ctx.fill();
        ctx.restore();
        ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.95);
        boltPath(ctx, bx, by, bw, bh);
        ctx.lineWidth = 0.6;
        ctx.strokeStyle = ctx.fillStyle;
        ctx.fill();
    }
}
