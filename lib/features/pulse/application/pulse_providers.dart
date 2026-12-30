import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../onboarding/application/identity_providers.dart';
import '../data/pulse_catalog_repository.dart';
import '../data/pulse_encryption_service.dart';
import '../data/pulse_envelope_gateway.dart';
import '../data/pulse_key_store.dart';
import '../data/pulse_recovery_service.dart';
import '../data/pulse_remote_gateway.dart';
import '../data/pulse_sync_engine.dart';
import '../data/pulse_writing_repository.dart';

/// Filter parameters for [pulseQuestionsProvider].
final class PulseQuestionsFilter {
  final PulseQuestionFamily? family;
  final String? topicId;

  const PulseQuestionsFilter({this.family, this.topicId});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseQuestionsFilter &&
          other.family == family &&
          other.topicId == topicId);

  @override
  int get hashCode => Object.hash(family, topicId);
}

/// Provides the platform-backed [PulseKeyStore] for the Social Pulse DEK.
///
/// Override with [InMemoryPulseKeyStore] in unit and widget tests.
final pulseKeyStoreProvider = Provider<PulseKeyStore>((ref) {
  return FlutterPulseKeyStore();
});

/// Provides the [PulseEncryptionService] for AES-256-GCM body encryption and
/// Argon2id recovery key wrapping.
final pulseEncryptionServiceProvider = Provider<PulseEncryptionService>((ref) {
  return PulseEncryptionService();
});

/// Provides the [PulseCatalogRepository] wired to [appDatabaseProvider].
final pulseCatalogRepositoryProvider = Provider<PulseCatalogRepository>((ref) {
  return PulseCatalogRepository(database: ref.watch(appDatabaseProvider));
});

/// Provides the [PulseWritingRepository] wired to Drift, secure storage,
/// encryption service, and [localDateClockProvider].
///
/// The post-save reflection check-in hook resolves [checkInControllerProvider]
/// per call so widget/unit tests overriding that provider replace the
/// production check-in path while preserving the write contract.
final pulseWritingRepositoryProvider = Provider<PulseWritingRepository>((ref) {
  final database = ref.watch(appDatabaseProvider);
  final clock = ref.watch(localDateClockProvider);
  return PulseWritingRepository(
    database: database,
    keyStore: ref.watch(pulseKeyStoreProvider),
    encryptionService: ref.watch(pulseEncryptionServiceProvider),
    clock: clock,
    checkInReflectionHabit: (habitId) async {
      await ref.read(checkInControllerProvider).checkInToday(habitId: habitId);
    },
    onMutation: () {
      // Offline builds do not even resolve the pulse engine (zero network).
      if (ref.read(supabaseConfigProvider).cloudMode != CloudMode.available) {
        return;
      }
      ref.read(pulseSyncEngineProvider).scheduleMutationSync();
    },
  );
});

/// Provides the [PulseEnvelopeGateway] for owner-scoped
/// `pulse_key_envelopes` PostgREST SELECT/UPSERT.
///
/// Falls back to [UnavailablePulseEnvelopeGateway] when cloud is unavailable.
/// Override with [FakePulseEnvelopeGateway] in tests.
final pulseEnvelopeGatewayProvider = Provider<PulseEnvelopeGateway>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  final client = ref.watch(supabaseClientProvider);
  if (config.cloudMode != CloudMode.available || client == null) {
    return const UnavailablePulseEnvelopeGateway();
  }
  return SupabasePulseEnvelopeGateway(client);
});

/// Provides the [PulseRecoveryService] coordinating recovery setup,
/// new-device unlock, account key conflict detection, and resumable ADR 012
/// re-encryption.
final pulseRecoveryServiceProvider = Provider<PulseRecoveryService>((ref) {
  final service = PulseRecoveryService(
    database: ref.watch(appDatabaseProvider),
    keyStore: ref.watch(pulseKeyStoreProvider),
    encryptionService: ref.watch(pulseEncryptionServiceProvider),
    envelopeGateway: ref.watch(pulseEnvelopeGatewayProvider),
    clock: ref.watch(localDateClockProvider),
    cloudMode: ref.watch(supabaseConfigProvider).cloudMode,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Provides the active [PulseRemoteGateway] for Social Pulse RPCs and Edge
/// Functions.
///
/// Returns [UnavailablePulseRemoteGateway] (zero network) when cloud mode is
/// unavailable or no Supabase client exists. Override with
/// [FakePulseRemoteGateway] in tests.
final pulseRemoteGatewayProvider = Provider<PulseRemoteGateway>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  final client = ref.watch(supabaseClientProvider);
  if (config.cloudMode != CloudMode.available || client == null) {
    return const UnavailablePulseRemoteGateway();
  }
  return SupabasePulseRemoteGateway(client);
});

/// Provides the single-flight [PulseSyncEngine] wired to the active
/// [PulseRemoteGateway], Drift database, catalog, key stores, identity, and
/// recovery push-hold state. Override dependencies (or this provider) in tests.
final pulseSyncEngineProvider = Provider<PulseSyncEngine>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  final recovery = ref.watch(pulseRecoveryServiceProvider);
  final engine = PulseSyncEngine(
    database: ref.watch(appDatabaseProvider),
    gateway: ref.watch(pulseRemoteGatewayProvider),
    catalogRepository: ref.watch(pulseCatalogRepositoryProvider),
    keyStore: ref.watch(pulseKeyStoreProvider),
    encryptionService: ref.watch(pulseEncryptionServiceProvider),
    identityService: ref.watch(identityServiceProvider),
    clock: ref.watch(localDateClockProvider),
    cloudMode: config.cloudMode,
    shouldHoldPushes: () => recovery.shouldHoldPushes,
  );
  ref.onDispose(engine.dispose);
  return engine;
});

