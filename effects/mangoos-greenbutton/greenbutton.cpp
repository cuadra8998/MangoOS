// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Green Button: macOS 26's click-and-hold on a window's green button.
//
// A click maximizes the window, as the button always did. Held a moment, the
// tiling menu (apps/tiling-menu, over DBus) opens under it instead; still
// holding, slide onto a layout and let go to choose it, or let go on the
// button and the menu stays open for a click. The layouts themselves are the
// mangoos_tiling KWin script's shortcuts.
//
// The window theme draws the buttons (Aurorae, close-minimize-maximize on the
// left: 16 pt buttons 7 pt apart, the first 16 pt in and 8.6 pt down), so the
// green one is 62-78 pt across and 8.6-24.6 pt down the frame.
//
// GTK 4 apps (Bazaar and other libadwaita apps) and Firefox draw their own
// title bars, with Tahoe's traffic lights from its GTK and Firefox themes:
// there the green one is centred 71 pt in and 24 pt down, maximized or not,
// and it gets the same click and hold. Other windows that draw their own
// title bars (Electron apps such as Claude) have their buttons elsewhere and
// are left alone.
//
// Apps that draw their own traffic lights (Pantry, the Finder) ask for the
// menu themselves when their green light is held: org.kde.KWin
// /MangoOS/GreenButton hold(x, y), the light's centre in their window.
//
// Touch (macOS 27's touchscreen Macs): a finger on the traffic lights makes
// all three grow, each in place, while it stays down, so they're easier to
// hit; they shrink back once it lifts. The tap itself goes on to the buttons
// as before. Apple gives no size or timing ("a little bit larger"): 1.25x,
// over 160 ms (2026-12-30).
//
// This is an effect only to be loaded the way KWin loads its plugins; apart
// from the touched lights it draws nothing. It watches the pointer with an input filter, which runs
// before the window decoration sees the button.
#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <core/output.h>
#include <core/region.h>
#include <core/renderviewport.h>
#include <input.h>
#include <input_event.h>
#include <window.h>
#include <workspace.h>

#include <QDBusConnection>
#include <QElapsedTimer>
#include <QRegion>
#include <cmath>
#include <functional>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QTimer>

namespace KWin
{

namespace
{
constexpr QRectF greenButton(62, 8.6, 16, 16);
constexpr QPointF greenCentre(70.4, 16.6);
constexpr QRectF themedGreenButton(63.2, 16, 16, 16);
constexpr QPointF themedGreenCentre(71.2, 24);
constexpr int holdMs = 400;
// The three lights' centres in the frame: the window theme's 16 pt buttons
// 23 pt apart, or Tahoe's GTK and Firefox ones.
constexpr qreal lightGap = 23;
constexpr qreal lightRadius = 8;
constexpr qreal touchScale = 1.25;
constexpr int touchMs = 160;

void callMenu(const QString &method, const QVariantList &args = {})
{
    auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.TilingMenu"), QStringLiteral("/TilingMenu"),
                                               QStringLiteral("org.mangoos.TilingMenu"), method);
    call.setArguments(args);
    QDBusConnection::sessionBus().asyncCall(call);
}

// A window drawing Tahoe's traffic lights itself: a GTK 4 app or Firefox.
bool drawsThemedLights(const Window *window)
{
    static QHash<pid_t, bool> known;
    const QString cls = window->resourceClass();
    if (cls == QLatin1String("org.mozilla.firefox") || cls == QLatin1String("firefox"))
        return true;
    const pid_t pid = window->pid();
    if (pid <= 0)
        return false;
    auto it = known.constFind(pid);
    if (it != known.constEnd())
        return *it;
    bool gtk4 = false;
    QFile maps(QStringLiteral("/proc/%1/maps").arg(pid));
    if (maps.open(QIODevice::ReadOnly))
        gtk4 = maps.readAll().contains("/libgtk-4.so");
    if (known.size() > 256)
        known.clear(); // pids are reused: keep the record small and fresh
    known.insert(pid, gtk4);
    return gtk4;
}

QPointF centreFor(const Window *window)
{
    return window->isDecorated() ? greenCentre : themedGreenCentre;
}

bool isMenu(const Window *window)
{
    return window && QFile::symLinkTarget(QStringLiteral("/proc/%1/exe").arg(window->pid())).endsWith(QLatin1String("/mangoos-tiling-menu"));
}
} // namespace

class GreenButtonFilter : public InputEventFilter
{
public:
    GreenButtonFilter()
        : InputEventFilter(InputFilterOrder::InteractiveMoveResize)
    {
        m_hold.setSingleShot(true);
        m_hold.setInterval(holdMs);
        QObject::connect(&m_hold, &QTimer::timeout, [this] {
            if (m_pressed)
                openMenu(m_pressed, m_pressed->frameGeometry().topLeft() + centreFor(m_pressed));
        });
    }

