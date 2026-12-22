/*
    MangoOS Open - windows open as they do on macOS 26, and Notification
    Center slides in from the right edge.

    Based on KWin's Scale effect (which windows to animate):
    SPDX-FileCopyrightText: 2018, 2021 Vlad Zahorodnii <vlad.zahorodnii@kde.org>
    SPDX-FileCopyrightText: 2026 MangoOS contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    Measured frame by frame on macOS 26.6 (System Settings opening, 60 fps):
    the window is ~73% opaque in its first frame and fully opaque in the
    next; it is centred where it ends up and grows from 96.9% to 100.3% of
    its size at ~120 ms, then settles at 100% by ~230 ms - an "out back"
    curve from 96%. Closing has no animation, as on macOS. Everything that opens does this:
    windows, dialogs, menus and pop-ups alike - but what opens from the
    menu bar appears at once, as on macOS.
*/

"use strict";

const blacklist = {
    "ksmserver ksmserver": [],
    "ksmserver-logout-greeter ksmserver-logout-greeter": [],
    "ksplashqml ksplashqml": [],
    "spectacle org.kde.spectacle": ["region-editor"],
    "atoll atoll": [],
    "atoll io.github.atoll.Atoll": [],
};

// Plasma windows (by title) that open with an animation of their own.
const ownAnimation = [
    "mttkde-search", "mttkde-spotlight", "mttkde-spotlight-content",
    "mttkde-control-center", "mttkde-notifications", "mttkde-notification-center",
];

// Notification Center slides in from the right edge of the screen and back
// out, as on macOS 26: a plain slide when it opens from a click on the
// menu bar's date and time, and a slide that runs a little past its place
// and settles back when the trackpad opens it (two fingers swiped in from
// the right edge).
const notificationCenter = "mttkde-notification-center";
const slide = {
    open: 300,        // ms, a click: OutQuart, no overshoot
    gesture: 260,     // ms to run past its place...
    overshoot: 8,     // ...by this much (logical pixels)
    settle: 190,      // ms back into place
    close: 240,       // ms back out, InOutCubic
    menuBar: 48,      // a click in this top strip opened it
};

// What opens from the menu bar appears at once, as on macOS: its menus
// (Plasma's own pop-up menus) and these panels.
const menuBarPanels = [
    "mttkde-wifi", "mttkde-bluetooth", "mttkde-battery", "mttkde-calendar",
];

function isPlasma(window) {
    return window.windowClass == "plasmashell plasmashell"
        || window.windowClass == "plasmashell org.kde.plasmashell";
}

class MangoOpenEffect {
    constructor() {
        effect.configChanged.connect(this.loadConfig.bind(this));
        effects.windowAdded.connect(this.slotWindowAdded.bind(this));
        effects.windowClosed.connect(window => {
            if (isPlasma(window) && window.caption === notificationCenter) {
                this.slideOut(window);
            }
        });
        effect.animationEnded.connect(this.slotAnimationEnded.bind(this));
        this.loadConfig();
    }

    loadConfig() {
        this.duration = animationTime(effect.readConfig("Duration", 233) || 233);
        this.fadeDuration = animationTime(effect.readConfig("FadeDuration", 25) || 25);
        this.fromScale = effect.readConfig("FromScale", 0.96);
    }

    static isOpenWindow(window) {
        // Everything that opens gets it: windows, dialogs, menus, pop-ups and
        // Plasma's own panels (Launchpad, About This Computer). Not what is always there (desktop, dock, panels), what
        // slides or fades in its own way (notifications, on-screen displays,
        // tooltips), Spotlight's bubbling and Control Center's zoom.
        if (window.desktopWindow || window.dock || window.splash || window.lockScreen
                || window.outline || window.dndIcon || window.inputMethod
                || window.notification || window.criticalNotification
                || window.onScreenDisplay || window.tooltip) {
            return false;
        }
        if (isPlasma(window) && ownAnimation.includes(window.caption)) {
            return false;
        }
        const tags = blacklist[window.windowClass];
        if (tags && (tags.length === 0 || tags.includes(window.tag))) {
            return false;
        }
        return true;
    }

