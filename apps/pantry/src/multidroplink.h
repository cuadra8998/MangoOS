// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop's link to MultiDrop (github.com/digitaldanis/multidrop), which
// MangoOS runs as a user service (mangoos-multidrop.service): it speaks
// AirDrop, Quick Share (Android, Samsung) and LocalSend. Its API is HTTP/JSON
// on a Unix socket, $XDG_RUNTIME_DIR/multidrop/multidropd.sock, with a
// server-sent event stream (/api/events) for offers, progress and jobs.
#pragma once
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QTimer>
#include <functional>

class QLocalSocket;

class MultiDropLink : public QObject
{
    Q_OBJECT
public:
    using Reply = std::function<void(int status, const QJsonDocument &body)>;
    explicit MultiDropLink(QObject *parent = nullptr);
    bool connected() const { return m_connected; }
    // One request; status 0 when the service can't be reached.
    void call(const QByteArray &method, const QString &path, const QJsonObject &body = {}, Reply reply = {});

Q_SIGNALS:
    void connectedChanged(bool connected);
    void event(const QJsonObject &item);

private:
    void probe();
    void openEvents();
    void readEvents();
    void setConnected(bool on);
    static QString socketPath();

    bool m_connected = false;
    qint64 m_seq = -1;
    QTimer m_retry;
    QLocalSocket *m_events = nullptr;
    QByteArray m_buffer;        // the event stream, still chunk-encoded
    QByteArray m_text;          // decoded, not yet a whole event
    bool m_headersDone = false;
};
