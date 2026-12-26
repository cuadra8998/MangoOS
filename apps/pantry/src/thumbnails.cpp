// SPDX-License-Identifier: GPL-3.0-or-later
#include "thumbnails.h"

#include <KFileItem>
#include <KIO/PreviewJob>
#include <QCoreApplication>
#include <QImage>
#include <QMutex>
#include <QPixmap>
#include <QPointer>
#include <QQuickTextureFactory>
#include <QUrl>

#include <memory>

namespace {
class ThumbnailResponse;

// What the preview job (GUI thread) and the response (QML's image thread)
// share. The job only reaches the response through here, and the response
// unhooks itself when QML deletes it: leaving a folder deletes its icons'
// pending responses, and a job finishing after that used to write into freed
// memory (Pantry crashed opening Network's Apple Devices and the like).
struct Shared {
    QRecursiveMutex lock;
    ThumbnailResponse *response = nullptr;
    QImage image;
    QPointer<KIO::PreviewJob> job;
    bool cancelled = false;
};

class ThumbnailResponse : public QQuickImageResponse
{
public:
    ThumbnailResponse(const QUrl &url, QSize size)
        : m_shared(std::make_shared<Shared>())
    {
        m_shared->response = this;
        // PreviewJob lives on the GUI thread.
        QMetaObject::invokeMethod(QCoreApplication::instance(), [shared = m_shared, url, size] {
            QMutexLocker locked(&shared->lock);
            if (shared->cancelled || !shared->response)
                return;
            const KFileItemList items{KFileItem(url)};
            auto *job = KIO::filePreview(items, size.isValid() ? size : QSize(256, 256));
            job->setScaleType(KIO::PreviewJob::ScaledAndCached);
            QObject::connect(job, &KIO::PreviewJob::gotPreview, job, [shared](const KFileItem &, const QPixmap &pixmap) {
                const QImage image = pixmap.toImage();
                QMutexLocker locked(&shared->lock);
                shared->image = image;
            });
            QObject::connect(job, &KJob::result, job, [shared] {
                QMutexLocker locked(&shared->lock);
                shared->job.clear();
                if (shared->response)
                    Q_EMIT shared->response->finished();
            });
            shared->job = job;
        });
    }

    ~ThumbnailResponse() override
    {
        QMutexLocker locked(&m_shared->lock);
        m_shared->response = nullptr;
        m_shared->cancelled = true;
        stopJob();
    }

    void cancel() override
    {
        QMutexLocker locked(&m_shared->lock);
        m_shared->cancelled = true;
        stopJob();
    }

    QQuickTextureFactory *textureFactory() const override
    {
        QMutexLocker locked(&m_shared->lock);
        return QQuickTextureFactory::textureFactoryForImage(m_shared->image);
    }

    QString errorString() const override
    {
        QMutexLocker locked(&m_shared->lock);
        return m_shared->image.isNull() ? QStringLiteral("no preview") : QString();
    }

private:
    // With the lock held: stop the job on its own (GUI) thread. Its result
    // still arrives, so a cancelled response still finishes.
    void stopJob()
    {
        if (QPointer<KIO::PreviewJob> job = m_shared->job)
            QMetaObject::invokeMethod(job, [job] { if (job) job->kill(KJob::EmitResult); }, Qt::QueuedConnection);
    }

    std::shared_ptr<Shared> m_shared;
};
}

QQuickImageResponse *ThumbnailProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    return new ThumbnailResponse(QUrl(id), requestedSize);
}
