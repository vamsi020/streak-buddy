import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../domain/models/habit_models.dart';
import '../../habits/data/habit_repository.dart';
import '../../account/application/account_providers.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../habits/application/habit_providers.dart';
import '../../onboarding/application/identity_providers.dart';
import '../data/group_cache_repository.dart';
import '../data/group_remote_gateway.dart';
import 'group_controller.dart';

/// Active eight-RPC gateway; zero-network when cloud configuration is absent.
final groupRemoteGatewayProvider = Provider<GroupRemoteGateway>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  final client = ref.watch(supabaseClientProvider);
  if (config.cloudMode != CloudMode.available || client == null) {
    return const UnavailableGroupRemoteGateway();
  }
  return SupabaseGroupRemoteGateway(client);
});

/// Offline group snapshot cache wired to existing schema and clock.
final groupCacheRepositoryProvider = Provider<GroupCacheRepository>((ref) {
  return GroupCacheRepository(
    database: ref.watch(appDatabaseProvider),
    gateway: ref.watch(groupRemoteGatewayProvider),
    clock: ref.watch(localDateClockProvider),
  );
});

/// `/groups` controller with all dependencies override-friendly.
final groupsControllerProvider = Provider<GroupController>((ref) {
  final controller = GroupController(
    gateway: ref.watch(groupRemoteGatewayProvider),
    cache: ref.watch(groupCacheRepositoryProvider),
    identityService: ref.watch(identityServiceProvider),
    clock: ref.watch(localDateClockProvider),
    habitRepository: ref.watch(habitRepositoryProvider),
    checkInRepository: ref.watch(checkInRepositoryProvider),
    accountRepository: ref.watch(cloudAccountRepositoryProvider),
    cloudMode: ref.watch(supabaseConfigProvider).cloudMode,
    readLinkableHabitIds: _groupLinkableHabitReader(
      ref.watch(appDatabaseProvider),
    ),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

/// `/groups/:id` controller family. The family id scopes list emission while
/// retaining the same cache/gateway dependencies as the groups list.
final groupOverviewControllerProvider =
    Provider.family<GroupController, String>((ref, groupId) {
      final controller = GroupController(
        gateway: ref.watch(groupRemoteGatewayProvider),
        cache: ref.watch(groupCacheRepositoryProvider),
        identityService: ref.watch(identityServiceProvider),
        clock: ref.watch(localDateClockProvider),
        habitRepository: ref.watch(habitRepositoryProvider),
        checkInRepository: ref.watch(checkInRepositoryProvider),
        accountRepository: ref.watch(cloudAccountRepositoryProvider),
        cloudMode: ref.watch(supabaseConfigProvider).cloudMode,
        readLinkableHabitIds: _groupLinkableHabitReader(
          ref.watch(appDatabaseProvider),
        ),
        focusGroupId: groupId,
      );
      ref.onDispose(controller.dispose);
      return controller;
    });

final groupsStateProvider = StreamProvider<GroupControllerState>((ref) {
  final controller = ref.watch(groupsControllerProvider);
  return Stream<GroupControllerState>.multi((sink) {
    sink.add(controller.state);
    sink.addStream(controller.stream);
  });
});

Future<Set<String>> Function(List<Habit>, DateTime?) _groupLinkableHabitReader(
  AppDatabase database,
) => (habits, lastSyncedAt) async {
  if (lastSyncedAt == null) return const <String>{};
  final query = database.select(database.syncOutbox)
    ..where((row) => row.entityType.equals('habit'));
  final pending = await query.get();
  final pendingIds = pending.map((row) => row.entityId).toSet();
  return <String>{
    for (final habit in habits)
      if (habit.isActive &&
          habit.habitKind == HabitKind.standard &&
          !habit.updatedAt.isAfter(lastSyncedAt) &&
          !pendingIds.contains(habit.id))
        habit.id,
  };
};

final groupOverviewStateProvider =
    StreamProvider.family<GroupControllerState, String>((ref, groupId) {
      final controller = ref.watch(groupOverviewControllerProvider(groupId));
      return Stream<GroupControllerState>.multi((sink) {
        sink.add(controller.state);
        sink.addStream(controller.stream);
      });
    });
