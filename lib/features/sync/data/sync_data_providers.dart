import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_providers.dart';
import 'sync_transport.dart';

/// Provides the active [SyncTransport].
///
/// Returns [UnavailableSyncTransport] when `CloudMode.unavailable` so offline
/// builds perform zero Supabase initialization or network activity.
final syncTransportProvider = Provider<SyncTransport>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return const UnavailableSyncTransport();
  }
  return SupabaseSyncTransport(client);
});
