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
// Touch (macOS 27's touchscreen Macs, measured frame by frame from 1080p
// hands-on video): a finger on the traffic lights doesn't press them; it
// brings up larger ones, with their symbols, on a capsule of About This Mac's
// glass. A light under a finger swells and is pulled towards it; let go on
// it, it closes, minimizes or zooms, and anywhere else, nothing. They go back
// 0.55 s after the finger lifts, or at once on a touch or click elsewhere.
// The tiling-menu helper draws them (qml/TouchLights.qml); this takes the
// touches and acts (2026-12-30).
//
// This is an effect only to be loaded the way KWin loads its plugins; it
// draws nothing. It watches the pointer with an input filter, which runs
// before the window decoration sees the button.
#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <core/output.h>
#include <input.h>
#include <input_event.h>
#include <window.h>
#include <workspace.h>

#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QLineF>
#include <QStandardPaths>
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
// The larger lights: their diameter and spacing, and the capsule's padding.
constexpr qreal bigLight = 32;
constexpr qreal bigGap = 42;
constexpr qreal capsulePad = 9;
constexpr int stayMs = 550;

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

// Where MangoOS's own apps (Settings, System Information, Pantry), which draw
// their lights in their sidebar, have their green light: they say, over DBus
// (lights(x, y)), by process.
QHash<pid_t, QPointF> &appLights()
{
    static QHash<pid_t, QPointF> lights;
    return lights;
}

QPointF centreFor(const Window *window)
{
    if (!window->isDecorated()) {
        const auto it = appLights().constFind(window->pid());
        if (it != appLights().constEnd())
            return *it;
    }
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
        if (event->state == PointerButtonState::Pressed && pointerPressHook)
            pointerPressHook();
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

    // Touch on the traffic lights: the effect (TouchLights) decides.
    std::function<bool(qint32, const QPointF &)> touchDownHook;
    std::function<bool(qint32, const QPointF &)> touchMotionHook;
    std::function<bool(qint32)> touchUpHook;
    std::function<void()> touchCancelHook;
    std::function<void()> pointerPressHook;
    bool touchDown(TouchDownEvent *event) override
    {
        return touchDownHook && touchDownHook(event->id, event->pos);
    }
    bool touchMotion(TouchMotionEvent *event) override
    {
        return touchMotionHook && touchMotionHook(event->id, event->pos);
    }
    bool touchUp(TouchUpEvent *event) override
    {
        return touchUpHook && touchUpHook(event->id);
    }
    bool touchCancel() override
    {
        if (touchCancelHook)
            touchCancelHook();
        return false;
    }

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

    // The lights' three centres in the window's frame, at rest or larger.
    static QList<QPointF> lightCentres(const Window *window, qreal gap = lightGap)
    {
        const QPointF green = centreFor(window);
        return {green - QPointF(2 * gap, 0), green - QPointF(gap, 0), green};
    }

    static Window *lightsAt(const QPointF &pos)
    {
        Window *window = input()->findToplevel(pos);
        if (!window || !window->isNormalWindow() || window->isFullScreen())
            return nullptr;
        if (!window->isDecorated() && !appLights().contains(window->pid()) && !drawsThemedLights(window))
            return nullptr;
        const QPointF local = pos - window->frameGeometry().topLeft();
        const auto centres = lightCentres(window);
        // The strip, with a finger's slack around it.
        const QRectF strip(centres.first() - QPointF(lightRadius + 6, lightRadius + 6),
                           centres.last() + QPointF(lightRadius + 6, lightRadius + 6));
        return strip.contains(local) ? window : nullptr;
    }

private:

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
};

class GreenButtonEffect : public Effect, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.GreenButton")
public:
    GreenButtonEffect()
    {
        input()->installInputEventFilter(&m_filter);
        m_filter.touchDownHook = [this](qint32 id, const QPointF &pos) { return touchDown(id, pos); };
        m_filter.touchMotionHook = [this](qint32 id, const QPointF &pos) {
            if (id != m_touchId)
                return false;
            m_lastPos = pos;
            if (m_pressed < 0)
                m_pressed = bigLightAt(pos);   // a finger slid onto one
            press();
            return true;
        };
        m_filter.touchUpHook = [this](qint32 id) { return touchUp(id); };
        m_filter.touchCancelHook = [this] { m_touchId = -1; close(); };
        m_filter.pointerPressHook = [this] { if (m_open) close(); };
        m_stay.setSingleShot(true);
        m_stay.setInterval(stayMs);
        QObject::connect(&m_stay, &QTimer::timeout, this, [this] { close(); });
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
        return false;
    }

public Q_SLOTS:
    Q_SCRIPTABLE void hold(double x, double y)
    {
        m_filter.holdFromApp(QPointF(x, y));
    }

    // A MangoOS app's green light, its centre in its windows.
    Q_SCRIPTABLE void lights(double x, double y)
    {
        if (!calledFromDBus())
            return;
        const auto pid = connection().interface()->servicePid(message().service());
        if (pid.isValid() && pid.value() > 0)
            appLights().insert(pid_t(pid.value()), QPointF(x, y));
    }

