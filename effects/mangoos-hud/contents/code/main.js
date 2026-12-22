/*
    MangoOS HUD - the volume and brightness HUD (desktop/osd/Osd.qml,
    plasmashell's on-screen display) appears and goes as on macOS 26.

    SPDX-FileCopyrightText: 2026 MangoOS contributors
    SPDX-License-Identifier: GPL-2.0-or-later

    Measured frame by frame on macOS 26 (30 fps, against the menu bar):
    - in: from 93% of its size, 5 pt higher and transparent to its place in
      0.4 s, all on one ease-out (quad) curve;
    - out: to 92% of its size, 6 pt higher and transparent in 0.33 s, the
      same curve.
    Done here rather than in QML so the Liquid Glass behind it fades and
    scales with it.
*/

"use strict";

const OutQuad = 6; // QEasingCurve::OutQuad

// A layer-shell surface has no caption: the HUD is plasmashell's OSD.
function isHud(window) {
    return window.onScreenDisplay
        && (window.windowClass === "plasmashell plasmashell"
            || window.windowClass === "plasmashell org.kde.plasmashell");
}

class MangoHudEffect {
    constructor() {
        effects.windowAdded.connect(this.slotWindowAdded.bind(this));
        effects.windowClosed.connect(this.slotWindowClosed.bind(this));
        effect.animationEnded.connect(this.slotAnimationEnded.bind(this));
    }

    stop(window) {
        for (const key of ["hudIn", "hudOut"]) {
            if (window[key] !== undefined) {
                for (const id of [].concat(window[key])) cancel(id);
                delete window[key];
            }
        }
    }

    slotWindowAdded(window) {
        if (!isHud(window)) return;
        effect.grab(window, Effect.WindowAddedGrabRole, true);
        // The glass effect leaves a scaled window bare unless asked.
        window.setData(Effect.WindowForceBlurRole, true);
        this.stop(window);
        window.hudIn = animate({
            window: window,
            curve: OutQuad,
            duration: animationTime(400),
            animations: [
                { type: Effect.Opacity, from: 0.0, to: 1.0 },
                { type: Effect.Scale, from: 0.93, to: 1.0 },
                { type: Effect.Translation, from: { value1: 0, value2: -5 }, to: { value1: 0, value2: 0 } },
            ]
        });
    }

    slotWindowClosed(window) {
        if (!isHud(window)) return;
        effect.grab(window, Effect.WindowClosedGrabRole, true);
        window.setData(Effect.WindowForceBlurRole, true);
        this.stop(window);
        window.hudOut = animate({
            window: window,
            curve: OutQuad,
            duration: animationTime(330),
            animations: [
                { type: Effect.Opacity, from: 1.0, to: 0.0 },
                { type: Effect.Scale, from: 1.0, to: 0.92 },
                { type: Effect.Translation, from: { value1: 0, value2: 0 }, to: { value1: 0, value2: -6 } },
            ]
        });
    }

    slotAnimationEnded(window, animationId) {
        if (window.hudIn !== undefined && [].concat(window.hudIn).includes(animationId)) {
            delete window.hudIn;
            window.setData(Effect.WindowForceBlurRole, null);
        }
    }
}

new MangoHudEffect();
