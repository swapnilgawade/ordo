import 'package:drift/drift.dart';

import '../data/database.dart';
import 'sync_remote.dart';

/// Two-way sync between this device and the cloud.
///
/// 1. Push: every row marked dirty is sent up (lists before items), photos
///    first so items carry their storage path.
/// 2. Pull: rows the server changed since the last pull come down. A remote
///    row wins unless this device holds a newer unsent change.
///
/// Conflicts are settled by `updated_at`: the most recent edit wins. The
/// server applies the same rule, so the order devices sync in doesn't matter.
class SyncEngine {
  SyncEngine(this._db, this._remote);

  final AppDatabase _db;
  final SyncRemote _remote;

  static const listsCursorKey = 'lists_cursor';
  static const itemsCursorKey = 'items_cursor';

  Future<void> sync() async {
    await _pushLists();
    await _pushItems();
    await _pullLists();
    await _pullItems();
  }

  // ---------- Push ----------

  Future<void> _pushLists() async {
    final dirty = await (_db.select(
      _db.rankLists,
    )..where((l) => l.dirty)).get();
    if (dirty.isEmpty) return;
    await _remote.upsertLists([for (final l in dirty) listToRow(l)]);
    for (final l in dirty) {
      // Only mark clean if nothing changed while we were uploading.
      await (_db.update(_db.rankLists)
            ..where((r) => r.id.equals(l.id) & r.updatedAt.equals(l.updatedAt)))
          .write(const RankListsCompanion(dirty: Value(false)));
    }
  }

  Future<void> _pushItems() async {
    final dirty = await (_db.select(
      _db.rankItems,
    )..where((i) => i.dirty | i.photoDirty)).get();
    if (dirty.isEmpty) return;
    final rows = <Map<String, dynamic>>[];
    final photoPaths = <String, String?>{};
    for (final item in dirty) {
      var path = item.photoPath;
      if (item.photoDirty) {
        final old = item.photoPath;
        if (item.photo != null && item.deletedAt == null) {
          path = await _remote.uploadPhoto(item.id, item.photo!);
        } else {
          path = null;
        }
        if (old != null && old != path) await _remote.deletePhoto(old);
        photoPaths[item.id] = path;
      }
      rows.add(itemToRow(item, photoPath: path));
    }
    await _remote.upsertItems(rows);
    for (final item in dirty) {
      await (_db.update(_db.rankItems)..where(
            (r) => r.id.equals(item.id) & r.updatedAt.equals(item.updatedAt),
          ))
          .write(
            RankItemsCompanion(
              dirty: const Value(false),
              photoDirty: const Value(false),
              photoPath: photoPaths.containsKey(item.id)
                  ? Value(photoPaths[item.id])
                  : const Value.absent(),
            ),
          );
    }
  }

  // ---------- Pull ----------

  Future<void> _pullLists() async {
    final cursor = await _db.readState(listsCursorKey);
    final rows = await _remote.listsChangedSince(cursor);
    if (rows.isEmpty) return;
    await _db.transaction(() async {
      for (final row in rows) {
        final remote = listFromRow(row);
        final local = await (_db.select(
          _db.rankLists,
        )..where((l) => l.id.equals(remote.id))).getSingleOrNull();
        if (_remoteWins(local?.updatedAt, local?.dirty, remote.updatedAt)) {
          // toCompanion(false) keeps nulls, so cleared fields are cleared here too.
          await _db
              .into(_db.rankLists)
              .insertOnConflictUpdate(remote.toCompanion(false));
        }
      }
      await _db.writeState(
        listsCursorKey,
        rows.last['server_updated_at'] as String,
      );
    });
  }

  Future<void> _pullItems() async {
    final cursor = await _db.readState(itemsCursorKey);
    final rows = await _remote.itemsChangedSince(cursor);
    if (rows.isEmpty) return;
    for (final row in rows) {
      final local = await (_db.select(
        _db.rankItems,
      )..where((i) => i.id.equals(row['id'] as String))).getSingleOrNull();
      final remoteUpdated = DateTime.parse(row['updated_at'] as String);
      if (!_remoteWins(local?.updatedAt, local?.dirty, remoteUpdated)) continue;

      final path = row['photo_path'] as String?;
      Uint8List? photo = local?.photo;
      if (path == null) {
        photo = null;
      } else if (path != local?.photoPath || photo == null) {
        photo = await _remote.downloadPhoto(path);
      }
      await _db
          .into(_db.rankItems)
          .insertOnConflictUpdate(
            itemFromRow(row).copyWith(photo: Value(photo)).toCompanion(false),
          );
    }
    await _db.writeState(
      itemsCursorKey,
      rows.last['server_updated_at'] as String,
    );
  }

  /// A remote row replaces the local one unless the local one is a newer
  /// change that hasn't been sent yet.
  static bool _remoteWins(
    DateTime? localUpdated,
    bool? localDirty,
    DateTime remoteUpdated,
  ) {
    if (localUpdated == null) return true;
    if (localDirty == true) return remoteUpdated.isAfter(localUpdated);
    return !remoteUpdated.isBefore(localUpdated);
  }

  // ---------- Row mapping ----------

  static String _ts(DateTime d) => d.toUtc().toIso8601String();
  static DateTime _dt(Object? v) => DateTime.parse(v as String).toLocal();
  static DateTime? _dtOrNull(Object? v) => v == null ? null : _dt(v);

  static Map<String, dynamic> listToRow(RankList l) => {
    'id': l.id,
    'title': l.title,
    'description': l.description,
    'created_at': _ts(l.createdAt),
    'updated_at': _ts(l.updatedAt),
    'deleted_at': l.deletedAt == null ? null : _ts(l.deletedAt!),
  };

  static Map<String, dynamic> itemToRow(RankItem i, {String? photoPath}) => {
    'id': i.id,
    'list_id': i.listId,
    'name': i.name,
    'note': i.note,
    'photo_path': photoPath,
    'rank_key': i.rankKey,
    'created_at': _ts(i.createdAt),
    'updated_at': _ts(i.updatedAt),
    'deleted_at': i.deletedAt == null ? null : _ts(i.deletedAt!),
  };

  static RankList listFromRow(Map<String, dynamic> r) => RankList(
    id: r['id'] as String,
    title: r['title'] as String,
    description: (r['description'] as String?) ?? '',
    createdAt: _dt(r['created_at']),
    updatedAt: _dt(r['updated_at']),
    deletedAt: _dtOrNull(r['deleted_at']),
    dirty: false,
  );

  static RankItem itemFromRow(Map<String, dynamic> r) => RankItem(
    id: r['id'] as String,
    listId: r['list_id'] as String,
    name: r['name'] as String,
    note: (r['note'] as String?) ?? '',
    photo: null,
    rankKey: r['rank_key'] as String?,
    createdAt: _dt(r['created_at']),
    updatedAt: _dt(r['updated_at']),
    deletedAt: _dtOrNull(r['deleted_at']),
    dirty: false,
    photoPath: r['photo_path'] as String?,
    photoDirty: false,
  );
}
