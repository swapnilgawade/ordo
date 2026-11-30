import 'dart:typed_data';

import 'package:ordo/sync/sync_remote.dart';

/// An in-memory stand-in for Supabase that follows the same rules as the
/// real database: older updates never overwrite newer ones, and every write
/// gets a fresh server timestamp for the sync cursor.
class FakeRemote implements SyncRemote {
  final lists = <String, Map<String, dynamic>>{};
  final items = <String, Map<String, dynamic>>{};
  final photos = <String, Uint8List>{};
  var _clock = 0;
  var _photoCounter = 0;

  String _tick() {
    _clock++;
    return DateTime.utc(2030)
        .add(Duration(milliseconds: _clock))
        .toIso8601String();
  }

  void _upsert(
    Map<String, Map<String, dynamic>> table,
    List<Map<String, dynamic>> rows,
  ) {
    for (final row in rows) {
      final old = table[row['id']];
      if (old != null &&
          DateTime.parse(row['updated_at'])
              .isBefore(DateTime.parse(old['updated_at']))) {
        continue; // last write wins
      }
      table[row['id'] as String] = {...row, 'server_updated_at': _tick()};
    }
  }

  List<Map<String, dynamic>> _since(
    Map<String, Map<String, dynamic>> table,
    String? since,
  ) {
    final rows =
        table.values
            .where(
              (r) =>
                  since == null ||
                  (r['server_updated_at'] as String).compareTo(since) > 0,
            )
            .toList()
          ..sort(
            (a, b) => (a['server_updated_at'] as String).compareTo(
              b['server_updated_at'],
            ),
          );
    return rows.map((r) => {...r}).toList();
  }

  @override
  Future<void> upsertLists(List<Map<String, dynamic>> rows) async =>
      _upsert(lists, rows);
  @override
  Future<void> upsertItems(List<Map<String, dynamic>> rows) async {
    for (final r in rows) {
      if (!lists.containsKey(r['list_id'])) {
        throw StateError('item ${r['id']} pushed before its list');
      }
    }
    _upsert(items, rows);
  }

  @override
  Future<List<Map<String, dynamic>>> listsChangedSince(String? since) async =>
      _since(lists, since);
  @override
  Future<List<Map<String, dynamic>>> itemsChangedSince(String? since) async =>
      _since(items, since);

  @override
  Future<String> uploadPhoto(String itemId, Uint8List bytes) async {
    final path = 'user/$itemId-${_photoCounter++}.jpg';
    photos[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> downloadPhoto(String path) async => photos[path];
  @override
  Future<void> deletePhoto(String path) async => photos.remove(path);
}
