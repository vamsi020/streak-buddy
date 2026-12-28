/// Build-time availability of optional Supabase cloud sync.
enum CloudMode {
  /// Valid HTTPS `SUPABASE_URL` and non-empty `SUPABASE_ANON_KEY` are present.
  available,

  /// Cloud configuration is absent or invalid; app runs strictly offline.
  unavailable,
}

/// Build-time Supabase client configuration read via `--dart-define`.
///
/// Only the public Supabase URL and anon key belong in client builds. Never
/// initializes Supabase or performs network I/O.
final class SupabaseConfig {
  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  final String url;
  final String anonKey;

  const SupabaseConfig({required this.url, required this.anonKey});

  /// Reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` from `--dart-define` values.
  factory SupabaseConfig.fromEnvironment() {
    return const SupabaseConfig(url: _envUrl, anonKey: _envAnonKey);
  }

  /// Parsed URI when [isConfigured] is true; otherwise `null`.
  Uri? get uri {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      return null;
    }
    return parsed;
  }

  /// Whether [url] is a valid `https://` URL with a non-empty host and
  /// [anonKey] is non-empty after trimming.
  bool get isConfigured => uri != null && anonKey.trim().isNotEmpty;

  /// Effective cloud availability mode for this configuration.
  CloudMode get cloudMode =>
      isConfigured ? CloudMode.available : CloudMode.unavailable;

  @override
  String toString() =>
      'SupabaseConfig(cloudMode: ${cloudMode.name}, '
      'host: ${uri?.host ?? 'none'})';
}