    bool pointerButton(PointerButtonEvent *event) override
    {
        if (event->button != Qt::LeftButton)
            return false;
        if (event->state == PointerButtonState::Pressed) {
            Window *window = greenButtonAt(event->position);
            if (Window *under = input()->findToplevel(event->position))
                qInfo("MangoOS Green Button: press at %.1f,%.1f in the frame of %s (%s)",
                      event->position.x() - under->frameGeometry().x(), event->position.y() - under->frameGeometry().y(),
                      qPrintable(under->resourceClass()), window ? "green button" : "elsewhere");
            if (!window) {
                // A click anywhere but on the menu closes it.
                if (m_menuOpen && !isMenu(input()->findToplevel(event->position))) {
                    m_menuOpen = false;
                    callMenu(QStringLiteral("hide"));
                }
                return false;
            }
            m_pressed = window;
            if (m_menuOpen) {
                // Pressed again on the button: the menu closes.
                m_menuOpen = false;
                callMenu(QStringLiteral("hide"));
                m_pressed = nullptr;
                return true;
            }
            m_hold.start();
            return true;
        }
        // Released.
        if (!m_pressed)
            return false;
        Window *window = m_pressed;
        m_pressed = nullptr;
        if (m_hold.isActive()) {
            // A click: maximize, or back to the size before.
            m_hold.stop();
            workspace()->activateWindow(window);
            const bool full = window->maximizeMode() == MaximizeFull;
            window->setMaximize(!full, !full);
            return true;
        }
        if (greenButtonAt(event->position) != window)
            callMenu(QStringLiteral("release"));
        return true;
    }

    // A finger on the traffic lights: they grow while it's down.
    bool touchDown(TouchDownEvent *event) override
    {
        if (m_touchId >= 0)
            return false;
        if (Window *window = lightsAt(event->pos)) {
            m_touchId = event->id;
            if (onTouch) onTouch(window);
        }
        return false;
    }
    bool touchUp(TouchUpEvent *event) override
    {
        if (event->id == m_touchId) {
            m_touchId = -1;
            if (onTouch) onTouch(nullptr);
        }
        return false;
    }
    bool touchCancel() override
    {
        if (m_touchId >= 0) {
            m_touchId = -1;
            if (onTouch) onTouch(nullptr);
        }
        return false;
    }
    std::function<void(Window *)> onTouch;

    bool pointerMotion(PointerMotionEvent *event) override
    {
        if (m_menuOpen) {
            const bool over = m_buttonRect.contains(event->position);
            if (over != m_overButton) {
                m_overButton = over;
                callMenu(over ? QStringLiteral("enterButton") : QStringLiteral("leaveButton"));
            }
        }
        return false;
    }

    // An app's own green light, held: its centre in the active window.
    void holdFromApp(const QPointF &centre)
    {
        Window *window = workspace()->activeWindow();
        if (window && window->isNormalWindow() && !window->isFullScreen())
            openMenu(window, window->frameGeometry().topLeft() + centre);
    }

    // The lights' three centres in the window's frame.
    static QList<QPointF> lightCentres(const Window *window)
    {
        const QPointF green = centreFor(window);
        return {green - QPointF(2 * lightGap, 0), green - QPointF(lightGap, 0), green};
    }

private:
    static Window *lightsAt(const QPointF &pos)
    {
        Window *window = input()->findToplevel(pos);
        if (!window || !window->isNormalWindow() || window->isFullScreen())
            return nullptr;
        if (!window->isDecorated() && !drawsThemedLights(window))
            return nullptr;
        const QPointF local = pos - window->frameGeometry().topLeft();
        const auto centres = lightCentres(window);
        // The strip, with a finger's slack around it.
        const QRectF strip(centres.first() - QPointF(lightRadius + 6, lightRadius + 6),
                           centres.last() + QPointF(lightRadius + 6, lightRadius + 6));
        return strip.contains(local) ? window : nullptr;
    }

    static Window *greenButtonAt(const QPointF &pos)
    {
        Window *window = input()->findToplevel(pos);
        if (!window || !window->isNormalWindow() || window->isFullScreen())
            return nullptr;
        const QPointF local = pos - window->frameGeometry().topLeft();
        if (window->isDecorated())
            return greenButton.contains(local) ? window : nullptr;
        return themedGreenButton.contains(local) && drawsThemedLights(window) ? window : nullptr;
    }

    void openMenu(Window *window, const QPointF &centre)
    {
        workspace()->activateWindow(window);
        m_menuOpen = true;
        m_overButton = true;
        m_menuWindow = window;
        m_buttonRect = QRectF(centre - QPointF(8, 8), QSizeF(16, 16));
        QJsonArray screens;
        const auto outputs = workspace()->outputs();
        for (int i = 0; i < outputs.size(); ++i) {
            if (outputs[i] == window->output())
                continue;
            QString name = QStringList{outputs[i]->manufacturer(), outputs[i]->model()}.join(QLatin1Char(' ')).trimmed();
            screens.append(QJsonObject{{QStringLiteral("index"), i},
                                       {QStringLiteral("name"), name.isEmpty() ? outputs[i]->name() : name}});
        }
        const QJsonObject info{{QStringLiteral("x"), centre.x()},
                               {QStringLiteral("y"), centre.y()},
                               {QStringLiteral("output"), window->output()->name()},
                               {QStringLiteral("fullScreen"), window->isFullScreen()},
                               {QStringLiteral("screens"), screens}};
        callMenu(QStringLiteral("show"), {QString::fromUtf8(QJsonDocument(info).toJson(QJsonDocument::Compact))});
    }

