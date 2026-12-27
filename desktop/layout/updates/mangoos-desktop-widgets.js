// MangoOS: desktops made before MangoOS put widgets on new ones get the
// same starter set, once (Plasma runs each update script once per user, new
// accounts included, after their layout): small Calendar and Weather side
// by side at the top left, a wide Photos under them, as macOS 26 does and
// as the layout lays them out (see org.kde.plasma.desktop-layout.js). A
// desktop that already has any of these widgets is left as it is.
// (MangoOS, 2026-12-26; the widgets are Tahoe's, liquidglass-kde-widgets,
// packaged by https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde)
const prefix = "com.jaxparrow07.macoswidgets.";
for (const desk of desktops()) {
    if (desk.screen !== 0) continue;
    if (desk.widgets().some(w => w.type.startsWith(prefix))) continue;
    const gap = 16, small = 176;
    const starter = [
        ["calendar", gap, gap, small, small],
        ["weather", 2 * gap + small, gap, small, small],
        ["photos", gap, 2 * gap + small, 2 * small + gap, small]
    ];
    for (const [name, x, y, w, h] of starter)
        if (knownWidgetTypes.includes(prefix + name))
            desk.addWidget(prefix + name, x, y, w, h);
}
