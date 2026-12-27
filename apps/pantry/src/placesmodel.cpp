// SPDX-License-Identifier: GPL-3.0-or-later
#include "placesmodel.h"

#include <QAction>
#include <QDir>
#include <QStorageInfo>
#include <QStandardPaths>
#include <Solid/Device>
#include <Solid/NetworkShare>
#include <Solid/OpticalDisc>
#include <Solid/StorageDrive>
#include <QIcon>

PlacesModel::PlacesModel(QObject *parent)
    : KFilePlacesModel(parent)
{
    for (auto signal : {&QAbstractItemModel::rowsInserted, &QAbstractItemModel::rowsRemoved})
        connect(this, signal, this, &PlacesModel::sidebarChanged);
    connect(this, &QAbstractItemModel::dataChanged, this, &PlacesModel::sidebarChanged);
    connect(this, &QAbstractItemModel::modelReset, this, &PlacesModel::sidebarChanged);
    // A drive only has a folder to open once it's mounted.
    connect(this, &KFilePlacesModel::setupDone, this, [this](const QModelIndex &i, bool success) {
        if (success)
            Q_EMIT volumeMounted(i.row(), url(i));
    });
    connect(this, &KFilePlacesModel::errorMessage, this, &PlacesModel::mountFailed);
}

// Which Pantry Settings > Sidebar switch an entry belongs to.
QString PlacesModel::category(const QModelIndex &i) const
{
    const QUrl u = url(i);
    if (u.scheme() == QLatin1String("recentdocuments")) return QStringLiteral("recents");
    if (u.scheme() == QLatin1String("remote") || u.scheme() == QLatin1String("network")) return QStringLiteral("network");
    // The system disk is MangoOS HD (macOS's Macintosh HD), whatever device backs "/".
    if (u.isLocalFile() && u.toLocalFile() == QLatin1String("/"))
        return QStringLiteral("harddisks");
    if (isDevice(i)) {
        // The system disk's own partitions (boot, the OSTree root) are part
        // of Macintosh HD; macOS doesn't list them separately.
        if (u.isLocalFile()) {
            const QString path = u.toLocalFile();
            // Except drives mounted under /var/mnt or /var/media: on an image-based
            // system /mnt and /media are /var/mnt and /var/media, where extra
            // drives go (fstab, Bazzite's automount).
            const bool userMount = path.startsWith(QLatin1String("/var/mnt/")) || path.startsWith(QLatin1String("/var/media/"));
            if (!userMount)
                for (const char *system : {"/boot", "/sysroot", "/etc", "/var", "/usr", "/efi"})
                    if (path == QLatin1String(system) || path.startsWith(QLatin1String(system) + QLatin1Char('/')))
                        return QStringLiteral("system");
        }
        Solid::Device device = deviceForIndex(i);
        if (device.is<Solid::OpticalDisc>()) return QStringLiteral("cds");
        if (device.is<Solid::NetworkShare>()) return QStringLiteral("servers");
        for (Solid::Device d = device; d.isValid(); d = d.parent()) {
            if (const auto *drive = d.as<Solid::StorageDrive>()) {
                // NVMe drives report "hotpluggable"; external means USB/FireWire or removable.
                const bool external = drive->isRemovable() || drive->bus() == Solid::StorageDrive::Usb
                    || drive->bus() == Solid::StorageDrive::Ieee1394;
                return external ? QStringLiteral("external") : QStringLiteral("harddisks");
            }
        }
        return QStringLiteral("harddisks");
    }
    if (u.isLocalFile()) {
        const QString path = u.toLocalFile();
        if (path == QLatin1String("/")) return QStringLiteral("harddisks");
        const QList<std::pair<QStandardPaths::StandardLocation, const char *>> folders{
            {QStandardPaths::HomeLocation, "home"}, {QStandardPaths::DesktopLocation, "desktop"},
            {QStandardPaths::DocumentsLocation, "documents"}, {QStandardPaths::DownloadLocation, "downloads"},
            {QStandardPaths::MusicLocation, "music"}, {QStandardPaths::PicturesLocation, "pictures"},
            {QStandardPaths::MoviesLocation, "movies"}};
        for (const auto &[location, id] : folders)
            if (path == QStandardPaths::writableLocation(location)) return QString::fromLatin1(id);
    }
    return QStringLiteral("other");
}

QVariantList PlacesModel::volumes() const
{
    // Disks and servers for the desktop (Pantry Settings > General).
    QVariantList list;
    for (int r = 0; r < rowCount(); ++r) {
        const QModelIndex i = index(r, 0);
        const QString kind = category(i);
        if (kind != QLatin1String("harddisks") && kind != QLatin1String("external") && kind != QLatin1String("cds")
            && kind != QLatin1String("servers"))
            continue;
        if (isDevice(i) && setupNeeded(i) && kind == QLatin1String("harddisks"))
            continue; // unmounted internal partitions
        const QUrl u = url(i);
        QString name = KFilePlacesModel::data(i, Qt::DisplayRole).toString();
        if (u.isLocalFile() && u.path() == QLatin1String("/")) name = tr("MangoOS HD");
        // "494 GB, 422 GB free", like macOS's desktop item info (decimal units).
        QString capacity;
        if (u.isLocalFile() && !setupNeeded(i)) {
            // On an image-based system "/" is a tiny read-only image; the
            // disk you use is the one holding your home.
            const QString path = u.toLocalFile() == QLatin1String("/") ? QDir::homePath() : u.toLocalFile();
            const QStorageInfo storage(path);
            const auto gb = [](qint64 bytes) {
                const double value = bytes / 1e9;
                return value >= 1000 ? QStringLiteral("%1 TB").arg(value / 1000, 0, 'f', value >= 10000 ? 0 : 1)
                                     : QStringLiteral("%1 GB").arg(value, 0, 'f', value >= 100 ? 0 : 1);
            };
            if (storage.isValid() && storage.bytesTotal() > 0)
                capacity = tr("%1, %2 free").arg(gb(storage.bytesTotal()), gb(storage.bytesAvailable()));
        }
        list << QVariantMap{{QStringLiteral("name"), name}, {QStringLiteral("url"), u}, {QStringLiteral("row"), r},
                            {QStringLiteral("capacity"), capacity},
                            {QStringLiteral("iconName"), data(i, IconRole2)}, {QStringLiteral("category"), kind},
                            {QStringLiteral("ejectable"), data(i, EjectableRole)},
                            {QStringLiteral("mounted"), !setupNeeded(i)}};
    }
    return list;
}

