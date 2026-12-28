import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'supabase_config.dart';

/// Build-time [SupabaseConfig] read from `--dart-define` values.
///
/// Override in tests to simulate configured or offline builds.
final supabaseConfigProvider = Provider<SupabaseConfig>((ref) {
  return SupabaseConfig.fromEnvironment();
});

/// Lazily creates a [supabase.SupabaseClient] only when
/// [SupabaseConfig.cloudMode] is [CloudMode.available].
///
/// Constructs [supabase.SupabaseClient] directly rather than calling
/// `Supabase.initialize(...)` so the SDK never touches `shared_preferences`
/// (`SharedPreferencesLocalStorage` / `SharedPreferencesGotrueAsyncStorage`).
/// Session persistence and restoration are handled exclusively by
/// `SupabaseAuthGateway.restoreSession()` via `CloudSessionStore` under
/// `streak_buddy.cloud.session_v1`.
///
/// Returns `null` when cloud configuration is missing or invalid so the app
/// performs zero Supabase initialization and zero network activity. Uses only
/// the public URL (`config.uri`) and trimmed anon key (`config.anonKey.trim()`).
final supabaseClientProvider = Provider<supabase.SupabaseClient?>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  if (config.cloudMode != CloudMode.available) {
    return null;
  }

  final uri = config.uri;
  final anonKey = config.anonKey.trim();
  if (uri == null || anonKey.isEmpty) {
    return null;
  }

  final client = supabase.SupabaseClient(
    uri.toString(),
    anonKey,
    authOptions: const supabase.AuthClientOptions(
      autoRefreshToken: true,
      // Email OTP flows use verifyOtp(code) rather than magic-link PKCE
      // redirects; gotrue's default PKCE flow asserts a non-null
      // pkceAsyncStorage and throws before any network request otherwise.
      authFlowType: supabase.AuthFlowType.implicit,
    ),
  );
  ref.onDispose(client.dispose);
  return client;
});
