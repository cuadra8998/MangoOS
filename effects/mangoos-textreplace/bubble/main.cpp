// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Text Replacements' suggestion (Bubble.qml): macOS's bubble under a
// typed keyword, showing its replacement, and the keyword's highlight. Click
// the bubble and the plugin (../textreplace.cpp) types the replacement; click
// its × and it goes away. Neither window takes the keyboard, so the text box
// keeps it. DBus starts this on the plugin's first call; it then stays.
//   Show(json)  {output, x, y (the keyword's start, desktop coordinates),
//               width (the keyword's), height (the text cursor's), text, dark}
//   Hide()
// Signals Accepted() and Dismissed() go back to the plugin.
#include <QDBusConnection>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QRegion>
#include <QWindow>

class Bubble : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.TextReplace")
public Q_SLOTS:
    Q_SCRIPTABLE void Show(const QString &json)
    {
        Q_EMIT shown(QJsonDocument::fromJson(json.toUtf8()).toVariant().toMap());
    }
    Q_SCRIPTABLE void Hide() { Q_EMIT hidden(); }

public:
    Q_INVOKABLE void accept() { Q_EMIT Accepted(); }
    Q_INVOKABLE void dismiss() { Q_EMIT Dismissed(); }
    // Only the bubble takes clicks; the rest of the overlay lets them through.
    Q_INVOKABLE void setInputArea(QWindow *window, qreal x, qreal y, qreal width, qreal height)
    {
        if (window)
            window->setMask(QRegion(QRectF(x, y, width, height).toAlignedRect()));
    }

Q_SIGNALS:
    Q_SCRIPTABLE void Accepted();
    Q_SCRIPTABLE void Dismissed();
    void shown(const QVariantMap &where);
    void hidden();
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    Bubble bubble;
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerService(QStringLiteral("org.mangoos.TextReplace")))
        return 0;   // already running
    bus.registerObject(QStringLiteral("/Bubble"), &bubble, QDBusConnection::ExportScriptableContents);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("bubble"), &bubble);
    engine.load(QUrl(QStringLiteral("qrc:/Bubble.qml")));
    return app.exec();
}

#include "main.moc"
