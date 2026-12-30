import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../data/pulse_index_remote_data_source.dart';
import '../data/pulse_remote_gateway.dart';

/// Provides the [PulseIndexRemoteDataSource] for the active [CloudMode].
///
/// Falls back to [UnavailablePulseIndexRemoteDataSource] (no network) when
/// Supabase is not configured. Override with [FakePulseIndexRemoteDataSource]
/// in tests.
final pulseIndexRemoteDataSourceProvider = Provider<PulseIndexRemoteDataSource>(
  (ref) {
    final config = ref.watch(supabaseConfigProvider);
    final client = ref.watch(supabaseClientProvider);
    if (config.cloudMode != CloudMode.available || client == null) {
      return const UnavailablePulseIndexRemoteDataSource();
    }
    return SupabasePulseIndexRemoteDataSource(client);
  },
);

/// Explicit load states for the Collective Wellbeing Index controller.
enum PulseIndexLoadStatus { loading, loaded, offline, error }

/// UI-ready state for the Collective Wellbeing Index methodology surface.
///
/// [method] is always non-null: when the remote method cannot be loaded
/// (offline, unavailable, missing, or error) it falls back to the bundled
/// pure-Dart [kPulseIndexMethodV1] so dimension definitions, weights, and
/// caveats remain readable. Offline states always expose the bundled `v1`
/// mirror (never a remote version labeled as bundled) and empty [snapshots];
/// loaded [snapshots] are restricted to the latest published `period_key`.
/// No snapshot cache is persisted.
final class PulseIndexDataState {
  final PulseIndexMethod method;
  final List<PulseIndexSnapshot> snapshots;
  final bool isLoading;
  final bool isOffline;
  final PulseException? error;
  final bool hasLoaded;

  const PulseIndexDataState({
    required this.method,
    this.snapshots = const <PulseIndexSnapshot>[],
    this.isLoading = false,
    this.isOffline = false,
    this.error,
    this.hasLoaded = false,
  });

  factory PulseIndexDataState.initial() =>
      PulseIndexDataState(method: kPulseIndexMethodV1, isLoading: true);

  bool get hasError => error != null;

  PulseIndexLoadStatus get status {
    if (isLoading) return PulseIndexLoadStatus.loading;
    if (isOffline) return PulseIndexLoadStatus.offline;
    if (hasError) return PulseIndexLoadStatus.error;
    return PulseIndexLoadStatus.loaded;
  }

  bool get canRetry => !isLoading && (isOffline || hasError);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseIndexDataState &&
          other.method == method &&
          _listEquals(other.snapshots, snapshots) &&
          other.isLoading == isLoading &&
          other.isOffline == isOffline &&
          other.error == error &&
          other.hasLoaded == hasLoaded);

  @override
  int get hashCode => Object.hash(
    method,
    Object.hashAll(snapshots),
    isLoading,
    isOffline,
    error,
    hasLoaded,
  );
}

