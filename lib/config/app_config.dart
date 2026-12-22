/// Build-time configuration.
///
/// The Supabase URL and anon key are supplied with --dart-define so they are
/// not hard-coded into source control:
///
///   flutter run \
///     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///     --dart-define=SUPABASE_ANON_KEY=eyJhbGci...
///
/// The anon key is designed to be public and ships inside every client — it
/// grants nothing on its own. All access is decided by Row Level Security
/// policies on the server. The *service role* key is a different thing
/// entirely and must never appear in this app.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');

  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  /// True once both values have been provided at build time.
  ///
  /// When false the app runs fully local: no sign-in is required and every
  /// existing feature keeps working. This is deliberate — it means the app is
  /// never broken by missing configuration, and it stays usable while the
  /// Supabase project is still being set up.
  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Internal email domain used to turn a username into the address Supabase
  /// Auth requires. Users never see or type this.
  ///
  /// `.app` is a real TLD, so this uses a domain that cannot be registered by
  /// anyone else and will never accept mail — nothing is ever sent to it.
  static const String usernameEmailDomain = 'cricscores.invalid';
}
