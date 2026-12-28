import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_providers.dart';
import 'auth_gateway.dart';
import 'secure_session_store.dart';

/// Provides the OS secure-storage-backed [CloudSessionStore].
///
/// Override with [InMemoryCloudSessionStore] in unit and widget tests.
final cloudSessionStoreProvider = Provider<CloudSessionStore>((ref) {
  return FlutterSecureCloudSessionStore();
});

/// Provides the active [AuthGateway].
///
/// Returns [UnavailableAuthGateway] when `CloudMode.unavailable` so offline
/// builds perform zero Supabase initialization or network activity.
final authGatewayProvider = Provider<AuthGateway>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return const UnavailableAuthGateway();
  }
  final sessionStore = ref.watch(cloudSessionStoreProvider);
  final gateway = SupabaseAuthGateway(client, sessionStore: sessionStore);
  ref.onDispose(() {
    unawaited(gateway.dispose());
  });
  return gateway;
});
