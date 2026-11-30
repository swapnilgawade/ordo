/// Build-time settings. Override any of them with
/// `--dart-define=NAME=value` when running or building.
class AppConfig {
  /// The Supabase project the app syncs with.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://tqrudbdwvmfltcdqffpr.supabase.co',
  );

  /// The project's publishable key. It is meant to ship inside apps: what it
  /// can reach is limited by the database's row-level security rules.
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_fTzXfS6AJFnWKi07weKvXQ_vg-5NHV0',
  );

  /// Where share links point: the web version of Ordo. Set this once the
  /// website has its address (step 4).
  static const shareBaseUrl = String.fromEnvironment(
    'SHARE_BASE_URL',
    defaultValue: 'https://ordo.app/',
  );

  /// The address the phone and desktop apps open after Google or Apple
  /// sign-in. It must also be listed in Supabase under Authentication, URL
  /// Configuration, Redirect URLs.
  static const authRedirect = 'app.ordo://login-callback';

  /// Set `--dart-define=CLOUD=false` to build a local-only app.
  static const cloudEnabled = bool.fromEnvironment('CLOUD', defaultValue: true);
}
