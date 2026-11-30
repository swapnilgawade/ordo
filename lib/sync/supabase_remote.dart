import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_remote.dart';

/// [SyncRemote] backed by the Supabase project.
class SupabaseRemote implements SyncRemote {
  SupabaseRemote(this._client);

  final SupabaseClient _client;
  static const _pageSize = 500;
  static const _bucket = 'photos';

  String get _userId => _client.auth.currentUser!.id;

  @override
  Future<void> upsertLists(List<Map<String, dynamic>> rows) =>
      _client.from('lists').upsert(rows);

  @override
  Future<void> upsertItems(List<Map<String, dynamic>> rows) async {
    for (var i = 0; i < rows.length; i += _pageSize) {
      await _client
          .from('items')
          .upsert(
            rows.sublist(
              i,
              i + _pageSize > rows.length ? rows.length : i + _pageSize,
            ),
          );
    }
  }

  @override
  Future<List<Map<String, dynamic>>> listsChangedSince(String? since) =>
      _changedSince('lists', since);

  @override
  Future<List<Map<String, dynamic>>> itemsChangedSince(String? since) =>
      _changedSince('items', since);

  Future<List<Map<String, dynamic>>> _changedSince(
    String table,
    String? since,
  ) async {
    final out = <Map<String, dynamic>>[];
    var cursor = since;
    while (true) {
      var query = _client.from(table).select();
      if (cursor != null) query = query.gt('server_updated_at', cursor);
      final page = await query.order('server_updated_at').limit(_pageSize);
      out.addAll(page);
      if (page.length < _pageSize) return out;
      cursor = page.last['server_updated_at'] as String;
    }
  }

  @override
  Future<String> uploadPhoto(String itemId, Uint8List bytes) async {
    // A new name per upload lets other devices notice the photo changed.
    final path =
        '$_userId/$itemId-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
    return path;
  }

  @override
  Future<Uint8List?> downloadPhoto(String path) async {
    try {
      return await _client.storage.from(_bucket).download(path);
    } on StorageException {
      return null; // photo was replaced or removed meanwhile
    }
  }

  @override
  Future<void> deletePhoto(String path) async {
    await _client.storage.from(_bucket).remove([path]);
  }
}
