// SPDX-License-Identifier: GPL-3.0-or-later
// FingerID: MangoOS's Touch ID. Fingerprints are kept by fprintd (the
// system's fingerprint service); this talks to it over D-Bus for
// FingerID & Password: is there a reader, which fingers are saved, adding
// one (enrolment, a scan at a time) and removing one.
#pragma once

#include <QDBusObjectPath>
#include <QObject>
#include <QStringList>
#include <functional>

class QDBusPendingCall;

class FingerId : public QObject
{
    Q_OBJECT
    // A reader fprintd can use.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(QString readerName READ readerName NOTIFY changed)
    // Saved fingers, by fprintd's names ("right-index-finger").
    Q_PROPERTY(QStringList fingers READ fingers NOTIFY changed)
    // Scans a finger takes to save.
    Q_PROPERTY(int stages READ stages NOTIFY changed)
    Q_PROPERTY(bool enrolling READ enrolling NOTIFY enrollingChanged)

public:
    explicit FingerId(QObject *parent = nullptr);

    bool available() const { return !m_device.isEmpty(); }
    QString readerName() const { return m_readerName; }
    QStringList fingers() const { return m_fingers; }
    int stages() const { return m_stages; }
    bool enrolling() const { return m_enrolling; }

    Q_INVOKABLE void refresh();
    // Save a finger: asks for the user's password (fprintd's rule), then
    // reports each scan with scanned(), and ends with finished().
    Q_INVOKABLE void enroll(const QString &finger);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void remove(const QString &finger);
    // A free finger name, for "Add a Fingerprint" (right index first).
    Q_INVOKABLE QString nextFinger() const;

Q_SIGNALS:
    void changed();
    void enrollingChanged();
    // The password was accepted and the reader is waiting for a finger.
    void started();
    // Each accepted scan: done of stages.
    void scanned(int done, int stages);
    // A scan that didn't take, in words to show ("Move your finger slightly").
    void retry(const QString &message);
    void finished(bool ok, const QString &message);

private Q_SLOTS:
    void onEnrollStatus(const QString &result, bool done);

private:
    void setEnrolling(bool on);
    void release();
    void whenDone(const QDBusPendingCall &call, std::function<void(bool, const QString &)> next);

    QString m_device;
    QString m_readerName;
    QStringList m_fingers;
    int m_stages = 0;
    int m_done = 0;
    bool m_enrolling = false;
    bool m_claimed = false;
};
