// SPDX-License-Identifier: GPL-3.0-or-later
// image://thumb/<url>: KIO's previews (images, videos, PDFs, documents).
#pragma once
#include <QQuickAsyncImageProvider>

class ThumbnailProvider : public QQuickAsyncImageProvider
{
public:
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;
};