bool _listEquals<T>(List<T> left, List<T> right) {
  if (identical(left, right)) return true;
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

/// Loads and exposes the active index method and latest published snapshots.
///
/// Race-safe: concurrent loads share one in-flight request, and results from a
/// superseded request/provider rebuild are ignored.
final pulseIndexControllerProvider =
    NotifierProvider<PulseIndexController, PulseIndexDataState>(
      PulseIndexController.new,
    );

class PulseIndexController extends Notifier<PulseIndexDataState> {
  late PulseIndexRemoteDataSource _dataSource;
  int _requestSeq = 0;
  int _activeRequestId = -1;
  Future<void>? _inFlight;

  @override
  PulseIndexDataState build() {
    // Watching the source means configuration/override changes rebuild the
    // controller and schedule a fresh load, discarding any stale in-flight
    // result from the previous build.
    _dataSource = ref.watch(pulseIndexRemoteDataSourceProvider);
    _activeRequestId = -1;
    _inFlight = null;
    final scheduledSeq = _requestSeq;
    Future<void>.microtask(() {
      if (!ref.mounted) return;
      if (_requestSeq != scheduledSeq || _inFlight != null) return;
      unawaited(load());
    });
    return PulseIndexDataState.initial();
  }

  /// Fetches the active method and latest snapshots, falling back to
  /// [kPulseIndexMethodV1] on offline/unavailable/error.
  Future<void> load() {
    final existing = _inFlight;
    if (existing != null) return existing;
    final requestId = ++_requestSeq;
    _activeRequestId = requestId;
    final future = _performLoad(requestId);
    _inFlight = future;
    future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    });
    return future;
  }

  /// Retries loading after an offline or error state.
  Future<void> retry() => load();

  Future<void> _performLoad(int requestId) async {
    if (!ref.mounted || requestId != _activeRequestId) return;
    state = PulseIndexDataState(
      method: state.method,
      snapshots: state.snapshots,
      isLoading: true,
      hasLoaded: state.hasLoaded,
    );

    final source = _dataSource;
    final methodFuture = _guard(source.fetchActiveMethod);
    final snapshotsFuture = _guard(() => source.fetchLatestSnapshots());

    final methodOutcome = await methodFuture;
    final snapshotsOutcome = await snapshotsFuture;

    if (!ref.mounted || requestId != _activeRequestId) return;

    PulseIndexMethod? fetchedMethod;
    List<PulseIndexSnapshot> fetchedSnapshots = const <PulseIndexSnapshot>[];
    var isOffline = false;
    PulseException? error;

    void consumeError(Object? rawError) {
      if (rawError == null) return;
      final mapped = mapSupabasePulseError(rawError);
      if (_isOfflineError(rawError) ||
          _offlineErrorCodes.contains(mapped.code)) {
        isOffline = true;
        return;
      }
      error ??= mapped;
    }

    if (methodOutcome.error != null) {
      consumeError(methodOutcome.error);
    } else if (methodOutcome.value != null) {
      fetchedMethod = methodOutcome.value;
    }

    if (snapshotsOutcome.error != null) {
      consumeError(snapshotsOutcome.error);
    } else {
      fetchedSnapshots = snapshotsOutcome.value ?? const <PulseIndexSnapshot>[];
    }

    // In an offline state the UI renders the bundled methodology mirror, so
    // expose the bundled v1 method even if a remote method row loaded before
    // another request failed with an offline error. Never label a remote
    // non-v1 version as bundled. Offline states also never expose snapshots.
    final effectiveMethod = isOffline
        ? kPulseIndexMethodV1
        : fetchedMethod ?? kPulseIndexMethodV1;
    final effectiveSnapshots = isOffline
        ? const <PulseIndexSnapshot>[]
        : _latestPeriodOnly(fetchedSnapshots);

    state = PulseIndexDataState(
      method: effectiveMethod,
      snapshots: effectiveSnapshots,
      isLoading: false,
      isOffline: isOffline,
      error: error,
      hasLoaded: true,
    );
  }

  /// Keeps only rows belonging to the newest `period_key` so state can never
  /// mix published weeks, mirroring the production data source contract.
  List<PulseIndexSnapshot> _latestPeriodOnly(
    List<PulseIndexSnapshot> snapshots,
  ) {
    if (snapshots.length < 2) return snapshots;
    var latestPeriod = snapshots.first.periodKey;
    for (final snapshot in snapshots.skip(1)) {
      if (snapshot.periodKey.compareTo(latestPeriod) > 0) {
        latestPeriod = snapshot.periodKey;
      }
    }
    return List<PulseIndexSnapshot>.unmodifiable(
      snapshots.where((snapshot) => snapshot.periodKey == latestPeriod),
    );
  }

  Future<({T? value, Object? error})> _guard<T>(
    Future<T> Function() action,
  ) async {
    try {
      return (value: await action(), error: null);
    } catch (error) {
      return (value: null, error: error);
    }
  }

  bool _isOfflineError(Object error) {
    if (error is CloudUnavailableException) return true;
    if (error is SyncException && _offlineErrorCodes.contains(error.code)) {
      return true;
    }
    if (error is PulseException && _offlineErrorCodes.contains(error.code)) {
      return true;
    }
    return false;
  }
}

const Set<String> _offlineErrorCodes = <String>{
  SyncErrorCode.cloudUnavailable,
  SyncErrorCode.networkUnavailable,
  SyncErrorCode.authRequired,
  SyncErrorCode.sessionExpired,
};
