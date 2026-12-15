// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop's small HTTP/1.1 server: enough for LocalSend's protocol (JSON
// requests, file uploads streamed to disk, answers that wait for the user)
// and the web share page. HTTPS (LocalSend's port) or plain HTTP (web share).
#pragma once

#include <QHash>
#include <QHostAddress>
#include <QObject>
#include <QPointer>
#include <QSslCertificate>
#include <QSslConfiguration>
#include <QUrlQuery>
#include <functional>

class QTcpServer;
class QTcpSocket;
class QIODevice;
class LdConnection;

struct LdRequest {
    QString method, path;
    QUrlQuery query;
    QHash<QByteArray, QByteArray> headers;  // lower-case names
    QByteArray body;                         // unless streamed to a sink
    QHostAddress peer;
    QSslCertificate peerCertificate;         // the client's, when it showed one
};

// One answer, possibly later (prepare-upload waits for Accept/Decline).
class LdReply
{
public:
    LdReply() = default;
    explicit LdReply(LdConnection *c);
    bool isOpen() const;
    void send(int status, const QByteArray &body = {}, const QByteArray &type = "application/json");
    // Streams a file as the body (downloads).
    void sendFile(const QString &path, const QByteArray &type, const QByteArray &disposition = {});
private:
    QPointer<QObject> m_conn;  // an LdConnection
    LdConnection *conn() const;
};

class LdHttpServer : public QObject
{
    Q_OBJECT
public:
    // Before the body: return a device to stream it into (an upload), or
    // nullptr to have it collected in LdRequest::body. The device is closed
    // (not deleted) when the body has been read.
    std::function<QIODevice *(const LdRequest &)> bodySink;
    // The request, complete: answer through the reply, now or later.
    std::function<void(const LdRequest &, LdReply)> handler;
    // A streamed body ended early (the sender went away).
    std::function<void(QIODevice *)> sinkAborted;

    explicit LdHttpServer(QObject *parent = nullptr);
    ~LdHttpServer() override;
    // TLS with this configuration, or plain HTTP when it's null.
    bool listen(quint16 port, const QSslConfiguration *tls);
    void close();
    bool isListening() const;
    QString errorString() const;

private:
    QTcpServer *m_server = nullptr;
};
