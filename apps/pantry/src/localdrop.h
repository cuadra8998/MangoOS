// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop: MangoOS's AirDrop. It speaks LocalSend's open protocol (v2,
// https://github.com/localsend/protocol) itself, so it works with LocalSend
// on phones and other computers, with no LocalSend app on this one.
//
// Pantry is the whole of it: it finds nearby devices (multicast and a scan),
// sends files, folders and text, and receives them: a request shows as a
// popup over the sender's bubble in the LocalDrop pane (Accept / Decline),
// and accepted files stream into Downloads. Also LocalSend's other features:
// a PIN, saving without asking (favourites or everyone), favourites, adding
// a device by its address, a received-items history and sharing by a web link.
//
// When MangoOS's MultiDrop service runs (multidroplink.h), LocalDrop uses it
// instead of its own engine: the same pane then also finds iPhones (AirDrop)
// and Android and Samsung phones (Quick Share), and sends and receives
// through it ("engine" is then "multidrop"). Without it, LocalDrop speaks
// LocalSend by itself, as before.
#pragma once

#include <QDateTime>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QSettings>
#include <QSslConfiguration>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

#include "ldhttp.h"
#include "multidroplink.h"

class QNetworkAccessManager;
class QNetworkReply;
class QNetworkRequest;
class QUdpSocket;
class QFile;

