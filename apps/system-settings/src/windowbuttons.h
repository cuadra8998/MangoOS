// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: the window's traffic lights, for an app that draws its own (in
// its sidebar, as macOS does) instead of KWin's title bar.
//  - They are drawn from the window theme the user picked (the Aurorae theme
//    in kwinrc, e.g. Golden Gate's glassy buttons), as KWin draws every other
//    window's: closeSvg, minimizeSvg and maximizeSvg are that theme's button
//    files ("" if the theme has none: the app keeps its flat circles). They
//    follow a change of theme at once.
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
        m_kwinrc = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/kwinrc");
        // kwinrc is replaced, not edited in place: watch its folder too.
        m_watcher.addPath(QFileInfo(m_kwinrc).absolutePath());
        m_watcher.addPath(m_kwinrc);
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
        QSettings kwinrc(m_kwinrc, QSettings::IniFormat);
        const QString library = kwinrc.value(QStringLiteral("org.kde.kdecoration2/library")).toString();
        QString theme = kwinrc.value(QStringLiteral("org.kde.kdecoration2/theme")).toString();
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

    QString m_kwinrc;
    QString m_themeDir;
    QFileSystemWatcher m_watcher;
    QTimer m_reread;
};
