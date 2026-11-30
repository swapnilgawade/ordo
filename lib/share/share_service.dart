import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// A list someone shared, as anyone with the link sees it.
class SharedList {
  const SharedList(this.title, this.description, this.items);
  final String title;
  final String description;
  final List<({String name, String note})> items;
}

/// Creates, revokes and opens read-only share links.
class ShareService {
  ShareService(this._client);
  final SupabaseClient _client;

  static String linkFor(String token) =>
      Uri.parse(AppConfig.shareBaseUrl)
          .replace(queryParameters: {'s': token})
          .toString();

  /// The live link for [listId], if there is one.
  Future<String?> currentLink(String listId) async {
    final row = await _client
        .from('share_links')
        .select('token')
        .eq('list_id', listId)
        .isFilter('revoked_at', null)
        .maybeSingle();
    return row == null ? null : linkFor(row['token'] as String);
  }

  /// Returns the live link for [listId], creating one if needed.
  /// The list must already be synced to the account.
  Future<String> createLink(String listId) async {
    final existing = await currentLink(listId);
    if (existing != null) return existing;
    final token = newToken();
    await _client.from('share_links').insert({
      'list_id': listId,
      'token': token,
    });
    return linkFor(token);
  }

  /// Turns off every link for [listId]. Anyone holding one loses access.
  Future<void> revoke(String listId) => _client
      .from('share_links')
      .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
      .eq('list_id', listId)
      .isFilter('revoked_at', null);

  /// Reads a shared list. Works without signing in.
  Future<SharedList?> open(String token) async {
    final data = await _client.rpc(
      'get_shared_list',
      params: {'p_token': token},
    );
    if (data == null) return null;
    final map = data as Map<String, dynamic>;
    return SharedList(
      map['title'] as String,
      (map['description'] as String?) ?? '',
      [
        for (final i in (map['items'] as List))
          (name: i['name'] as String, note: (i['note'] as String?) ?? ''),
      ],
    );
  }

  /// 22 random characters (about 131 bits), hard to guess.
  static String newToken() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(22, (_) => chars[rng.nextInt(chars.length)]).join();
  }
}