    static slideDistance(window) {
        // From where it stands to just past the right edge of its screen.
        const screen = window.screen ? window.screen.geometry : null;
        const right = screen ? screen.x + screen.width : window.x + window.width + 16;
        return Math.max(window.width, right - window.x);
    }

    slideIn(window) {
        effect.grab(window, Effect.WindowAddedGrabRole, true);
        effect.grab(window, Effect.WindowClosedGrabRole, true);
        if (effects.hasActiveFullScreenEffect || !window.visible) {
            return;
        }
        const distance = MangoOpenEffect.slideDistance(window);
        const cursor = effects.cursorPos;
        const screen = window.screen ? window.screen.geometry : {x: 0, y: 0};
        const clicked = cursor.y - screen.y < slide.menuBar;
        // The glass travels with the window.
        window.setData(Effect.WindowForceBlurRole, true);
        if (clicked || !animationTime(slide.gesture)) {
            window.mangoOpenAnimation = animate({
                window: window,
                curve: QEasingCurve.OutQuart,
                duration: animationTime(slide.open),
                type: Effect.Translation,
                from: {value1: distance, value2: 0},
                to: {value1: 0, value2: 0}
            });
            return;
        }
        // Translations add up, and a delayed one starts the frame the first
        // ends: past its place, then back.
        const out = animationTime(slide.gesture);
        window.mangoOpenAnimation = [].concat(
            animate({
                window: window,
                curve: QEasingCurve.OutCubic,
                duration: out,
                type: Effect.Translation,
                from: {value1: distance, value2: 0},
                to: {value1: -slide.overshoot, value2: 0}
            }),
            animate({
                window: window,
                curve: QEasingCurve.InOutSine,
                duration: animationTime(slide.settle),
                delay: out,
                type: Effect.Translation,
                from: {value1: -slide.overshoot, value2: 0},
                to: {value1: 0, value2: 0}
            }));
    }

    slideOut(window) {
        effect.grab(window, Effect.WindowClosedGrabRole, true);
        if (effects.hasActiveFullScreenEffect || window.skipsCloseAnimation) {
            return;
        }
        if (window.mangoOpenAnimation !== undefined) {
            cancel(window.mangoOpenAnimation);
            delete window.mangoOpenAnimation;
        }
        window.setData(Effect.WindowForceBlurRole, true);
        animate({
            window: window,
            curve: QEasingCurve.InOutCubic,
            duration: animationTime(slide.close),
            keepAlive: true,
            type: Effect.Translation,
            from: {value1: 0, value2: 0},
            to: {value1: MangoOpenEffect.slideDistance(window), value2: 0}
        });
    }

    slotWindowAdded(window) {
        if (isPlasma(window) && window.caption === notificationCenter) {
            this.slideIn(window);
            return;
        }
        if (effects.hasActiveFullScreenEffect || !MangoOpenEffect.isOpenWindow(window) || !window.visible) {
            return;
        }
        if (isPlasma(window) && (window.popupWindow || menuBarPanels.includes(window.caption))) {
            // Held from KWin's pop-up fade too: it appears at once.
            effect.grab(window, Effect.WindowAddedGrabRole, true);
            return;
        }
        // Take the opening from KWin's own pop-up effects, so menus and
        // pop-ups open like windows do (fading pop-ups then stands aside; it
        // still fades them out as they close).
        effect.grab(window, Effect.WindowAddedGrabRole, true);
        // The glass effect leaves a scaled window bare unless asked.
        window.setData(Effect.WindowForceBlurRole, true);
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

    slotAnimationEnded(window, animationId) {
        if (window.mangoOpenAnimation === undefined) {
            return;
        }
        // Clear once every part has ended (a gesture's slide has two).
        const left = [].concat(window.mangoOpenAnimation).filter(id => id !== animationId);
        if (left.length === [].concat(window.mangoOpenAnimation).length) {
            return;
        }
        if (left.length) {
            window.mangoOpenAnimation = left;
            return;
        }
        window.setData(Effect.WindowForceBlurRole, null);
        delete window.mangoOpenAnimation;
    }
}

new MangoOpenEffect();
