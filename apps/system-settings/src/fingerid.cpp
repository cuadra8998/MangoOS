// SPDX-License-Identifier: GPL-3.0-or-later
#include "fingerid.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <KLocalizedString>

static const QString Service = QStringLiteral("net.reactivated.Fprint");
static const QString DeviceIface = QStringLiteral("net.reactivated.Fprint.Device");

static QDBusMessage message(const QString &path, const QString &method, const QVariantList &args = {})
{
    auto msg = QDBusMessage::createMethodCall(Service, path, DeviceIface, method);
    msg.setArguments(args);
    return msg;
}
// The password prompt waits for the person, so calls that may ask get time.
static QDBusPendingCall callAsync(const QString &path, const QString &method, const QVariantList &args = {})
{
    return QDBusConnection::systemBus().asyncCall(message(path, method, args), 10 * 60 * 1000);
}
static QVariant deviceProperty(const QString &path, const QString &name)
{
    auto msg = QDBusMessage::createMethodCall(Service, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    msg.setArguments({DeviceIface, name});
    const QDBusReply<QDBusVariant> reply = QDBusConnection::systemBus().call(msg);
    return reply.isValid() ? reply.value().variant() : QVariant();
}

FingerId::FingerId(QObject *parent)
    : QObject(parent)
{
    refresh();
}

void FingerId::refresh()
{
    QDBusInterface manager(Service, QStringLiteral("/net/reactivated/Fprint/Manager"),
                           QStringLiteral("net.reactivated.Fprint.Manager"), QDBusConnection::systemBus());
    const QDBusReply<QDBusObjectPath> reply = manager.call(QStringLiteral("GetDefaultDevice"));
    const QString path = reply.isValid() ? reply.value().path() : QString();
    if (path != m_device) {
        if (!m_device.isEmpty())
            QDBusConnection::systemBus().disconnect(Service, m_device, DeviceIface, QStringLiteral("EnrollStatus"),
                                                    this, SLOT(onEnrollStatus(QString, bool)));
        m_device = path;
        if (!m_device.isEmpty())
            QDBusConnection::systemBus().connect(Service, m_device, DeviceIface, QStringLiteral("EnrollStatus"),
                                                 this, SLOT(onEnrollStatus(QString, bool)));
    }
    m_fingers.clear();
    m_readerName.clear();
    m_stages = 0;
    if (!m_device.isEmpty()) {
        m_readerName = deviceProperty(m_device, QStringLiteral("name")).toString();
        m_stages = deviceProperty(m_device, QStringLiteral("num-enroll-stages")).toInt();
        // An empty name means the person running this.
        const QDBusReply<QStringList> list = QDBusConnection::systemBus().call(message(m_device, QStringLiteral("ListEnrolledFingers"), {QString()}));
        if (list.isValid())
            m_fingers = list.value();
    }
    Q_EMIT changed();
}

QString FingerId::nextFinger() const
{
    static const QStringList order = {
        QStringLiteral("right-index-finger"), QStringLiteral("left-index-finger"),
        QStringLiteral("right-thumb"), QStringLiteral("left-thumb"),
        QStringLiteral("right-middle-finger"), QStringLiteral("left-middle-finger"),
        QStringLiteral("right-ring-finger"), QStringLiteral("left-ring-finger"),
        QStringLiteral("right-little-finger"), QStringLiteral("left-little-finger"),
    };
    for (const QString &f : order)
        if (!m_fingers.contains(f))
            return f;
    return {};
}

void FingerId::whenDone(const QDBusPendingCall &call, std::function<void(bool, const QString &)> next)
{
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, next] {
        const QDBusPendingReply<> reply = *watcher;
        next(!reply.isError(), reply.isError() ? reply.error().name() : QString());
        watcher->deleteLater();
    });
}

void FingerId::setEnrolling(bool on)
{
    if (m_enrolling == on)
        return;
    m_enrolling = on;
    Q_EMIT enrollingChanged();
}

void FingerId::release()
{
    if (!m_claimed)
        return;
    m_claimed = false;
    callAsync(m_device, QStringLiteral("Release"));
}

void FingerId::enroll(const QString &finger)
{
    if (m_device.isEmpty() || m_enrolling)
        return;
    setEnrolling(true);
    m_done = 0;
    // Claiming asks for the password (polkit); then the scans begin.
    whenDone(callAsync(m_device, QStringLiteral("Claim"), {QString()}), [this, finger](bool ok, const QString &error) {
        if (!ok) {
            setEnrolling(false);
            const bool cancelled = error.contains(QLatin1String("PermissionDenied")) || error.contains(QLatin1String("NotAuthorized"));
            Q_EMIT finished(false, cancelled ? QString() : i18n("The fingerprint reader is busy. Try again in a moment."));
            return;
        }
        m_claimed = true;
        whenDone(callAsync(m_device, QStringLiteral("EnrollStart"), {finger}), [this](bool ok2, const QString &) {
            if (!ok2) {
                release();
                setEnrolling(false);
                Q_EMIT finished(false, i18n("Couldn't start reading your finger."));
                return;
            }
            Q_EMIT started();
        });
    });
}

void FingerId::onEnrollStatus(const QString &result, bool done)
{
    if (!m_enrolling)
        return;
    if (result == QLatin1String("enroll-stage-passed")) {
        Q_EMIT scanned(++m_done, m_stages);
    } else if (result == QLatin1String("enroll-retry-scan")) {
        Q_EMIT retry(i18n("Lift and rest your finger on the reader again."));
    } else if (result == QLatin1String("enroll-swipe-too-short")) {
        Q_EMIT retry(i18n("Too quick. Rest your finger a little longer."));
    } else if (result == QLatin1String("enroll-finger-not-centered")) {
        Q_EMIT retry(i18n("Centre your finger on the reader."));
    } else if (result == QLatin1String("enroll-remove-and-retry")) {
        Q_EMIT retry(i18n("Lift your finger, then rest it on the reader again."));
    } else if (result == QLatin1String("enroll-duplicate")) {
        Q_EMIT retry(i18n("This finger is already saved."));
    }
    if (!done)
        return;
    callAsync(m_device, QStringLiteral("EnrollStop"));
    release();
    setEnrolling(false);
    if (result == QLatin1String("enroll-completed")) {
        Q_EMIT scanned(m_stages, m_stages);
        refresh();
        Q_EMIT finished(true, QString());
    } else {
        Q_EMIT finished(false, result == QLatin1String("enroll-data-full") ? i18n("The reader has no room for another fingerprint.")
                             : result == QLatin1String("enroll-duplicate") ? i18n("This finger is already saved.")
                             : result == QLatin1String("enroll-disconnected") ? i18n("The fingerprint reader was disconnected.")
                                                                             : i18n("Your fingerprint couldn't be saved. Try again."));
        refresh();
    }
}

void FingerId::cancel()
{
    if (!m_enrolling)
        return;
    if (m_claimed)
        callAsync(m_device, QStringLiteral("EnrollStop"));
    release();
    setEnrolling(false);
}

void FingerId::remove(const QString &finger)
{
    if (m_device.isEmpty())
        return;
    whenDone(callAsync(m_device, QStringLiteral("Claim"), {QString()}), [this, finger](bool ok, const QString &) {
        if (!ok)
            return;
        whenDone(callAsync(m_device, QStringLiteral("DeleteEnrolledFinger"), {finger}), [this](bool, const QString &) {
            callAsync(m_device, QStringLiteral("Release"));
            refresh();
        });
    });
}
