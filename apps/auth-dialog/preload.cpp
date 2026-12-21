// MangoOS password dialog. Loading this library registers its resources
// (resources.qrc) ahead of the polkit agent's own, so the agent's
// qrc:/qml/QuickAuthDialog.qml is the one in qml/; and it gives that QML a
// small helper, org.mangoos.auth's AuthHelper.
#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QObject>
#include <QQmlEngine>
#include <QStandardPaths>

namespace
{
class AuthHelper : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    // "Use Password...": the login rules skip the fingerprint for the next
    // request (mangoos-fingerid-check reads this note; it lasts 15 seconds).
    Q_INVOKABLE bool usePasswordOnce() const
    {
        QFile note(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/mangoos-use-password"));
        if (!note.open(QIODevice::WriteOnly | QIODevice::Truncate))
            return false;
        note.write(QByteArray::number(QDateTime::currentSecsSinceEpoch()));
        return true;
    }
};

void registerHelper()
{
    qmlRegisterSingletonType<AuthHelper>("org.mangoos.auth", 1, 0, "AuthHelper", [](QQmlEngine *, QJSEngine *) -> QObject * {
        return new AuthHelper;
    });
}
}

Q_COREAPP_STARTUP_FUNCTION(registerHelper)

#include "preload.moc"
