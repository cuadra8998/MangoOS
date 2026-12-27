// SPDX-License-Identifier: GPL-3.0-or-later
// How MangoOS opens a window (the mangoos_open KWin effect, measured from
// macOS 26): from 96% of its size it grows past 100% and settles (OutBack)
// in 233 ms, fading in over the first 25 ms. Recovery's own windows and
// alerts are drawn inside its one window, out of KWin's reach, so they run
// it here.
import QtQuick

ParallelAnimation {
    id: open
    property Item target
    NumberAnimation {
        target: open.target; property: "scale"
        from: 0.96; to: 1
        duration: 233
        easing.type: Easing.OutBack
    }
    NumberAnimation {
        target: open.target; property: "opacity"
        from: 0; to: 1
        duration: 25
    }
}
