import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/database/database_provider.dart';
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
        focusGroupId: groupId,
      );
      ref.onDispose(controller.dispose);
      return controller;
    });

final groupsStateProvider = StreamProvider<GroupControllerState>((ref) {
  return ref.watch(groupsControllerProvider).stream;
});

final groupOverviewStateProvider =
    StreamProvider.family<GroupControllerState, String>((ref, groupId) {
      return ref.watch(groupOverviewControllerProvider(groupId)).stream;
    });
