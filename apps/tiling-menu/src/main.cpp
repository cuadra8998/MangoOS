// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: macOS 26's green-button menu (qml/TilingMenu.qml). It stays
// running once started (DBus starts it on the first call) so the menu opens
// at once. The green-button KWin plugin (effects/mangoos-greenbutton) calls:
//   show(json)      open the menu for a window: {x, y} the centre of its green
//                   button (desktop coordinates), output, windows (how many
//                   could be arranged), fullScreen, screens [{index, name}]
//   enterButton()   the pointer is back on the green button
//   leaveButton()   the pointer left the green button (the menu closes unless
//                   it moves onto the menu)
//   release()       the button was let go off the green button: the layout
//                   under the pointer, if any, is chosen
//   hide()
// and, for touch (qml/TouchLights.qml, macOS 27's larger traffic lights):
//   showLights(json)  {x, y} the green light's centre (desktop coordinates),
//                     output, theme (the window theme's folder)
//   pressLight(json)  {index, dx, dy}: the light under a finger, and the
//                     finger's offset from its centre (points)
//   releaseLight()
//   hideLights()
// A chosen item runs the script's shortcut "MangoOS Tiling: <item>".
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QPainterPath>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QRegion>
#include <QWindow>
#include <KWindowEffects>
#include <cmath>

namespace
{
// A menu panel: a rounded rectangle {x, y, width, height, radius}, with, if
// it has "arrowX", the popover's arrow on top: its tip at (arrowX, arrowY).
// The arrow traced from macOS 26 (2.15 px per point): sides about 41 degrees
// off vertical, a rounded tip, and curved feet where it meets the panel.
QPainterPath panelPath(const QVariantMap &p)
{
    const qreal x = p.value(QStringLiteral("x")).toReal(), y = p.value(QStringLiteral("y")).toReal();
    const qreal w = p.value(QStringLiteral("width")).toReal(), h = p.value(QStringLiteral("height")).toReal();
    const qreal r = p.value(QStringLiteral("radius")).toReal();
    QPainterPath path;
    path.addRoundedRect(QRectF(x, y, w, h), r, r);
    if (p.contains(QStringLiteral("arrowX"))) {
        const qreal ax = p.value(QStringLiteral("arrowX")).toReal(), ay = p.value(QStringLiteral("arrowY")).toReal();
        const qreal slope = 0.87;          // half width per unit of height
        const qreal apex = ay - 1.6;       // where the straight sides would meet
        const qreal tip = 3.2;             // the tip's rounding, down the sides
        const qreal foot = 2.0, spread = 2.4;
        const qreal half = slope * (y - apex);
        QPainterPath arrow;
        arrow.moveTo(ax - half - spread, y + 1);
        arrow.lineTo(ax - half - spread, y);
        arrow.quadTo(ax - half, y, ax - slope * (y - foot - apex), y - foot);
        arrow.lineTo(ax - slope * tip, apex + tip);
        arrow.quadTo(ax, apex, ax + slope * tip, apex + tip);
        arrow.lineTo(ax + slope * (y - foot - apex), y - foot);
        arrow.quadTo(ax + half, y, ax + half + spread, y);
        arrow.lineTo(ax + half + spread, y + 1);
        arrow.closeSubpath();
        path = path.united(arrow);
    }
    return path.simplified();
}
} // namespace

class Menu : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.TilingMenu")
public Q_SLOTS:
    Q_SCRIPTABLE void show(const QString &json)
    {
        Q_EMIT shown(QJsonDocument::fromJson(json.toUtf8()).toVariant().toMap());
    }
    Q_SCRIPTABLE void enterButton() { Q_EMIT buttonEntered(); }
    Q_SCRIPTABLE void leaveButton() { Q_EMIT buttonLeft(); }
    Q_SCRIPTABLE void release() { Q_EMIT released(); }
    Q_SCRIPTABLE void hide() { Q_EMIT hidden(); }
    Q_SCRIPTABLE void showLights(const QString &json)
    {
        Q_EMIT lightsShown(QJsonDocument::fromJson(json.toUtf8()).toVariant().toMap());
    }
    Q_SCRIPTABLE void hideLights() { Q_EMIT lightsHidden(); }
    Q_SCRIPTABLE void pressLight(const QString &json)
    {
        Q_EMIT lightPressed(QJsonDocument::fromJson(json.toUtf8()).toVariant().toMap());
    }
    Q_SCRIPTABLE void releaseLight() { Q_EMIT lightReleased(); }

public:

    // The panel's outline, for the QML to draw its edge.
    Q_INVOKABLE QString outline(const QVariantMap &panel) const
    {
        const QPainterPath path = panelPath(panel);
        QString svg;
        for (int i = 0; i < path.elementCount(); ++i) {
            const auto e = path.elementAt(i);
            if (e.isMoveTo())
                svg += QStringLiteral("M %1 %2 ").arg(e.x).arg(e.y);
            else if (e.isLineTo())
                svg += QStringLiteral("L %1 %2 ").arg(e.x).arg(e.y);
            else if (e.type == QPainterPath::CurveToElement) {
                const auto c2 = path.elementAt(i + 1), end = path.elementAt(i + 2);
                svg += QStringLiteral("C %1 %2 %3 %4 %5 %6 ").arg(e.x).arg(e.y).arg(c2.x).arg(c2.y).arg(end.x).arg(end.y);
                i += 2;
            }
        }
        return svg + QStringLiteral("Z");
    }

    // Glass behind the panels, and clicks only on them.
    Q_INVOKABLE void setPanels(QWindow *window, const QVariantList &panels) const
    {
        if (!window)
            return;
        QRegion region;
        for (const QVariant &panel : panels)
            for (const QPolygonF &polygon : panelPath(panel.toMap()).toFillPolygons())
                region |= QRegion(polygon.toPolygon(), Qt::WindingFill);
        window->setMask(region);
        KWindowEffects::enableBlurBehind(window, !region.isEmpty(), region);
    }

    Q_INVOKABLE void choose(const QString &item)
    {
        auto call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/kwin"),
                                                   QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut"));
        call << QStringLiteral("MangoOS Tiling: ") + item;
        QDBusConnection::sessionBus().asyncCall(call);
    }

Q_SIGNALS:
    void shown(const QVariantMap &data);
    void buttonEntered();
    void buttonLeft();
    void released();
    void hidden();
    void lightsShown(const QVariantMap &data);
    void lightsHidden();
    void lightPressed(const QVariantMap &data);
    void lightReleased();
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    app.setDesktopFileName(QStringLiteral("org.mangoos.TilingMenu"));
    app.setQuitOnLastWindowClosed(false);

    Menu menu;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("menu"), &menu);
    engine.load(QUrl(QStringLiteral("qrc:/qml/TilingMenu.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    engine.load(QUrl(QStringLiteral("qrc:/qml/TouchLights.qml")));

    auto bus = QDBusConnection::sessionBus();
    bus.registerObject(QStringLiteral("/TilingMenu"), &menu, QDBusConnection::ExportScriptableSlots);
    if (!bus.registerService(QStringLiteral("org.mangoos.TilingMenu")))
        return 0; // already running
    return app.exec();
}

#include "main.moc"
