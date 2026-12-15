// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS settings page: centred column of grouped rows.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    // The window's body shows through (macOS's wallpaper tinting in dark mode).
    background: null
    required property var host
    default property alias content: column.data
    // True on pages that start with a PageHeader card.
    property bool hasHeader: false
    // A header card sits right under the toolbar, as on macOS.
    topPadding: hasHeader ? 6 : 0
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    // Plasma scripting helper: run, parse JSON printed by the script.
    function plasma(script) {
        const out = host.plasmaScript(script);
        try { return JSON.parse(out); } catch (e) { return null; }
    }

    // Content 20 points in from the sidebar and the window's edge, as on
    // macOS (the scroll bar floats over it rather than taking room).
    leftPadding: 14; rightPadding: 13
    // macOS's "show scroll bars automatically": a thin bar over the content, not beside it
    verticalScrollBarInteractive: false

    ColumnLayout {
        id: column
        width: Math.min(page.width - 40, 680)
        x: (page.width - width) / 2
        spacing: 6
    }
}