private:
    // The larger lights' centres in the frame: out to the left of the green
    // one, moved onto the screen if that's past its edge (a window at the
    // screen's left edge).
    QList<QPointF> bigCentres() const
    {
        auto c = GreenButtonFilter::lightCentres(m_window, bigGap);
        for (QPointF &p : c)
            p += m_shift;
        return c;
    }

    QRectF capsuleRect() const
    {
        const auto c = bigCentres();
        const qreal r = bigLight / 2 + capsulePad;
        return QRectF(c.first() - QPointF(r, r), c.last() + QPointF(r, r));
    }

    // Which larger light is at pos (0 close, 1 minimize, 2 zoom), -1 none.
    int bigLightAt(const QPointF &pos) const
    {
        if (!m_window)
            return -1;
        const QPointF local = pos - m_window->frameGeometry().topLeft();
        const auto c = bigCentres();
        for (int i = 0; i < 3; ++i)
            if (QLineF(local, c[i]).length() <= bigLight / 2 + 4)
                return i;
        return -1;
    }

    bool onCapsule(const QPointF &pos) const
    {
        return m_window && capsuleRect().contains(pos - m_window->frameGeometry().topLeft());
    }

    bool touchDown(qint32 id, const QPointF &pos)
    {
        if (m_touchId >= 0)
            return false;
        if (m_open && onCapsule(pos)) {
            m_touchId = id;
            m_pressed = bigLightAt(pos);
            m_lastPos = pos;
            m_stay.stop();
            press();
            return true;
        }
        if (m_open)
            close();
        if (Window *window = GreenButtonFilter::lightsAt(pos)) {
            open(window);
            m_touchId = id;
            m_pressed = -1;   // this touch only brings them up
            m_lastPos = pos;
            return true;
        }
        return false;
    }

    bool touchUp(qint32 id)
    {
        if (id != m_touchId)
            return false;
        m_touchId = -1;
        Window *window = m_window;
        if (window && m_pressed >= 0 && bigLightAt(m_lastPos) == m_pressed) {
            const int which = m_pressed;
            close();
            workspace()->activateWindow(window);
            if (which == 0 && window->isCloseable())
                window->closeWindow();
            else if (which == 1 && window->isMinimizable())
                window->setMinimized(true);
            else if (which == 2) {
                const bool full = window->maximizeMode() == MaximizeFull;
                window->setMaximize(!full, !full);
            }
            return true;
        }
        if (m_pressed >= 0)
            callMenu(QStringLiteral("releaseLight"));
        m_pressed = -1;
        m_stay.start();
        return true;
    }

    // The light under the finger swells and is pulled towards it.
    void press()
    {
        if (!m_window || m_pressed < 0)
            return;
        const auto c = bigCentres();
        const QPointF d = m_lastPos - m_window->frameGeometry().topLeft() - c[m_pressed];
        const QJsonObject info{{QStringLiteral("index"), m_pressed},
                               {QStringLiteral("dx"), d.x()},
                               {QStringLiteral("dy"), d.y()}};
        callMenu(QStringLiteral("pressLight"), {QString::fromUtf8(QJsonDocument(info).toJson(QJsonDocument::Compact))});
    }

    void open(Window *window)
    {
        m_window = window;
        m_open = true;
        m_shift = QPointF();
        const RectF out = window->output()->geometryF();
        const QRectF screen = QRectF(out.x(), out.y(), out.width(), out.height()).adjusted(4, 4, -4, -4);
        const QRectF capsule = capsuleRect().translated(window->frameGeometry().topLeft());
        m_shift.setX(std::max<qreal>(0, screen.left() - capsule.left()) - std::max<qreal>(0, capsule.right() - screen.right()));
        m_shift.setY(std::max<qreal>(0, screen.top() - capsule.top()));
        const QPointF green = window->frameGeometry().topLeft() + centreFor(window) + m_shift;
        const QString dir = themeDir();
        const QJsonObject info{{QStringLiteral("x"), green.x()},
                               {QStringLiteral("y"), green.y()},
                               {QStringLiteral("output"), window->output()->name()},
                               {QStringLiteral("theme"), dir}};
        callMenu(QStringLiteral("showLights"), {QString::fromUtf8(QJsonDocument(info).toJson(QJsonDocument::Compact))});
    }

    void close()
    {
        m_stay.stop();
        if (!m_open)
            return;
        m_open = false;
        callMenu(QStringLiteral("hideLights"));
    }

    // The window theme's folder (Aurorae), for its button pictures.
    static QString themeDir()
    {
        const KConfigGroup deco(KSharedConfig::openConfig(QStringLiteral("kwinrc")), QStringLiteral("org.kde.kdecoration2"));
        QString name = deco.readEntry("theme", QString()).remove(QStringLiteral("__aurorae__svg__"));
        if (name.isEmpty())
            name = QStringLiteral("MacGoldenGateLiquidKde-Dark");
        const QString found = QStandardPaths::locate(QStandardPaths::GenericDataLocation,
                                                     QStringLiteral("aurorae/themes/%1/close.svg").arg(name));
        return found.isEmpty() ? QString() : found.left(found.size() - int(qstrlen("close.svg")));
    }

    GreenButtonFilter m_filter;
    QPointer<Window> m_window;
    bool m_open = false;
    QTimer m_stay;
    qint32 m_touchId = -1;
    int m_pressed = -1;
    QPointF m_shift;
    QPointF m_lastPos;
};

KWIN_EFFECT_FACTORY_SUPPORTED(GreenButtonEffect, "metadata.json", return GreenButtonEffect::supported();)

} // namespace KWin

#include "greenbutton.moc"

