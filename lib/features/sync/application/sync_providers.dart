import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../onboarding/application/identity_providers.dart';
import '../data/outbox_store.dart';
import '../data/pull_store.dart';
import '../data/sync_data_providers.dart';
import 'sync_engine.dart';

/// Provides [OutboxStore] wired to [appDatabaseProvider].
final outboxStoreProvider = Provider<OutboxStore>((ref) {
  return OutboxStore(database: ref.watch(appDatabaseProvider));
});

/// Provides [PullStore] wired to [appDatabaseProvider] and
/// [outboxStoreProvider].
final pullStoreProvider = Provider<PullStore>((ref) {
  return PullStore(
    database: ref.watch(appDatabaseProvider),
    outboxStore: ref.watch(outboxStoreProvider),
  );
});

/// Provides the number of pending (`dead_at IS NULL`) outbox events.
final pendingOutboxCountProvider = StreamProvider<int>((ref) {
  return ref.watch(outboxStoreProvider).watchPendingCount();
});

/// Provides the single-flight [SyncEngine] worker wired to the active
/// [SupabaseConfig], [SyncTransport], stores, [CheckInController], clock, and
/// device identity.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  final engine = SyncEngine(
    cloudMode: config.cloudMode,
    transport: ref.watch(syncTransportProvider),
    outboxStore: ref.watch(outboxStoreProvider),
    pullStore: ref.watch(pullStoreProvider),
    checkInController: ref.watch(checkInControllerProvider),
    clock: ref.watch(localDateClockProvider),
    getDevicePublicKey: () async {
      final identity = await ref.read(identityServiceProvider).ensureIdentity();
      return identity.publicKeyB64;
    },
  );
  ref.onDispose(engine.dispose);
  return engine;
});
