/*
    MangoOS Genie - a macOS-style genie minimize effect for KWin.

    Based on KWin's Magic Lamp effect:
    SPDX-FileCopyrightText: 2008 Martin Gräßlin <mgraesslin@kde.org>
    SPDX-FileCopyrightText: 2026 MangoOS contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include "effect/effectwindow.h"
#include "effect/offscreeneffect.h"
#include "effect/timeline.h"

namespace KWin
{

// Set on a window while Genie animates it, so the glass effect (Tahoe's
// liquidglass, patched in desktop/patches.py) leaves it out: windows that
// force their glass otherwise kept a window-sized glass block behind the
// bending window.
constexpr int GenieAnimatingRole = 0x4d47454e; // "MGEN"

enum class GenieIconPosition {
    Top,
    Bottom,
    Left,
    Right,
};

struct GenieAnimation
{
    EffectWindowVisibleRef visibleRef;
    TimeLine timeLine;
    // Target captured when the animation starts, so a Dock that re-centers
    // while the animation runs does not make the window chase it.
    Rect icon;
    GenieIconPosition position = GenieIconPosition::Bottom;
};

class GenieEffect : public OffscreenEffect
{
    Q_OBJECT

public:
    GenieEffect();

    void reconfigure(ReconfigureFlags) override;
    void prePaintScreen(ScreenPrePaintData &data) override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    void postPaintScreen() override;
    bool isActive() const override;

    int requestedEffectChainPosition() const override
    {
        return 50;
    }

    static bool supported();

protected:
    void apply(EffectWindow *window, int mask, WindowPaintData &data, WindowQuadList &quads) override;

public Q_SLOTS:
    void slotWindowAdded(KWin::EffectWindow *w);
    void slotWindowDeleted(KWin::EffectWindow *w);
    void slotWindowMinimized(KWin::EffectWindow *w);
    void slotWindowUnminimized(KWin::EffectWindow *w);

private:
    using IconPosition = GenieIconPosition;

    IconPosition iconPosition(EffectWindow *w, Rect &icon) const;
    void startAnimation(EffectWindow *w, TimeLine::Direction direction);

    std::chrono::milliseconds m_duration;
    qreal m_curvePhase = 0.45; // share of the animation over which the funnel forms
    qreal m_pourStart = 0.15; // when the window starts pouring (overlaps the bend)
    QHash<EffectWindow *, GenieAnimation> m_animations;
};

} // namespace KWin
