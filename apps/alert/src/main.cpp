// SPDX-License-Identifier: GPL-3.0-or-later
// "The window is not responding", as macOS 26 shows it. KWin starts its
// kwin_killer_helper when a window stops answering; MangoOS installs this in
// its place. KWin passes "--name value" pairs: the process id(s) ("pid", or
// "pidcount" with "pid0", "pid1", ...), "applicationname", "windowname",
// "hostname", the window id or app id, and a timestamp. It ends this helper
// itself when the window answers again.
//   Reopen        quits the app and starts it again (same command line)
//   Close         quits the app
//   Keep Waiting  closes the alert
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHostInfo>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTimer>
#include <KService>
#include <csignal>
#include <sys/types.h>
#include <unistd.h>

namespace
{
QStringList commandLine(qint64 pid)
{
    QFile file(QStringLiteral("/proc/%1/cmdline").arg(pid));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QStringList parts;
    for (const QByteArray &part : file.readAll().split('\0'))
        if (!part.isEmpty())
            parts << QString::fromLocal8Bit(part);
    return parts;
}

// The app's icon: its desktop file (by app id, then by program name).
QString appIcon(const QString &appId, const QString &appName, const QStringList &command)
{
    QList<KService::Ptr> candidates;
    if (!appId.isEmpty()) {
        candidates << KService::serviceByDesktopName(appId) << KService::serviceByStorageId(appId + QStringLiteral(".desktop"));
    }
    if (!command.isEmpty())
        candidates << KService::serviceByDesktopName(QFileInfo(command.first()).fileName());
    if (!appName.isEmpty())
        candidates << KService::serviceByDesktopName(appName.toLower());
    for (const KService::Ptr &service : candidates)
        if (service && !service->icon().isEmpty())
            return service->icon();
    return !appId.isEmpty() ? appId : appName.toLower();
}
} // namespace

class Actions : public QObject
{
    Q_OBJECT
public:
    QList<qint64> pids;
    QStringList command;
    bool local = true;
    Q_INVOKABLE void reopen()
    {
        close(false);
        // Once the old one is gone, the same command again, on its own.
        const QStringList cmd = command;
        QTimer::singleShot(400, qApp, [cmd] {
            if (!cmd.isEmpty())
                QProcess::startDetached(cmd.first(), cmd.mid(1), QDir::homePath());
            qApp->quit();
        });
    }
    Q_INVOKABLE void close(bool quit = true)
    {
        if (local)
            for (const qint64 pid : pids)
                if (pid > 1)
                    ::kill(pid_t(pid), SIGKILL);
        if (quit)
            qApp->quit();
    }
    Q_INVOKABLE void wait() { qApp->quit(); }
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    app.setDesktopFileName(QStringLiteral("org.mangoos.NotResponding"));
    app.setQuitOnLastWindowClosed(true);

    // "--name value" pairs, whatever KWin passes.
    QHash<QString, QString> args;
    const QStringList list = app.arguments();
    for (int i = 1; i + 1 < list.size(); ++i) {
        if (list[i].startsWith(QLatin1String("--"))) {
            args.insert(list[i].mid(2), list[i + 1]);
            ++i;
        }
    }
    Actions actions;
    if (args.contains(QStringLiteral("pidcount"))) {
        const int count = args.value(QStringLiteral("pidcount")).toInt();
        for (int i = 0; i < count; ++i)
            actions.pids << args.value(QStringLiteral("pid%1").arg(i)).toLongLong();
    } else if (args.contains(QStringLiteral("pid"))) {
        actions.pids << args.value(QStringLiteral("pid")).toLongLong();
    }
    const QString host = args.value(QStringLiteral("hostname"));
    actions.local = host.isEmpty() || host == QHostInfo::localHostName() || host == QLatin1String("localhost");
    if (!actions.pids.isEmpty())
        actions.command = commandLine(actions.pids.first());
    const QString appName = args.value(QStringLiteral("applicationname"));
    const QString appId = args.value(QStringLiteral("appid"));

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("actions"), &actions);
    engine.rootContext()->setContextProperty(QStringLiteral("appBadge"), appIcon(appId, appName, actions.command));
    engine.rootContext()->setContextProperty(QStringLiteral("canReopen"), actions.local && !actions.command.isEmpty());
    engine.load(QUrl(QStringLiteral("qrc:/qml/NotResponding.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}

#include "main.moc"
