// SPDX-License-Identifier: GPL-3.0-or-later
#include "wallpaperink.h"

#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>

WallpaperInk::WallpaperInk(QObject *parent)
    : QObject(parent)
    , m_config(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc"))
{
    // Plasma rewrites the file (a new inode), so the watch is renewed each time.
    m_settle.setSingleShot(true);
    m_settle.setInterval(300);
    connect(&m_settle, &QTimer::timeout, this, &WallpaperInk::reload);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_settle, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    m_watcher.addPath(QFileInfo(m_config).absolutePath());
    reload();
}

void WallpaperInk::reload()
{
    if (QFileInfo::exists(m_config) && !m_watcher.files().contains(m_config))
        m_watcher.addPath(m_config);
    // The desktop's image: the first screen's containment that belongs to an
    // activity (panels have none) and uses the Image wallpaper.
    QFile f(m_config);
    QString path, firstPath;
    int fill = 2, firstFill = 2;
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&f);
        QString group, section;
        QHash<QString, QString> activity, screen;
        QHash<QString, QString> image, fillMode;
        while (!in.atEnd()) {
            const QString line = in.readLine().trimmed();
            if (line.startsWith(QLatin1Char('['))) {
                group = line;
                // [Containments][28]... -> "28"
                section = line.section(QLatin1Char(']'), 1, 1).mid(1);
                continue;
            }
            if (!group.startsWith(QLatin1String("[Containments]"))) continue;
            const QString key = line.section(QLatin1Char('='), 0, 0), value = line.section(QLatin1Char('='), 1);
            if (group == QStringLiteral("[Containments][%1]").arg(section)) {
                if (key == QLatin1String("activityId")) activity[section] = value;
                if (key == QLatin1String("lastScreen")) screen[section] = value;
            } else if (group == QStringLiteral("[Containments][%1][Wallpaper][org.kde.image][General]").arg(section)) {
                if (key == QLatin1String("Image")) image[section] = value;
                if (key == QLatin1String("FillMode")) fillMode[section] = value;
            }
        }
        for (auto it = image.begin(); it != image.end(); ++it) {
            const QString id = it.key();
            if (activity.value(id).isEmpty()) continue;
            if (firstPath.isEmpty()) { firstPath = it.value(); firstFill = fillMode.value(id, QStringLiteral("2")).toInt(); }
            if (screen.value(id, QStringLiteral("0")) == QLatin1String("0")) { path = it.value(); fill = fillMode.value(id, QStringLiteral("2")).toInt(); break; }
        }
    }
    if (path.isEmpty()) { path = firstPath; fill = firstFill; }
    if (path.startsWith(QLatin1String("file:"))) path = QUrl(path).toLocalFile();
    if (path == m_path && fill == m_fill && !m_image.isNull()) return;
    m_path = path;
    m_fill = fill;
    m_image = QImage();
    if (QFileInfo(path).isFile()) {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QSize size = reader.size();
        if (size.isValid() && size.width() > 480)
            reader.setScaledSize(size.scaled(480, 480, Qt::KeepAspectRatioByExpanding));
        m_image = reader.read().convertToFormat(QImage::Format_RGB32);
    }
    ++m_revision;
    Q_EMIT changed();
}

qreal WallpaperInk::luma(qreal x, qreal y, qreal w, qreal h, qreal sw, qreal sh) const
{
    if (m_image.isNull() || sw <= 0 || sh <= 0) return -1;
    // Where the screen falls on the image, by Plasma's fill mode:
    // 0 stretch, 1 fit (centred), 2 crop (default; anything else too).
    const qreal iw = m_image.width(), ih = m_image.height();
    qreal scale = m_fill == 1 ? std::min(sw / iw, sh / ih) : std::max(sw / iw, sh / ih);
    qreal sx = scale, sy = scale;
    if (m_fill == 0) { sx = sw / iw; sy = sh / ih; }
    const qreal ox = (sw - iw * sx) / 2, oy = (sh - ih * sy) / 2;
    const int x0 = std::clamp(int((x - ox) / sx), 0, int(iw) - 1), x1 = std::clamp(int((x + w - ox) / sx), 0, int(iw) - 1);
    const int y0 = std::clamp(int((y - oy) / sy), 0, int(ih) - 1), y1 = std::clamp(int((y + h - oy) / sy), 0, int(ih) - 1);
    qreal sum = 0;
    int n = 0;
    for (int py = y0; py <= y1; ++py) {
        const QRgb *row = reinterpret_cast<const QRgb *>(m_image.constScanLine(py));
        for (int px = x0; px <= x1; ++px, ++n)
            sum += 0.2126 * qRed(row[px]) + 0.7152 * qGreen(row[px]) + 0.0722 * qBlue(row[px]);
    }
    return n ? sum / n / 255.0 : -1;
}
