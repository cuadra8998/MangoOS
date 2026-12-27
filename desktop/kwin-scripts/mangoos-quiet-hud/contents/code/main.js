// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Quiet HUD: while Control Center is open its sliders show the
// change, so, as on macOS 26, the volume and brightness keys bring up no
// HUD (plasmashell's on-screen display): it is made fully transparent until
// Control Center closes. The volume HUD is also switched off at its source
// by Control Center (AudioView.qml); the brightness one has no such switch.
// Done with the window's own opacity: an effect's opacity animation on it
// was not reliable.
"use strict";

// Tahoe's Control Center panel, known by its caption as Tahoe's own
// Control Center effect knows it.
function isControlCenter(window) {
    return window.caption === "mttkde-control-center";
}

// The HUD: plasmashell's on-screen display (as the mangoos_hud effect).
function isHud(window) {
    return window.onScreenDisplay
        && (window.resourceClass === "plasmashell" || window.resourceClass === "org.kde.plasmashell");
}

function controlCenterOpen(except) {
    return workspace.stackingOrder.some(w => w !== except && isControlCenter(w));
}

function update(except) {
    const quiet = controlCenterOpen(except);
    for (const w of workspace.stackingOrder) {
        if (isHud(w)) w.opacity = quiet ? 0 : 1;
    }
}

workspace.windowAdded.connect(window => {
    if (isHud(window) || isControlCenter(window)) update(null);
});
workspace.windowRemoved.connect(window => {
    if (isControlCenter(window)) update(window);
});
update(null);
