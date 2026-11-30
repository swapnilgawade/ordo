import 'dart:typed_data';

/// What the sync engine needs from the cloud. The real version talks to
/// Supabase; tests use an in-memory fake.
abstract class SyncRemote {
  /// Inserts or updates rows. Older changes never overwrite newer ones.
  Future<void> upsertLists(List<Map<String, dynamic>> rows);
  Future<void> upsertItems(List<Map<String, dynamic>> rows);

  /// Rows changed on the server after [since] (by server clock), oldest first.
  Future<List<Map<String, dynamic>>> listsChangedSince(String? since);
  Future<List<Map<String, dynamic>>> itemsChangedSince(String? since);

  /// Stores a photo and returns its storage path.
  Future<String> uploadPhoto(String itemId, Uint8List bytes);
  Future<Uint8List?> downloadPhoto(String path);
  Future<void> deletePhoto(String path);
}
