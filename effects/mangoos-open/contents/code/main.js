/*
    MangoOS Open - windows open as they do on macOS 26.

    Based on KWin's Scale effect (which windows to animate):
    SPDX-FileCopyrightText: 2018, 2021 Vlad Zahorodnii <vlad.zahorodnii@kde.org>
    SPDX-FileCopyrightText: 2026 MangoOS contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    Measured frame by frame on macOS 26.6 (System Settings opening, 60 fps):
    the window is ~73% opaque in its first frame and fully opaque in the
    next; it is centred where it ends up and grows from 96.9% to 100.3% of
    its size at ~120 ms, then settles at 100% by ~230 ms - an "out back"
    curve from 96%. Closing has no animation, as on macOS.
*/

"use strict";

const blacklist = {
    "ksmserver ksmserver": [],
    "ksmserver-logout-greeter ksmserver-logout-greeter": [],
    "ksplashqml ksplashqml": [],
    "spectacle org.kde.spectacle": ["region-editor"],
};

class MangoOpenEffect {
    constructor() {
        effect.configChanged.connect(this.loadConfig.bind(this));
        effects.windowAdded.connect(this.slotWindowAdded.bind(this));
        this.loadConfig();
    }

    loadConfig() {
        this.duration = animationTime(effect.readConfig("Duration", 233) || 233);
        this.fadeDuration = animationTime(effect.readConfig("FadeDuration", 25) || 25);
        this.fromScale = effect.readConfig("FromScale", 0.96);
    }

    static isOpenWindow(window) {
        // Plasma's own windows: only its decorated (settings) windows.
        if (window.windowClass == "plasmashell plasmashell"
                || window.windowClass == "plasmashell org.kde.plasmashell") {
            return window.hasDecoration;
        }
        const tags = blacklist[window.windowClass];
        if (tags && (tags.length === 0 || tags.includes(window.tag))) {
            return false;
        }
        if (window.hasDecoration) {
            return true;
        }
        if (window.popupWindow || window.lockScreen || window.outline || !window.managed) {
            return false;
        }
        return window.normalWindow || window.dialog;
    }

    slotWindowAdded(window) {
        if (effects.hasActiveFullScreenEffect || !MangoOpenEffect.isOpenWindow(window) || !window.visible) {
            return;
        }
        if (effect.isGrabbed(window, Effect.WindowAddedGrabRole)) {
            return;
        }
        window.mangoOpenAnimation = animate({
            window: window,
            // QEasingCurve::OutBack (the default overshoot, ~10% of the change:
            // 0.96 -> 1.004, as measured). KWin scripts don't name it.
            curve: 34,
            duration: this.duration,
            animations: [{
                type: Effect.Scale,
                from: this.fromScale,
                to: 1.0
            }]
        });
        window.mangoOpenFade = animate({
            window: window,
            curve: QEasingCurve.Linear,
            duration: this.fadeDuration,
            animations: [{
                type: Effect.Opacity,
                from: 0.0,
                to: 1.0
            }]
        });
    }
}

new MangoOpenEffect();
