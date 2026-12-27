// SPDX-License-Identifier: GPL-3.0-or-later
#include "foldermodel.h"

#include <KDirLister>
#include <KDirModel>
#include <KFileItem>
#include <KFormat>
#include <KIO/Job>
#include <QDir>
#include <QLocale>
#include <QMimeDatabase>
#include <QFile>
#include <sys/xattr.h>

FolderModel::FolderModel(QObject *parent)
    : KDirSortFilterProxyModel(parent)
    , m_dirModel(new KDirModel(this))
{
    setSourceModel(m_dirModel);
    setSortFoldersFirst(false);
    setDynamicSortFilter(true);
    setFilterCaseSensitivity(Qt::CaseInsensitive);
    setFilterKeyColumn(KDirModel::Name);
    setSortCaseSensitivity(Qt::CaseInsensitive);
    auto *lister = m_dirModel->dirLister();
    lister->setAutoErrorHandlingEnabled(false);
    connect(lister, &KCoreDirLister::started, this, [this] { m_loading = true; Q_EMIT loadingChanged(); });
    connect(lister, qOverload<>(&KCoreDirLister::completed), this, [this] { m_loading = false; Q_EMIT loadingChanged(); });
    connect(lister, &KCoreDirLister::jobError, this, [this](KIO::Job *job) { Q_EMIT error(job->errorString()); });
    connect(this, &QAbstractItemModel::rowsInserted, this, &FolderModel::countChanged);
    connect(this, &QAbstractItemModel::rowsRemoved, this, &FolderModel::countChanged);
    connect(this, &QAbstractItemModel::modelReset, this, &FolderModel::countChanged);
    applySort();
}

QHash<int, QByteArray> FolderModel::roleNames() const
{
    return {
        {NameRole, "name"}, {UrlRole, "url"}, {IconRole, "iconName"}, {IsDirRole, "isDir"},
        {SizeRole, "size"}, {SizeTextRole, "sizeText"}, {ModifiedRole, "modified"},
        {ModifiedTextRole, "modifiedText"}, {KindRole, "kind"}, {MimeRole, "mimeType"},
        {IsImageRole, "isImage"}, {IsHiddenRole, "isHidden"}, {TagsRole, "tags"}, {FileNameRole, "fileName"}, {ItemInfoRole, "itemInfo"}, {GlyphRole, "glyph"},
    };
}

static QString pantryDate(const QDateTime &date)
{
    if (!date.isValid())
        return QStringLiteral("--");
    const QDate today = QDate::currentDate();
    const QString time = QLocale().toString(date.time(), QLocale::ShortFormat);
    if (date.date() == today)
        return FolderModel::tr("Today at %1").arg(time);
    if (date.date() == today.addDays(-1))
        return FolderModel::tr("Yesterday at %1").arg(time);
    return QLocale().toString(date.date(), QStringLiteral("MMM d, yyyy")) + FolderModel::tr(" at ") + time;
}

QVariant FolderModel::data(const QModelIndex &index, int role) const
{
    if (role < NameRole)
        return KDirSortFilterProxyModel::data(index, role);
    const KFileItem item = m_dirModel->itemForIndex(mapToSource(index));
    if (item.isNull())
        return {};
    switch (role) {
    case FileNameRole: return item.text();
    case ItemInfoRole: {
        // Icon view's item info under folders: "2 items", like macOS.
        if (!item.isDir() || !item.isLocalFile()) return QString();
        const int n = QDir(item.localPath()).entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size();
        return n == 0 ? tr("No items") : n == 1 ? tr("1 item") : tr("%1 items").arg(n);
    }
    case NameRole: {
        // "Show all filename extensions" off: hide known extensions, like macOS.
        const QString name = item.text();
        if (m_showExtensions || item.isDir() || name.startsWith(QLatin1Char('.')))
            return name;
        const QString suffix = QMimeDatabase().suffixForFileName(name);
        return suffix.isEmpty() ? name : name.left(name.size() - suffix.size() - 1);
    }
    case UrlRole:
        // In a tag folder, items are links: act on the real files.
        // (also Macintosh HD's Applications, Library, System and Users).
        if (item.isLink() && item.localPath().contains(QLatin1String("/mangoos/")))
            return QUrl::fromLocalFile(item.linkDest());
        return item.url();
    case IconRole:
        if (item.isLink() && item.localPath().contains(QLatin1String("/mangoos/Macintosh HD/")))
            return item.text() == QLatin1String("Library") ? QStringLiteral("folder-library") : QStringLiteral("folder");
        return item.iconName();
    case GlyphRole:
        // macOS's engraved symbols on its special folders.
        if (item.isLink() && item.localPath().contains(QLatin1String("/mangoos/Macintosh HD/"))) {
            const QString name = item.text();
            if (name == QLatin1String("Applications")) return QStringLiteral("view-app-grid-symbolic");
            if (name == QLatin1String("System")) return QStringLiteral("preferences-system-symbolic");
            if (name == QLatin1String("Users")) return QStringLiteral("system-users-symbolic");
        }
        return QString();
    case IsDirRole: return item.isDir();
    case SizeRole: return item.isDir() ? -1 : qint64(item.size());
    case SizeTextRole: {
        if (item.isDir()) return QStringLiteral("--");
        // Pantry's units: decimal, "Zero bytes", "45 KB", "1.2 MB".
        const double size = item.size();
        if (size == 0) return tr("Zero bytes");
        if (size < 1000) return tr("%1 bytes").arg(qint64(size));
        static const char *units[] = {"KB", "MB", "GB", "TB"};
        double value = size / 1000;
        int unit = 0;
        while (value >= 1000 && unit < 3) { value /= 1000; ++unit; }
        return QLocale().toString(value, 'f', value < 10 && unit > 0 ? 1 : 0) + QLatin1Char(' ') + QLatin1String(units[unit]);
    }
    case ModifiedRole: return item.time(KFileItem::ModificationTime);
    case ModifiedTextRole: return pantryDate(item.time(KFileItem::ModificationTime));
    case KindRole: {
        if (item.isDir()) return tr("Folder");
        // Finder's names where Linux's differ (its "Raw CD image" is an ISO).
        const QString mime = item.mimetype();
        if (mime == QLatin1String("application/vnd.efi.iso") || mime == QLatin1String("application/x-cd-image")
            || mime == QLatin1String("application/x-iso9660-image"))
            return tr("ISO Disk Image");
        return item.mimeComment();
    }
    case MimeRole: return item.mimetype();
    case IsImageRole: return item.mimetype().startsWith(QLatin1String("image/"));
    case IsHiddenRole: return item.isHidden();
    case TagsRole: {
        if (!item.isLocalFile()) return QStringList();
        char buffer[2048];
        const QByteArray path = QFile::encodeName(item.localPath());
        const ssize_t size = getxattr(path.constData(), "user.xdg.tags", buffer, sizeof(buffer));
        return size > 0 ? QString::fromUtf8(buffer, size).split(QLatin1Char(','), Qt::SkipEmptyParts) : QStringList();
    }
    }
    return {};
}

