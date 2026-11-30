import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../data/database.dart';
import 'supabase_remote.dart';
import 'sync_engine.dart';

enum SyncStatus { signedOut, idle, syncing, offline }

/// Ties sign-in and syncing together for the app.
///
/// - Without an account, everything stays on this device (guest mode).
/// - On first sign-in, lists made as a guest move into the account.
/// - Signing in as someone else replaces this device's data with theirs.
/// - While signed in, changes sync a few seconds after they happen, every
///   minute, and when the app comes back to the foreground.
class SyncController extends ChangeNotifier with WidgetsBindingObserver {
  SyncController(this._db, this._client) {
    if (_client == null) return;
    WidgetsBinding.instance.addObserver(this);
    _authSub = _client.auth.onAuthStateChange.listen((s) => _onAuth(s.session));
    _changesSub = _db
        .tableUpdates(
          TableUpdateQuery.onAllTables([_db.rankLists, _db.rankItems]),
        )
        .listen((_) => _schedule(const Duration(seconds: 3)));
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => syncNow());
  }

  final AppDatabase _db;
  final SupabaseClient? _client;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<void>? _changesSub;
  Timer? _timer;
  Timer? _debounce;
  bool _running = false;
  bool _again = false;

  static const _userKey = 'user_id';

  SyncStatus status = SyncStatus.signedOut;
  DateTime? lastSynced;
  String? lastError;

  bool get available => _client != null;
  User? get user => _client?.auth.currentUser;

  static SyncController create(AppDatabase db) {
    final client = AppConfig.cloudEnabled ? Supabase.instance.client : null;
    return SyncController(db, client);
  }

  Future<void> _onAuth(Session? session) async {
    if (session == null) {
      status = SyncStatus.signedOut;
      notifyListeners();
      return;
    }
    final uid = session.user.id;
    final previous = await _db.readState(_userKey);
    if (previous == null) {
      // Guest data moves into the account: mark everything for upload.
      await _db.customStatement('UPDATE rank_lists SET dirty = 1');
      await _db.customStatement(
        'UPDATE rank_items SET dirty = 1, photo_dirty = (photo IS NOT NULL)',
      );
    } else if (previous != uid) {
      await _db.wipe(); // another person's data must not leak
    }
    await _db.writeState(_userKey, uid);
    status = SyncStatus.idle;
    notifyListeners();
    await syncNow();
  }

  void _schedule(Duration delay) {
    if (user == null) return;
    _debounce?.cancel();
    _debounce = Timer(delay, syncNow);
  }

  /// Runs a sync now, or right after the one in progress.
  Future<void> syncNow() async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    status = SyncStatus.syncing;
    notifyListeners();
    try {
      do {
        _again = false;
        await SyncEngine(_db, SupabaseRemote(client)).sync();
      } while (_again);
      lastSynced = DateTime.now();
      lastError = null;
      status = SyncStatus.idle;
    } catch (e) {
      lastError = e.toString();
      status = SyncStatus.offline;
      _schedule(const Duration(seconds: 30));
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  // ---------- Sign-in ----------

  Future<void> sendEmailCode(String email) =>
      _client!.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);

  Future<void> verifyEmailCode(String email, String code) => _client!.auth
      .verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email);

  Future<void> signInWith(OAuthProvider provider) =>
      _client!.auth.signInWithOAuth(
        provider,
        redirectTo: kIsWeb ? null : AppConfig.authRedirect,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );

  /// Sends any last changes, signs out and clears this device.
  Future<void> signOut() async {
    try {
      await syncNow();
    } catch (_) {}
    await _client!.auth.signOut();
    await _db.wipe();
    lastSynced = null;
    status = SyncStatus.signedOut;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule(Duration.zero);
  }

  @override
  void dispose() {
    if (_client != null) WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _changesSub?.cancel();
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}
