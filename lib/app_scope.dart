import 'package:material_ui/material_ui.dart';

import 'data/repository.dart';
import 'share/share_service.dart';
import 'sync/sync_controller.dart';

/// Makes app-wide services available to every screen.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.repository,
    required this.sync,
    this.share,
    required super.child,
  });

  final Repository repository;
  final SyncController sync;

  /// Null when the app is built without cloud features.
  final ShareService? share;

  static AppScope _scope(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!;
  }

  static Repository of(BuildContext context) => _scope(context).repository;
  static SyncController syncOf(BuildContext context) => _scope(context).sync;
  static ShareService? shareOf(BuildContext context) => _scope(context).share;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      repository != oldWidget.repository ||
      sync != oldWidget.sync ||
      share != oldWidget.share;
}
