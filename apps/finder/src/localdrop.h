// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop: MangoOS's AirDrop, on LocalSend (https://localsend.org).
//
// The LocalSend app (Flathub, kept up to date like any app) is the receiver:
// it runs hidden while you can be discovered and asks before saving anything.
// Pantry finds nearby LocalSend devices and sends to them itself, over
// LocalSend's open protocol (v2), as this computer's LocalSend identity.
#pragma once

#include <QDateTime>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QSettings>
#include <QSslConfiguration>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

class QNetworkAccessManager;
class QNetworkReply;
class QNetworkRequest;
class QUdpSocket;
class QFile;

class LocalDrop : public QObject
{
    Q_OBJECT
    // Nearby devices: {id, alias, model, type, state, progress, message}
    // state: "" | "waiting" | "sending" | "sent" | "declined" | "failed"
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // "off" (No One), "minutes" (Everyone for 10 Minutes), "everyone"
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)
    Q_PROPERTY(int minutesLeft READ minutesLeft NOTIFY modeChanged)
    // "ready", "missing", "installing", "failed"
    Q_PROPERTY(QString engine READ engine NOTIFY engineChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)

public:
    explicit LocalDrop(QSettings *settings, QObject *parent = nullptr);
    ~LocalDrop() override;

    QVariantList devices() const;
    QString mode() const { return m_mode; }
    int minutesLeft() const;
    QString engine() const { return m_engine; }
    bool scanning() const { return m_pendingScans > 0; }

    // At login: start or stop LocalSend to match the chosen visibility.
    void applyAtLogin();

    Q_INVOKABLE void setMode(const QString &mode);
    // While the LocalDrop pane is open: look for devices every few seconds.
    Q_INVOKABLE void setWatching(bool watching);
    Q_INVOKABLE void send(const QString &deviceId, const QVariantList &urls);
    Q_INVOKABLE void cancel(const QString &deviceId);
    Q_INVOKABLE void installEngine();

Q_SIGNALS:
    void devicesChanged();
    void modeChanged();
    void engineChanged();
    void scanningChanged();

private:
    struct Device {
        QString ip;
        int port = 53317;
        bool https = true;
        QString alias, model, type, fingerprint;
        QDateTime seen;
        QString state, message;
        double progress = 0;
        // the transfer
        QString session;
        QPointer<QNetworkReply> reply;
        QList<QPair<QString, QString>> queue;  // (fileId, path) left to upload
        QHash<QString, QString> tokens;
        qint64 total = 0, done = 0;
    };

    void loadIdentity();
    QJsonObject info(bool announce) const;
    void readMulticast();
    void announce();
    void scan();
    void found(const QString &ip, const QJsonObject &o);
    void prune();
    bool localSendInstalled() const;
    bool localSendRunning() const;
    void startLocalSend();
    void stopLocalSend();
    void prepareLocalSend();
    void expire();
    void uploadNext(const QString &id);
    void finish(const QString &id, const QString &state, const QString &message = {});
    QUrl api(const Device &d, const QString &path) const;
    bool trusted(const Device &d, QNetworkReply *reply) const;
    void emitDevices();
    QNetworkRequest request(const QUrl &url) const;

    QSettings *m_settings;
    QNetworkAccessManager *m_net;
    QUdpSocket *m_udp = nullptr;
    QTimer m_scanTimer, m_expiry, m_emitTimer;
    QHash<QString, Device> m_devices;
    QString m_mode, m_engine;
    QDateTime m_until;
    int m_pendingScans = 0;
    bool m_watching = false;
    // this computer's LocalSend identity
    QString m_alias, m_fingerprint, m_model = QStringLiteral("Linux"), m_type = QStringLiteral("desktop");
    int m_port = 53317;
    bool m_https = true;
    // LocalSend asks for a client certificate: this computer's LocalSend one.
    QSslConfiguration m_ssl;
};
