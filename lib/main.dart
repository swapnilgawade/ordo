import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_scope.dart';
import 'config.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'screens/home_screen.dart';
import 'screens/shared_list_screen.dart';
import 'share/share_service.dart';
import 'sync/sync_controller.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.cloudEnabled) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseKey,
    );
  }
  final db = AppDatabase();
  runApp(
    OrdoApp(
      repository: Repository(db),
      sync: SyncController.create(db),
      share: AppConfig.cloudEnabled
          ? ShareService(Supabase.instance.client)
          : null,
      sharedToken: Uri.base.queryParameters['s'],
    ),
  );
}

class OrdoApp extends StatelessWidget {
  const OrdoApp({
    super.key,
    required this.repository,
    required this.sync,
    this.share,
    this.sharedToken,
  });

  final Repository repository;
  final SyncController sync;
  final ShareService? share;

  /// Set when the web app was opened from a share link.
  final String? sharedToken;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repository: repository,
      sync: sync,
      share: share,
      child: MaterialApp(
        title: 'Ordo',
        debugShowCheckedModeBanner: false,
        theme: buildOrdoTheme(),
        home: sharedToken != null && share != null
            ? SharedListScreen(token: sharedToken!)
            : const HomeScreen(),
      ),
    );
  }
}
