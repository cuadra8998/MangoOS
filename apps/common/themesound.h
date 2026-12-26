// SPDX-License-Identifier: GPL-3.0-or-later
// Plays a sound from the chosen sound theme (System Settings > Sound), as
// macOS's Finder and Dock sounds follow the system's. Shared by Pantry and the
// Dock (header only).
//
// themeSound::play("mangoos-move-to-trash", "move-to-trash.wav"):
//   1. nothing when "Play user interface sound effects" is off
//      (kdeglobals [Sounds] Enable=false)
//   2. <name>.oga/.ogg/.wav from the theme in kdeglobals [Sounds] Theme, then
//      the themes it inherits from (index.theme Inherits=), in the user's
//      ~/.local/share/sounds first, then /usr/share/sounds
//   3. else the app's own file in mangoos/sounds/<fallback>
// It plays as an alert ("event" role), so the Alert volume applies.
#pragma once

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QStringList>

namespace themeSound {

inline QString themeDir(const QString &theme)
{
    return QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/") + theme,
                                  QStandardPaths::LocateDirectory);
}

inline QString find(const QString &name)
{
    const QString config = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("kdeglobals"));
    QStringList queue{QSettings(config, QSettings::IniFormat).value(QStringLiteral("Sounds/Theme"), QStringLiteral("MangoOS")).toString(),
                      QStringLiteral("MangoOS"), QStringLiteral("freedesktop")};
    QStringList seen;
    while (!queue.isEmpty()) {
        const QString theme = queue.takeFirst();
        if (theme.isEmpty() || seen.contains(theme) || seen.size() > 8)
            continue;
        seen << theme;
        const QString dir = themeDir(theme);
        if (dir.isEmpty())
            continue;
        for (const QString &sub : {QStringLiteral("stereo"), QString()})
            for (const QString &ext : {QStringLiteral(".oga"), QStringLiteral(".ogg"), QStringLiteral(".wav")}) {
                const QString file = dir + QLatin1Char('/') + (sub.isEmpty() ? QString() : sub + QLatin1Char('/')) + name + ext;
                if (QFileInfo::exists(file))
                    return file;
            }
        const QString inherits = QSettings(dir + QStringLiteral("/index.theme"), QSettings::IniFormat)
                                     .value(QStringLiteral("Sound Theme/Inherits")).toStringList().join(QLatin1Char(','));
        queue = inherits.split(QLatin1Char(','), Qt::SkipEmptyParts) + queue;
    }
    return {};
}

inline void play(const QString &name, const QString &fallback = QString())
{
    const QString config = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("kdeglobals"));
    if (QSettings(config, QSettings::IniFormat).value(QStringLiteral("Sounds/Enable"), true).toString() == QLatin1String("false"))
        return;
    QString file = find(name);
    if (file.isEmpty() && !fallback.isEmpty())
        file = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("mangoos/sounds/") + fallback);
    if (file.isEmpty())
        return;
    if (!QProcess::startDetached(QStringLiteral("paplay"), {QStringLiteral("--property=media.role=event"), file}))
        QProcess::startDetached(QStringLiteral("pw-play"), {file});
}

}