    QTimer m_hold;
    QPointer<Window> m_pressed;
    QPointer<Window> m_menuWindow;
    QRectF m_buttonRect;
    bool m_menuOpen = false;
    bool m_overButton = false;
    qint32 m_touchId = -1;
};

class GreenButtonEffect : public Effect
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.GreenButton")
public:
    GreenButtonEffect()
    {
        input()->installInputEventFilter(&m_filter);
        m_filter.onTouch = [this](Window *window) {
            if (window) {
                m_touched = window;
                m_growing = true;
            } else {
                m_growing = false;
            }
            m_clock.restart();
            m_from = m_progress;
            repaintLights();
        };
        QDBusConnection::sessionBus().registerObject(QStringLiteral("/MangoOS/GreenButton"), this, QDBusConnection::ExportScriptableSlots);
    }
    ~GreenButtonEffect() override
    {
        QDBusConnection::sessionBus().unregisterObject(QStringLiteral("/MangoOS/GreenButton"));
        input()->uninstallInputEventFilter(&m_filter);
    }
    static bool supported()
    {
        return effects->waylandDisplay() != nullptr;
    }
    bool isActive() const override
    {
        return m_touched && (m_growing || m_progress > 0);
    }

    void prePaintScreen(ScreenPrePaintData &data) override
    {
        if (m_touched) {
            const qreal t = std::min<qreal>(1, m_clock.elapsed() / qreal(touchMs));
            const qreal target = m_growing ? 1 : 0;
            m_progress = m_from + (target - m_from) * (1 - std::pow(1 - t, 3));   // ease out
            if (t >= 1)
                m_progress = target;
        }
        effects->prePaintScreen(data);
    }

    void postPaintScreen() override
    {
        if (m_touched && (m_growing ? m_progress < 1 : m_progress > 0))
            repaintLights();
        else if (m_touched && !m_growing && m_progress <= 0)
            m_touched = nullptr;
        effects->postPaintScreen();
    }

    bool paintWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask,
                     const Region &deviceRegion, WindowPaintData &data) override
    {
        if (!effects->paintWindow(renderTarget, viewport, w, mask, deviceRegion, data))
            return false;
        if (!m_touched || m_progress <= 0 || w != m_touched->effectWindow())
            return true;
        // Each light again, larger, over itself: the window drawn scaled about
        // the light's centre, and only inside the larger light's circle.
        const qreal s = 1 + (touchScale - 1) * m_progress;
        const QPointF origin = m_touched->frameGeometry().topLeft();
        for (const QPointF &c : GreenButtonFilter::lightCentres(m_touched)) {
            WindowPaintData light = data;
            light.setXScale(data.xScale() * s);
            light.setYScale(data.yScale() * s);
            light.setXTranslation(data.xTranslation() + c.x() * (1 - s));
            light.setYTranslation(data.yTranslation() + c.y() * (1 - s));
            const qreal r = lightRadius * s + 0.5;
            const RectF disc = viewport.mapToDeviceCoordinates(RectF(QRectF(origin + c - QPointF(r, r), QSizeF(2 * r, 2 * r))));
            const QRect device = QRectF(disc.x(), disc.y(), disc.width(), disc.height()).toAlignedRect();
            const Region clip(QRegion(device, QRegion::Ellipse));
            if (!effects->drawWindow(renderTarget, viewport, w, mask | PAINT_WINDOW_TRANSFORMED, clip, light))
                return false;
        }
        return true;
    }

public Q_SLOTS:
    Q_SCRIPTABLE void hold(double x, double y)
    {
        m_filter.holdFromApp(QPointF(x, y));
    }

private:
    void repaintLights()
    {
        if (!m_touched)
            return;
        const auto centres = GreenButtonFilter::lightCentres(m_touched);
        const qreal r = lightRadius * touchScale + 2;
        const QPointF origin = m_touched->frameGeometry().topLeft();
        effects->addRepaint(RectF(QRectF(origin + centres.first() - QPointF(r, r), origin + centres.last() + QPointF(r, r))));
    }

    GreenButtonFilter m_filter;
    QPointer<Window> m_touched;
    bool m_growing = false;
    qreal m_progress = 0;
    qreal m_from = 0;
    QElapsedTimer m_clock;
};

KWIN_EFFECT_FACTORY_SUPPORTED(GreenButtonEffect, "metadata.json", return GreenButtonEffect::supported();)

} // namespace KWin

#include "greenbutton.moc"

