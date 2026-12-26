import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../core/database/database_provider.dart';

/// Provides the platform [SecureKeyStore] backing the Ed25519 private key seed.
///
/// Override with [InMemorySecureKeyStore] in unit and widget tests.
final secureKeyStoreProvider = Provider<SecureKeyStore>((ref) {
  return FlutterSecureKeyStore();
});

/// Provides [IdentityService] wired to [appDatabaseProvider],
/// [secureKeyStoreProvider], and [localDateClockProvider].
final identityServiceProvider = Provider<IdentityService>((ref) {
  return IdentityService(
    database: ref.watch(appDatabaseProvider),
    keyStore: ref.watch(secureKeyStoreProvider),
    clock: ref.watch(localDateClockProvider),
  );
});

/// Manages asynchronous loading, Device-Loss Disclosure acknowledgment, and
/// error retry for the device's [AnonymousIdentity].
final identityControllerProvider =
    AsyncNotifierProvider<IdentityController, AnonymousIdentity>(
      IdentityController.new,
    );

/// Riverpod controller driving the Onboarding Disclosure Gate and identity UI.
class IdentityController extends AsyncNotifier<AnonymousIdentity> {
  @override
  Future<AnonymousIdentity> build() {
    return ref.watch(identityServiceProvider).ensureIdentity();
  }

  /// Persists explicit Device-Loss Disclosure acceptance and updates state so
  /// GoRouter unlocks the main application routes immediately.
  Future<void> acknowledgeDisclosure() async {
    final result = await AsyncValue.guard(
      () => ref.read(identityServiceProvider).acknowledgeDeviceLossDisclosure(),
    );
    if (!ref.mounted) return;
    state = result;
  }

  /// Retries identity provisioning after a recoverable [IdentityStorageException].
  Future<void> retry() async {
    state = const AsyncLoading<AnonymousIdentity>();
    final result = await AsyncValue.guard(
      () => ref.read(identityServiceProvider).ensureIdentity(),
    );
    if (!ref.mounted) return;
    state = result;
  }
}