void FolderModel::setUrl(const QUrl &url)
{
    if (url == m_url)
        return;
    m_url = url;
    m_dirModel->openUrl(url);
    Q_EMIT urlChanged();
}

QString FolderModel::title() const
{
    if (m_url.isLocalFile() && m_url.path() == QDir::homePath())
        return QDir::home().dirName();
    if (m_url.scheme() == QLatin1String("trash"))
        return tr("Trash");
    const QString name = m_url.fileName();
    return name.isEmpty() ? (m_url.isLocalFile() ? tr("MangoOS HD") : m_url.toDisplayString()) : name;
}

void FolderModel::setSortKey(const QString &key)
{
    if (key == m_sortKey)
        return;
    m_sortKey = key;
    applySort();
    Q_EMIT sortChanged();
}

void FolderModel::setDescending(bool descending)
{
    if (descending == this->descending())
        return;
    sort(sortColumn(), descending ? Qt::DescendingOrder : Qt::AscendingOrder);
    Q_EMIT sortChanged();
}

void FolderModel::applySort()
{
    int column = KDirModel::Name;
    if (m_sortKey == QLatin1String("modified")) column = KDirModel::ModifiedTime;
    else if (m_sortKey == QLatin1String("size")) column = KDirModel::Size;
    else if (m_sortKey == QLatin1String("kind")) column = KDirModel::Type;
    sort(column, sortOrder());
}

void FolderModel::setShowHidden(bool show)
{
    if (show == m_showHidden)
        return;
    m_showHidden = show;
    invalidateFilter();
    Q_EMIT showHiddenChanged();
}

bool FolderModel::filterAcceptsRow(int row, const QModelIndex &parent) const
{
    if (!m_showHidden) {
        const KFileItem item = m_dirModel->itemForIndex(m_dirModel->index(row, 0, parent));
        if (item.isHidden())
            return false;
    }
    // Search: the name filter (filterFixedString) on the Name column.
    return KDirSortFilterProxyModel::filterAcceptsRow(row, parent);
}

QVariantMap FolderModel::get(int row) const
{
    QVariantMap map;
    const QModelIndex i = index(row, 0);
    const auto roles = roleNames();
    for (auto it = roles.cbegin(); it != roles.cend(); ++it)
        map.insert(QString::fromLatin1(it.value()), data(i, it.key()));
    return map;
}

int FolderModel::rowForName(const QString &name) const
{
    for (int r = 0; r < rowCount(); ++r)
        if (data(index(r, 0), NameRole).toString() == name)
            return r;
    return -1;
}

void FolderModel::refresh()
{
    m_dirModel->dirLister()->updateDirectory(m_url);
}

QVariantMap FolderModel::selfItem() const
{
    const KFileItem root = m_dirModel->dirLister()->rootItem();
    return {{QStringLiteral("name"), title()}, {QStringLiteral("fileName"), m_url.fileName()}, {QStringLiteral("url"), m_url},
            {QStringLiteral("iconName"), root.isNull() ? QStringLiteral("folder") : root.iconName()},
            {QStringLiteral("isDir"), true}, {QStringLiteral("kind"), tr("Folder")},
            {QStringLiteral("sizeText"), QStringLiteral("--")}, {QStringLiteral("mimeType"), QStringLiteral("inode/directory")},
            {QStringLiteral("modifiedText"), pantryDate(root.isNull() ? QDateTime() : root.time(KFileItem::ModificationTime))}};
}
