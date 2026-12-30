// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: the window's traffic lights, for an app that draws its own (in
// its sidebar, as macOS does) instead of KWin's title bar.
//  - They are drawn from the window theme the user picked (the Aurorae theme
//    in kwinrc, e.g. Golden Gate's glassy buttons; read as KWin reads it:
//    the user's kwinrc, then the look's defaults in kdedefaults/kwinrc,
//    where a new account has it, then the system's), as KWin draws every other
//    window's: closeSvg, minimizeSvg and maximizeSvg are that theme's button
//    files ("" if the theme has none: the app keeps its flat circles). They
//    follow a change of theme at once.
//  - KWin's green-button plugin is told where they are (place), so a finger
//    on them brings up macOS 27's larger lights.
//  - Held, the green light asks KWin's green-button plugin
//    (effects/mangoos-greenbutton) for macOS 26's tiling menu: hold(x, y),
//    the light's centre in the window.
#pragma once

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointF>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

class WindowButtons : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString closeSvg READ closeSvg NOTIFY themeChanged)
    Q_PROPERTY(QString minimizeSvg READ minimizeSvg NOTIFY themeChanged)
    Q_PROPERTY(QString maximizeSvg READ maximizeSvg NOTIFY themeChanged)
public:
    explicit WindowButtons(QObject *parent = nullptr)
        : QObject(parent)
    {
        const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        m_kwinrc = config + QStringLiteral("/kwinrc");
        m_defaults = config + QStringLiteral("/kdedefaults/kwinrc");
        // kwinrc is replaced, not edited in place: watch its folder too.
        m_watcher.addPath(QFileInfo(m_kwinrc).absolutePath());
        m_watcher.addPath(m_kwinrc);
        if (QFileInfo::exists(QFileInfo(m_defaults).absolutePath()))
            m_watcher.addPath(QFileInfo(m_defaults).absolutePath());
        connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_reread.start(); });
        connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_reread.start(); });
        m_reread.setSingleShot(true);
        m_reread.setInterval(150);
        connect(&m_reread, &QTimer::timeout, this, &WindowButtons::readTheme);
        readTheme();
    }

    QString closeSvg() const { return button(QStringLiteral("close")); }
    QString minimizeSvg() const { return button(QStringLiteral("minimize")); }
    QString maximizeSvg() const { return button(QStringLiteral("maximize")); }

    // Where the green light's centre is in the window, for KWin's larger
    // lights on touch: lights(x, y).
    Q_INVOKABLE void place(qreal x, qreal y)
    {
        if (QPointF(x, y) == m_placed)
            return;
        m_placed = QPointF(x, y);
        auto call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/MangoOS/GreenButton"),
                                                   QStringLiteral("org.mangoos.GreenButton"), QStringLiteral("lights"));
        call << double(x) << double(y);
        QDBusConnection::sessionBus().send(call);
    }

    Q_INVOKABLE void hold(qreal x, qreal y) const
    {
        auto call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/MangoOS/GreenButton"),
                                                   QStringLiteral("org.mangoos.GreenButton"), QStringLiteral("hold"));
        call << double(x) << double(y);
        QDBusConnection::sessionBus().send(call);
    }

Q_SIGNALS:
    void themeChanged();

private:
    QString button(const QString &name) const
    {
        if (m_themeDir.isEmpty())
            return {};
        for (const QString &suffix : {QStringLiteral(".svg"), QStringLiteral(".svgz")}) {
            const QString path = m_themeDir + QLatin1Char('/') + name + suffix;
            if (QFileInfo::exists(path))
                return path;
        }
        return {};
    }

    void readTheme()
    {
        if (!m_watcher.files().contains(m_kwinrc) && QFileInfo::exists(m_kwinrc))
            m_watcher.addPath(m_kwinrc);
        const QString library = kwinValue(QStringLiteral("org.kde.kdecoration2/library"));
        QString theme = kwinValue(QStringLiteral("org.kde.kdecoration2/theme"));
        const QString prefix = QStringLiteral("__aurorae__svg__");
        QString dir;
        if (library.startsWith(QLatin1String("org.kde.kwin.aurorae")) && theme.startsWith(prefix)) {
            theme = theme.mid(prefix.size());
            dir = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("aurorae/themes/") + theme,
                                         QStandardPaths::LocateDirectory);
        }
        if (dir != m_themeDir) {
            m_themeDir = dir;
            Q_EMIT themeChanged();
        }
    }

    // A kwinrc value as KWin sees it: the first of the user's kwinrc, the
    // look's defaults (kdedefaults) and the system's (XDG_CONFIG_DIRS) that
    // has it.
    QString kwinValue(const QString &key) const
    {
        QStringList files{m_kwinrc, m_defaults};
        const QString dirs = qEnvironmentVariable("XDG_CONFIG_DIRS", QStringLiteral("/etc/xdg"));
        for (const QString &dir : dirs.split(QLatin1Char(':'), Qt::SkipEmptyParts))
            files << dir + QStringLiteral("/kwinrc");
        for (const QString &file : files) {
            if (!QFileInfo::exists(file))
                continue;
            const QSettings rc(file, QSettings::IniFormat);
            if (rc.contains(key))
                return rc.value(key).toString();
        }
        return {};
    }

    QPointF m_placed{-1, -1};
    QString m_kwinrc;
    QString m_defaults;
    QString m_themeDir;
    QFileSystemWatcher m_watcher;
    QTimer m_reread;
};
