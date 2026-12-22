// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Vibrancy: macOS 26's vibrancy for the volume and brightness HUD.
//
// macOS draws the HUD's symbols and level dots as light added onto the glass
// (plus-lighter: the glass colour + 50% grey), so they take on the glass's
// tint. A window can't ask for that on Linux: light with no opacity is lost
// in KWin's colour conversion (with a colour profile set, as on most
// laptops), and the symbols vanish from the screen while screenshots still
// show them. So the HUD (desktop/osd/Osd.qml) draws them in a marker colour,
// and this effect draws the HUD window itself, turning the marker into added
// light after the conversion (vibrancy.frag). It runs after the glass
// effect, so the glass is already beneath.
#include <effect/effecthandler.h>
#include <effect/effectwindow.h>
#include <effect/offscreeneffect.h>
#include <opengl/glshader.h>
#include <opengl/glshadermanager.h>

#include <memory>

namespace KWin
{

class VibrancyEffect : public OffscreenEffect
{
    Q_OBJECT

public:
    VibrancyEffect()
    {
        m_shader = ShaderManager::instance()->generateShaderFromFile(
            ShaderTrait::MapTexture | ShaderTrait::Modulate | ShaderTrait::TransformColorspace,
            QString(), QStringLiteral(":/effects/mangoos_vibrancy/vibrancy.frag"));
        if (!m_shader) {
            // Without the shader the HUD keeps its marker colour, a light
            // lavender grey: still legible, only not vibrant.
            qWarning("MangoOS Vibrancy: the shader did not compile");
            m_shader.reset();
            return;
        }
        connect(effects, &EffectsHandler::windowAdded, this, &VibrancyEffect::track);
        for (EffectWindow *window : effects->stackingOrder()) {
            track(window);
        }
    }

    static bool supported()
    {
        return OffscreenEffect::supported();
    }

    // Not an animation: drawn this way for as long as the HUD exists.
    bool isActive() const override
    {
        return m_shader != nullptr;
    }

    int requestedEffectChainPosition() const override
    {
        return 95;
    }

private:
    // The HUD: plasmashell's on-screen display (the same test as the glass
    // effect's "hud" material).
    static bool isHud(EffectWindow *window)
    {
        return window->isOnScreenDisplay() && window->windowClass().contains(QLatin1String("plasmashell"));
    }

    void track(EffectWindow *window)
    {
        if (!m_shader || !isHud(window)) {
            return;
        }
        redirect(window);
        setShader(window, m_shader.get());
    }

    std::unique_ptr<GLShader> m_shader;
};

KWIN_EFFECT_FACTORY_SUPPORTED(VibrancyEffect, "metadata.json", return VibrancyEffect::supported();)

} // namespace KWin

#include "vibrancy.moc"
