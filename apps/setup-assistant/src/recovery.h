// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Recovery (the USB stick): the disks to install to, the install
// itself (mangoos-install-helper, through pkexec) and the utilities.
#pragma once

#include <QObject>
#include <QPointer>

class QMenu;
class QQuickItem;
#include <QProcess>
#include <QUrl>
#include <QVariantList>

class Recovery : public QObject
{
    Q_OBJECT
    // Disks: { device, model, size, removable, systems ["Windows", "Linux"],
    // free (bytes free for MangoOS alongside, 0 if it can't go there) }.
    Q_PROPERTY(QVariantList disks READ disks NOTIFY disksChanged)
    // Volumes made in Disk Utility to install on, keeping the layout:
    // { device, disk, label, fstype, size, esp, boot, removable }.
    Q_PROPERTY(QVariantList volumes READ volumes NOTIFY disksChanged)
    Q_PROPERTY(bool tpm READ tpm NOTIFY disksChanged)
    Q_PROPERTY(bool installing READ installing NOTIFY installingChanged)
    // The Recovery/Installer Log: { time, level ("error", "progress",
    // "info"), text }, oldest first.
    Q_PROPERTY(QVariantList log READ log NOTIFY logChanged)

public:
    explicit Recovery(bool test, QObject *parent = nullptr);

    QVariantList disks() const { return m_disks; }
    QVariantList volumes() const { return m_volumes; }
    bool tpm() const { return m_tpm; }
    bool installing() const { return m_install != nullptr; }
    QVariantList log() const { return m_log; }
    Q_INVOKABLE void addLog(const QString &level, const QString &text);
    // Saves the log as text where the person chose; false if it can't.
    Q_INVOKABLE bool saveLog(const QUrl &file, const QString &text);

    Q_INVOKABLE void loadDisks();
    // kind: "disk" (erased, automatic layout), "alongside" (the disk's free
    // space) or "volume" (one made in Disk Utility, layout kept).
    Q_INVOKABLE void install(const QString &kind, const QString &device);
    Q_INVOKABLE void cancel();
    // "firefox", "diskutility", "terminal"
    Q_INVOKABLE void launch(const QString &what, const QString &language);
    Q_INVOKABLE void restart();
    Q_INVOKABLE void shutDown();
    Q_INVOKABLE QString sizeText(double bytes) const;
    // A menu-bar menu: a real menu under `anchor` (its bottom left, moved
    // by dx). Items: { text, action, shortcut, enabled } or { separator }.
    // menuTriggered(action) when one is chosen; menuClosed() either way.
    Q_INVOKABLE void popupMenu(const QVariantList &items, QQuickItem *anchor, qreal dx);

Q_SIGNALS:
    void disksChanged();
    void installingChanged();
    void progress(double fraction, const QString &stage, int minutesLeft);
    void finished(bool ok, const QString &error);
    void menuTriggered(const QString &action);
    void logChanged();
    void menuClosed();

private:
    void simulate();
    void addTestDisks();
    void logComputer();
    void writeFirefoxProfile(const QString &dir, const QString &page);
    QString m_installErrors;

    bool m_test;
    bool m_tpm = false;
    QVariantList m_disks;
    QVariantList m_volumes;
    QProcess *m_install = nullptr;
    qint64 m_started = 0;
    QPointer<QMenu> m_menu;
    QVariantList m_log;
};