/// Best-effort Social Pulse sync request used by `CloudAccountController`
/// after account lifecycle transitions (anonymous cloud enable, claim,
/// sign-in) once session/device binding has committed.
///
/// Returns `null` when cloud mode is unavailable. When a remote gateway is
/// configured (not [UnavailablePulseRemoteGateway]) it awaits
/// [PulseSyncEngine.syncNow] (single-flight; `local_only` accounts no-op via
/// the engine gate) and swallows failures so account transitions never fail
/// because of Pulse sync.
final pulseSyncRequestHookProvider = Provider<Future<void> Function()?>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  if (config.cloudMode != CloudMode.available) return null;
  return () async {
    try {
      final gateway = ref.read(pulseRemoteGatewayProvider);
      if (gateway is UnavailablePulseRemoteGateway) return;
      await ref.read(pulseSyncEngineProvider).syncNow();
    } catch (_) {
      // Non-fatal: Pulse sync must never block account enable/claim/sign-in.
    }
  };
});

/// Streams the current [PulseVaultState] for S12 recovery/unlock UI and
/// `PulseSyncEngine.shouldHoldPushes`.
final pulseVaultStateProvider = StreamProvider<PulseVaultState>((ref) {
  return ref.watch(pulseRecoveryServiceProvider).watchVaultState();
});

/// Streams active catalog topics after ensuring the bundled catalog seed is
/// applied offline.
final pulseTopicsProvider = StreamProvider<List<PulseTopic>>((ref) async* {
  final repo = ref.watch(pulseCatalogRepositoryProvider);
  await repo.ensureBundledCatalogSeeded();
  if (!ref.mounted) return;
  yield* repo.watchActiveTopics();
});

/// Streams active catalog questions filtered by [PulseQuestionsFilter] after
/// ensuring the bundled catalog seed is applied offline.
final pulseQuestionsProvider =
    StreamProvider.family<List<PulseQuestion>, PulseQuestionsFilter>((
      ref,
      filter,
    ) async* {
      final repo = ref.watch(pulseCatalogRepositoryProvider);
      await repo.ensureBundledCatalogSeeded();
      if (!ref.mounted) return;
      yield* repo.watchActiveQuestions(
        family: filter.family,
        topicId: filter.topicId,
      );
    });

/// Streams all active (non-deleted) writings ordered newest-first, gracefully
/// marking undecryptable rows as locked.
final pulseWritingsProvider = StreamProvider<List<PulseDecryptedWriting>>((
  ref,
) {
  return ref.watch(pulseWritingRepositoryProvider).watchActiveWritings();
});

/// Streams the current local calendar week's [PulseQuotaSnapshot].
final pulseQuotaProvider = StreamProvider<PulseQuotaSnapshot>((ref) {
  return ref.watch(pulseWritingRepositoryProvider).watchQuotaSnapshot();
});

/// Streams recorded reflection activity dates (`LocalDate`) ordered ascending.
final reflectionActivityDatesProvider = StreamProvider<List<LocalDate>>((ref) {
  return ref
      .watch(pulseWritingRepositoryProvider)
      .watchReflectionActivityDates();
});

/// Streams the distinct question IDs answered by any local `pulse_writings`
/// row (including soft-deleted writings; drafts excluded).
///
/// Powers the deterministic Weekly Reset suggestion on `/ritual`.
final answeredQuestionIdsProvider = StreamProvider<Set<String>>((ref) {
  return ref.watch(pulseWritingRepositoryProvider).watchAnsweredQuestionIds();
});

/// Derives the weekly reflection streak snapshot from
/// [reflectionActivityDatesProvider] and today's local date using
/// [ReflectionStreakEngine] only.
///
/// Strictly independent of habit streaks, shields, check-ins, and
/// `StreakEngine` (D10). Consumers that need loading or error UI should watch
/// [reflectionActivityDatesProvider] directly for its [AsyncValue] state.
final reflectionStreakProvider = Provider<ReflectionStreakSnapshot>((ref) {
  final dates =
      ref.watch(reflectionActivityDatesProvider).asData?.value ??
      const <LocalDate>[];
  final today = ref.watch(localDateClockProvider).todayLocalDate();
  return ReflectionStreakEngine.evaluate(
    activityDates: dates,
    todayLocalDate: today,
  );
});
