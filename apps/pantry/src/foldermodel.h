// SPDX-License-Identifier: GPL-3.0-or-later
// One folder's contents for QML: KIO's directory model, sorted the Pantry
// way (folders mixed in by name unless "keep folders on top").
#pragma once
#include <KDirSortFilterProxyModel>
#include <QUrl>

class KDirModel;

class FolderModel : public KDirSortFilterProxyModel
{
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url WRITE setUrl NOTIFY urlChanged)
    Q_PROPERTY(QString title READ title NOTIFY urlChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool descending READ descending WRITE setDescending NOTIFY sortChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    // Pantry Settings > Advanced.
    Q_PROPERTY(bool showExtensions MEMBER m_showExtensions WRITE setShowExtensions NOTIFY sortChanged)
    Q_PROPERTY(bool foldersFirst READ foldersFirst WRITE setFoldersFirst NOTIFY sortChanged)
public:
    enum Roles {
        NameRole = Qt::UserRole + 100, UrlRole, IconRole, IsDirRole, SizeRole, SizeTextRole,
        ModifiedRole, ModifiedTextRole, KindRole, MimeRole, IsImageRole, IsHiddenRole, TagsRole, FileNameRole, ItemInfoRole, GlyphRole,
    };
    explicit FolderModel(QObject *parent = nullptr);
    QHash<int, QByteArray> roleNames() const override;
    QVariant data(const QModelIndex &index, int role) const override;

    QUrl url() const { return m_url; }
    void setUrl(const QUrl &url);
    QString title() const;
    int count() const { return rowCount(); }
    bool loading() const { return m_loading; }
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &key);
    bool descending() const { return sortOrder() == Qt::DescendingOrder; }
    void setDescending(bool descending);
    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);
    void setShowExtensions(bool show) { if (show == m_showExtensions) return; m_showExtensions = show; Q_EMIT sortChanged();
        Q_EMIT dataChanged(index(0, 0), index(rowCount() - 1, 0), {NameRole}); }
    bool foldersFirst() const { return sortFoldersFirst(); }
    void setFoldersFirst(bool first) { if (first == sortFoldersFirst()) return; setSortFoldersFirst(first); invalidate(); Q_EMIT sortChanged(); }

    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE int rowForName(const QString &name) const;
    // The open folder itself, shaped like a row (for Get Info).
    Q_INVOKABLE QVariantMap selfItem() const;
    Q_INVOKABLE void refresh();
    // Tags live in file attributes the directory watcher doesn't see.
    Q_INVOKABLE void tagsTouched() { Q_EMIT dataChanged(index(0, 0), index(rowCount() - 1, 0), {TagsRole}); }
    Q_INVOKABLE void setSearch(const QString &text) { setFilterFixedString(text); Q_EMIT countChanged(); }

Q_SIGNALS:
    void urlChanged();
    void countChanged();
    void loadingChanged();
    void sortChanged();
    void showHiddenChanged();
    void error(const QString &message);

protected:
    bool filterAcceptsRow(int row, const QModelIndex &parent) const override;

private:
    void applySort();
    KDirModel *m_dirModel;
    QUrl m_url;
    QString m_sortKey = QStringLiteral("name");
    bool m_loading = false;
    bool m_showHidden = false;
    bool m_showExtensions = false;
};
