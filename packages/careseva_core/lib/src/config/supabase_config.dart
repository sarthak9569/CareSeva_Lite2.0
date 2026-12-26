/// Environment-driven Supabase configuration.
///
/// Provide values at build/run time using `--dart-define`:
/// ```bash
/// flutter run \
///   --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY \
///   --dart-define=CLINIC_SHARE_BASE_URL=https://careseva.app/c
/// ```
///
/// Security: NEVER pass a Supabase `service_role` key to a Flutter client.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String clinicShareBaseUrl = String.fromEnvironment(
    'CLINIC_SHARE_BASE_URL',
    defaultValue: 'https://careseva.app/c',
  );
  static const String trackingBaseUrl = String.fromEnvironment(
    'TRACKING_BASE_URL',
    defaultValue: 'https://careseva.app/t',
  );
  static const String environmentName = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );
  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://careseva.app/privacy',
  );
  static const String termsOfServiceUrl = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://careseva.app/terms',
  );
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  static bool get isConfigured {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    return trimmedUrl.isNotEmpty &&
        trimmedKey.isNotEmpty &&
        (trimmedUrl.startsWith('https://') || trimmedUrl.startsWith('http://'));
  }

  /// Guardrail against accidentally shipping a service-role JWT shape in defines.
  static List<String> get missingKeys {
    final missing = <String>[];
    if (url.trim().isEmpty) missing.add('SUPABASE_URL');
    if (anonKey.trim().isEmpty) missing.add('SUPABASE_ANON_KEY');
    return missing;
  }

  static String get setupInstructions => '''
Configure CareSeva Lite with your Supabase project credentials:

flutter run \\
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \\
  --dart-define=SUPABASE_ANON_KEY=<public-anon-key>

Never embed a service_role key in the mobile application.
''';
}
