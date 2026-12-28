import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../sync/application/sync_providers.dart';
import '../data/cloud_account_repository.dart';
import 'cloud_account_controller.dart';

/// Provides [CloudAccountRepository] wired to [appDatabaseProvider],
/// [outboxStoreProvider], and the active [CloudMode].
final cloudAccountRepositoryProvider = Provider<CloudAccountRepository>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  return CloudAccountRepository(
    database: ref.watch(appDatabaseProvider),
    outboxStore: ref.watch(outboxStoreProvider),
    cloudMode: config.cloudMode,
  );
});

/// Provides [CloudAccountController] managing account transitions, Claim
/// Account, new-device sign-in, visibility updates, and cloud deletions.
final cloudAccountControllerProvider =
    NotifierProvider<CloudAccountController, CloudAccountControllerState>(
      CloudAccountController.new,
    );

/// Reactive stream combining Drift `cloud_account`, `sync_outbox` pending and
/// dead-letter counts, `isSyncing`, `isOnline`, and [CloudMode].
final cloudAccountStateProvider = StreamProvider<CloudAccountState>((ref) {
  final repository = ref.watch(cloudAccountRepositoryProvider);
  final syncingController = StreamController<bool>.broadcast();
  final onlineController = StreamController<bool?>.broadcast();

  final initialControllerState = ref.read(cloudAccountControllerProvider);
  ref.listen<CloudAccountControllerState>(
    cloudAccountControllerProvider,
    (previous, next) {
      if (previous?.isSyncing != next.isSyncing && !syncingController.isClosed) {
        syncingController.add(next.isSyncing);
      }
      if (previous?.isOnline != next.isOnline && !onlineController.isClosed) {
        onlineController.add(next.isOnline);
      }
    },
  );

  ref.onDispose(() {
    unawaited(syncingController.close());
    unawaited(onlineController.close());
  });

  final stream = repository.watchAccountState(
    isSyncing: syncingController.stream,
    isOnline: onlineController.stream,
  );

  // Push initial controller flags once listeners attach.
  if (initialControllerState.isSyncing ||
      initialControllerState.isOnline != null) {
    return stream.map(
      (state) => state.copyWith(
        isSyncing: ref.read(cloudAccountControllerProvider).isSyncing,
        isOnline: ref.read(cloudAccountControllerProvider).isOnline,
      ),
    );
  }
  return stream;
});