class LocalDrop : public QObject
{
    Q_OBJECT
    // Nearby devices: {id, alias, model, type, favorite, state, progress, message}
    // state: "" | "waiting" | "sending" | "sent" | "declined" | "failed" | "pin" | "received"
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // Who can discover this computer: "off" (No One), "minutes" (Everyone for 10 Minutes), "everyone"
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)
    Q_PROPERTY(int minutesLeft READ minutesLeft NOTIFY modeChanged)
    // "ready"; "busy" when another program (the LocalSend app) holds LocalDrop's port;
    // "multidrop" when the MultiDrop service does the work
    Q_PROPERTY(QString engine READ engine NOTIFY engineChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    // AirDrop, through MultiDrop and Owly: {state: "off"|"starting"|"on"|"stopping",
    // ready (this computer can do it), installed (Owly is), say (what's in the way), error}
    Q_PROPERTY(QVariantMap airdrop READ airdrop NOTIFY airdropChanged)
    // What's coming in: {state: "asking"|"receiving"|"done"|"failed"|"cancelled", deviceId, alias,
    // model, count, size, names, text, progress, folder, path}; empty when nothing is.
    Q_PROPERTY(QVariantMap incoming READ incoming NOTIFY incomingChanged)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    Q_PROPERTY(QVariantList favorites READ favorites NOTIFY favoritesChanged)
    // Settings, as LocalSend's
    Q_PROPERTY(QString name READ name NOTIFY settingsChanged)
    Q_PROPERTY(QUrl destination READ destination NOTIFY settingsChanged)
    Q_PROPERTY(QString quickSave READ quickSave NOTIFY settingsChanged)  // "off", "favorites", "everyone"
    Q_PROPERTY(bool requirePin READ requirePin NOTIFY settingsChanged)
    Q_PROPERTY(QString pin READ pin NOTIFY settingsChanged)
    Q_PROPERTY(bool saveHistory READ saveHistory NOTIFY settingsChanged)
    Q_PROPERTY(QString fingerprint READ fingerprint CONSTANT)
    // Share via Link: the address browsers open, and what it offers
    Q_PROPERTY(QString shareLink READ shareLink NOTIFY shareChanged)
    Q_PROPERTY(QVariantList shareItems READ shareItems NOTIFY shareChanged)

public:
    explicit LocalDrop(QSettings *settings, QObject *parent = nullptr);
    ~LocalDrop() override;

    QVariantList devices() const;
    QString mode() const { return m_mode; }
    int minutesLeft() const;
    QString engine() const { return m_engine; }
    bool scanning() const { return m_pendingScans > 0; }
    QVariantMap airdrop() const { return m_airdrop; }
    QVariantMap incoming() const;
    QVariantList history() const { return m_history; }
    QVariantList favorites() const { return m_favorites; }
    QString name() const;
    QUrl destination() const;
    QString quickSave() const;
    bool requirePin() const;
    QString pin() const;
    bool saveHistory() const;
    QString fingerprint() const { return m_fingerprint; }
    QString shareLink() const { return m_shareLink; }
    QVariantList shareItems() const;

    // At login (Pantry's start): listen when discoverable.
    void start();

    Q_INVOKABLE void setMode(const QString &mode);
    // While the LocalDrop pane is open: look for devices every few seconds.
    Q_INVOKABLE void setWatching(bool watching);
    Q_INVOKABLE void send(const QString &deviceId, const QVariantList &urls);
    Q_INVOKABLE void sendText(const QString &deviceId, const QString &text);
    Q_INVOKABLE void sendPin(const QString &deviceId, const QString &pin);
    Q_INVOKABLE void cancel(const QString &deviceId);
    // The request being asked about
    Q_INVOKABLE void accept();
    Q_INVOKABLE void decline();
    Q_INVOKABLE void cancelIncoming();
    Q_INVOKABLE void dismissIncoming();
    Q_INVOKABLE void copyText(const QString &text);
    // Favourites and devices by address
    Q_INVOKABLE void toggleFavorite(const QString &deviceId);
    Q_INVOKABLE void removeFavorite(const QString &fingerprint);
    Q_INVOKABLE void addDevice(const QString &address);
    // Settings
    Q_INVOKABLE void setName(const QString &name);
    Q_INVOKABLE void setDestination(const QUrl &folder);
    Q_INVOKABLE void setQuickSave(const QString &who);
    Q_INVOKABLE void setRequirePin(bool on, const QString &pin);
    Q_INVOKABLE void setSaveHistory(bool on);
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE void removeHistory(int index);
    // Share via Link
    Q_INVOKABLE QString startShare(const QVariantList &urls);
    Q_INVOKABLE void stopShare();
    // Another program on LocalDrop's port (the LocalSend app): close it and take over.
    Q_INVOKABLE void takeOver();

Q_SIGNALS:
    void devicesChanged();
    void modeChanged();
    void engineChanged();
    void scanningChanged();
    void airdropChanged();
    void incomingChanged();
    void historyChanged();
    void favoritesChanged();
    void settingsChanged();
    void shareChanged();
    // Bring the LocalDrop pane forward (a request came in).
    void showRequested();
    void addDeviceResult(bool ok, const QString &message);

private:
    struct Outgoing {
        QString path;       // a file, or
        QByteArray data;    // text
    };
    struct Device {
        QString ip;
        int port = 53317;
        bool https = true;
        QString alias, model, type, fingerprint;
        QDateTime seen;
        QString state, message;
        double progress = 0;
        // sending
        QString session;
        QPointer<QNetworkReply> reply;
        QList<QPair<QString, Outgoing>> queue;
        QHash<QString, QString> tokens;
        qint64 total = 0, done = 0;
        // kept to try again with a PIN
        QJsonObject pendingFiles;
        QHash<QString, Outgoing> pendingData;
        // through MultiDrop: where to send, the running job, the protocol
        QJsonObject mdTarget;
        QString mdJob, protocol;
        QStringList mdSendPaths;    // kept to try again with a PIN
        QString mdSendText;
        QHash<QString, qint64> mdDone;
    };
    struct InFile {
        QString id, name, type, token, target, part;
        qint64 size = 0;
        QString preview;
        QPointer<QFile> file;
        bool done = false;
    };
    struct Incoming {
        QString state, session, deviceId, alias, model, fingerprint, text, error, folder;
        QHash<QString, InFile> files;
        QStringList order;
        qint64 size = 0;
        double progress = 0;
        LdReply answer;     // prepare-upload, held until Accept / Decline
        bool isText = false;
        // through MultiDrop: the offer's id, and bytes received per file
        QString mdOffer;
        QHash<QString, qint64> mdDone;
        QStringList mdPaths;
    };

    // MultiDrop
    bool viaMultiDrop() const { return m_md && m_md->connected(); }
    void multiDropConnected(bool on);
    void multiDropRefresh();
    void multiDropSend(const QString &id, const QJsonObject &what);
    void multiDropEvent(const QJsonObject &item);
    QString multiDropDevice(const QString &job) const;
    QString multiDropDeviceByName(const QString &name) const;
    void writeMultiDropConfig();
    bool wifiOrAirDrop() const;
    void multiDropAirDrop();        // AirDrop on or off, as the discoverable setting says
    QVariantMap m_airdrop;
    MultiDropLink *m_md = nullptr;
    QString m_mdDownloads;
    bool m_mdWaited = false;

    void loadIdentity();
    QString dataDir() const;
    QJsonObject info(bool announce) const;
    void openSockets();
    void readMulticast();
    void announce();
    void scan();
    void probe(const QString &ip, int port, bool favorite);
    void found(const QString &ip, const QJsonObject &o);
    void prune();
    void listen();
    void stopListening();
    void expire();
    void prepare(const QString &id, const QJsonObject &files, const QHash<QString, Outgoing> &data, const QString &pin);
    void uploadNext(const QString &id);
    void finish(const QString &id, const QString &state, const QString &message = {});
    QUrl api(const Device &d, const QString &path) const;
    bool trusted(const Device &d, QNetworkReply *reply) const;
    void emitDevices();
    QNetworkRequest request(const QUrl &url) const;
    bool isFavorite(const QString &fingerprint) const;
    void saveFavorites();
    // the receiver
    void handle(const LdRequest &req, LdReply reply);
    QIODevice *sink(const LdRequest &req);
    void prepareUpload(const LdRequest &req, LdReply reply);
    void startReceiving();
    void checkReceived();
    void endIncoming(const QString &state, const QString &error = {});
    void addHistory(const QVariantMap &entry);
    void saveHistoryFile();
    void handleShare(const LdRequest &req, LdReply reply);

    QSettings *m_settings;
    QNetworkAccessManager *m_net;
    QUdpSocket *m_udp = nullptr;
    LdHttpServer m_server, m_web;
    QTimer m_scanTimer, m_expiry, m_emitTimer, m_progressTimer, m_announceTimer;
    QHash<QString, Device> m_devices;
    QString m_mode, m_engine = QStringLiteral("ready");
    QDateTime m_until;
    int m_pendingScans = 0;
    bool m_watching = false, m_started = false, m_tookOver = false;
    Incoming m_in;
    QVariantList m_history, m_favorites;
    // Share via Link
    QString m_shareToken, m_shareLink;
    QList<QPair<QString, QString>> m_shareFiles;  // (name shown, path)
    // this computer's identity
    QString m_fingerprint, m_model = QStringLiteral("MangoOS"), m_type = QStringLiteral("desktop");
    QSslConfiguration m_ssl;
};
