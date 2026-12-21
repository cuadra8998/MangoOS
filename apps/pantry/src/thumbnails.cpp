// SPDX-License-Identifier: GPL-3.0-or-later
#include "thumbnails.h"

#include <KFileItem>
#include <KIO/PreviewJob>
#include <QImage>
#include <QQuickTextureFactory>
#include <QUrl>
#include <QCoreApplication>
#include <QPixmap>

namespace {
class ThumbnailResponse : public QQuickImageResponse
{
public:
    ThumbnailResponse(const QUrl &url, QSize size)
    {
        // PreviewJob lives on the GUI thread.
        QMetaObject::invokeMethod(QCoreApplication::instance(), [this, url, size] {
            const KFileItemList items{KFileItem(url)};
            auto *job = KIO::filePreview(items, size.isValid() ? size : QSize(256, 256));
            job->setScaleType(KIO::PreviewJob::ScaledAndCached);
            QObject::connect(job, &KIO::PreviewJob::gotPreview, job, [this](const KFileItem &, const QPixmap &pixmap) {
                m_image = pixmap.toImage();
            });
            QObject::connect(job, &KJob::result, job, [this] { Q_EMIT finished(); });
        });
    }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? QStringLiteral("no preview") : QString(); }

private:
    QImage m_image;
};
}

QQuickImageResponse *ThumbnailProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    return new ThumbnailResponse(QUrl(id), requestedSize);
}
