// SPDX-License-Identifier: GPL-3.0-or-later
// How light the wallpaper is behind a spot on the desktop, so the desktop's
// labels can be dark on light wallpaper and white on dark, as macOS's are.
#pragma once
#include <QFileSystemWatcher>
#include <QImage>
#include <QObject>
#include <QTimer>

class WallpaperInk : public QObject
{
    Q_OBJECT
    // Changes whenever the wallpaper does; bindings read it to update.
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit WallpaperInk(QObject *parent = nullptr);
    int revision() const { return m_revision; }
    // Average lightness (0 black … 1 white) of a screen rectangle on a
    // screen of the given size, or -1 when the wallpaper isn't known.
    Q_INVOKABLE qreal luma(qreal x, qreal y, qreal w, qreal h, qreal screenWidth, qreal screenHeight) const;
Q_SIGNALS:
    void changed();
private:
    void reload();
    QString m_config, m_path;
    int m_fill = 2;
    QImage m_image;  // small, for sampling
    int m_revision = 0;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
};