void PlacesModel::mount(int row)
{
    const QModelIndex i = index(row, 0);
    if (!i.isValid())
        return;
    if (setupNeeded(i))
        requestSetup(i);
    else
        Q_EMIT volumeMounted(row, url(i)); // already mounted: open it right away
}

QVariantList PlacesModel::sidebar() const
{
    QVariantList favorites, locations;
    for (int r = 0; r < rowCount(); ++r) {
        const QModelIndex i = index(r, 0);
        if (isHidden(i))
            continue;
        const QUrl u = url(i);
        // macOS keeps the Trash in the Dock; "Recent Locations" has no macOS twin.
        if (u.scheme() == QLatin1String("trash") || u.scheme() == QLatin1String("recentlyused"))
            continue;
        QString name = KFilePlacesModel::data(i, Qt::DisplayRole).toString();
        if (u.isLocalFile() && u.path() == QLatin1String("/"))
            name = tr("MangoOS HD");
        if (u.scheme() == QLatin1String("recentdocuments"))
            name = tr("Recents");
        if (name.isEmpty())
            name = u.fileName().isEmpty() ? u.toDisplayString() : u.fileName();
        const GroupType group = groupType(i);
        const bool favorite = group == PlacesType || group == RecentlySavedType;
        QVariantMap entry{{QStringLiteral("section"), favorite ? tr("Favorites") : tr("Locations")},
                          {QStringLiteral("name"), name}, {QStringLiteral("url"), u},
                          {QStringLiteral("iconName"), data(i, IconRole2)}, {QStringLiteral("row"), r},
                          {QStringLiteral("ejectable"), data(i, EjectableRole)},
                          {QStringLiteral("mountable"), isDevice(i) && setupNeeded(i)},
                          {QStringLiteral("category"), category(i)}};
        // Recents leads the Favorites, as on macOS.
        if (u.scheme() == QLatin1String("recentdocuments")) favorites.prepend(entry);
        else (favorite ? favorites : locations).append(entry);
    }
    // macOS's colour tags, each listing every file with that tag.
    QVariantList tags;
    for (const char *tag : {"Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"}) {
        const QString name = QString::fromLatin1(tag);
        tags << QVariantMap{{QStringLiteral("section"), tr("Tags")}, {QStringLiteral("name"), name},
                            {QStringLiteral("url"), QUrl(QStringLiteral("tags:/") + name)}, {QStringLiteral("iconName"), QString()},
                            {QStringLiteral("tag"), name}, {QStringLiteral("row"), -1},
                            {QStringLiteral("ejectable"), false}, {QStringLiteral("mountable"), false},
                            {QStringLiteral("category"), QStringLiteral("tags")}};
    }
    return favorites + locations + tags;
}

QHash<int, QByteArray> PlacesModel::roleNames() const
{
    return {{NameRole, "name"}, {UrlRole2, "url"}, {IconRole2, "iconName"}, {SectionRole, "section"},
            {EjectableRole, "ejectable"}, {IsTrashRole, "isTrash"}, {HiddenRole, "hidden"}};
}

QVariant PlacesModel::data(const QModelIndex &index, int role) const
{
    switch (role) {
    case NameRole: return KFilePlacesModel::data(index, Qt::DisplayRole);
    case UrlRole2: return url(index);
    case IconRole2: {
        const QIcon icon = KFilePlacesModel::data(index, Qt::DecorationRole).value<QIcon>();
        return icon.name();
    }
    case SectionRole: {
        // macOS: Favorites, then Locations (devices and network).
        const GroupType group = groupType(index);
        if (group == PlacesType || group == RecentlySavedType || group == SearchForType)
            return tr("Favorites");
        if (group == TagsType)
            return tr("Tags");
        return tr("Locations");
    }
    case EjectableRole: return isDevice(index) && url(index).isLocalFile() && url(index).path() != QLatin1String("/");
    case IsTrashRole: return url(index).scheme() == QLatin1String("trash");
    }
    return KFilePlacesModel::data(index, role);
}

void PlacesModel::eject(int row)
{
    // The *ActionForIndex() actions are only labels for a menu; nothing is
    // connected to them. The request functions do the work.
    const QModelIndex i = index(row, 0);
    if (ejectActionForIndex(i))
        requestEject(i);       // removable media: unmount and power off
    else if (teardownActionForIndex(i))
        requestTeardown(i);    // other drives: unmount
}
