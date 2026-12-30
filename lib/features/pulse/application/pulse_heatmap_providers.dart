import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../data/pulse_heatmap_remote_data_source.dart';
import '../data/pulse_remote_gateway.dart';
import 'pulse_providers.dart';

/// Default heatmap window shown on `/pulse/heatmap` (design handoff: `30d`).
const PulseHeatmapWindow kPulseHeatmapDefaultWindow =
    PulseHeatmapWindow.thirtyDays;

/// Provides the [PulseHeatmapRemoteDataSource] for the social heatmap.
///
/// Returns [SupabasePulseHeatmapRemoteDataSource] only when cloud mode is
/// available and a Supabase client exists; otherwise returns
/// [UnavailablePulseHeatmapRemoteDataSource] and performs zero network I/O.
/// Override with [FakePulseHeatmapRemoteDataSource] in tests.
final pulseHeatmapRemoteDataSourceProvider =
    Provider<PulseHeatmapRemoteDataSource>((ref) {
      final config = ref.watch(supabaseConfigProvider);
      final client = ref.watch(supabaseClientProvider);
      if (config.cloudMode != CloudMode.available || client == null) {
        return const UnavailablePulseHeatmapRemoteDataSource();
      }
      return SupabasePulseHeatmapRemoteDataSource(client);
    });

/// Streams all cached catalog topics (including retired alias rows).
///
/// Watching [pulseTopicsProvider] starts the shared bundled-catalog seeding
/// pipeline offline and keeps this provider in sync with catalog pulls;
/// `watchAllTopics` additionally includes inactive alias rows so
/// [pulseHeatmapTopicDisplayLabel] can resolve retired topic IDs to their
/// canonical label (ADR 010).
final pulseHeatmapCatalogTopicsProvider = StreamProvider<List<PulseTopic>>((
  ref,
) {
  final activeTopics = ref.watch(pulseTopicsProvider).value;
  final repo = ref.watch(pulseCatalogRepositoryProvider);
  return repo.watchAllTopics().map(
    (allTopics) =>
        allTopics.isNotEmpty ? allTopics : activeTopics ?? const <PulseTopic>[],
  );
});

/// Resolves the canonical display label for [topicId] from the cached catalog.
///
/// Retired aliases resolve to the canonical topic's label; unknown IDs or an
/// unavailable catalog fall back to [topicId] (or the canonical ID when the
/// canonical row lacks a label).
final pulseHeatmapTopicLabelProvider = Provider.family<String, String>((
  ref,
  topicId,
) {
  final topics = ref.watch(pulseHeatmapCatalogTopicsProvider).value;
  if (topics == null || topics.isEmpty) {
    return pulseHeatmapTopicDisplayLabel(topicId, const <PulseTopic>[]);
  }
  return pulseHeatmapTopicDisplayLabel(topicId, topics);
});

/// Explicit load states for the heatmap controller.
enum PulseHeatmapLoadStatus { loading, loaded, offline, error }

/// Immutable heatmap query `(window, topicId)`.
final class PulseHeatmapQuery {
  final PulseHeatmapWindow window;
  final String? topicId;

  const PulseHeatmapQuery({required this.window, this.topicId});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapQuery &&
          other.window == window &&
          other.topicId == topicId);

  @override
  int get hashCode => Object.hash(window, topicId);

  @override
  String toString() =>
      'PulseHeatmapQuery(window: ${window.wireValue}, topicId: $topicId)';
}

/// Immutable state exposed by [PulseHeatmapController].
///
/// A loaded response with empty `cells` and `suppressedNotice == true` is a
/// legitimate loaded/suppressed state ([isSuppressedEmpty]); it is never
/// represented as zero counts or an error. Offline and error states carry a
/// safe, sanitized [errorMessage] and support [PulseHeatmapController.retry].
final class PulseHeatmapControllerState {
  final PulseHeatmapWindow window;
  final String? topicId;
  final PulseHeatmapLoadStatus status;

  /// Non-null only when [status] is [PulseHeatmapLoadStatus.loaded].
  final PulseHeatmapResponse? response;

  /// Safe machine code for offline/error states (`null` otherwise).
  final String? errorCode;

  /// Safe, non-identifying user-facing message for offline/error states.
  final String? errorMessage;

  const PulseHeatmapControllerState._({
    required this.window,
    required this.topicId,
    required this.status,
    required this.response,
    required this.errorCode,
    required this.errorMessage,
  });

  factory PulseHeatmapControllerState.loading({
    required PulseHeatmapWindow window,
    String? topicId,
  }) {
    return PulseHeatmapControllerState._(
      window: window,
      topicId: topicId,
      status: PulseHeatmapLoadStatus.loading,
      response: null,
      errorCode: null,
      errorMessage: null,
    );
  }

  factory PulseHeatmapControllerState.loaded({
    required PulseHeatmapWindow window,
    String? topicId,
    required PulseHeatmapResponse response,
  }) {
    return PulseHeatmapControllerState._(
      window: window,
      topicId: topicId,
      status: PulseHeatmapLoadStatus.loaded,
      response: response,
      errorCode: null,
      errorMessage: null,
    );
  }

  factory PulseHeatmapControllerState.offline({
    required PulseHeatmapWindow window,
    String? topicId,
    required String errorCode,
    required String errorMessage,
  }) {
    return PulseHeatmapControllerState._(
      window: window,
      topicId: topicId,
      status: PulseHeatmapLoadStatus.offline,
      response: null,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  factory PulseHeatmapControllerState.error({
    required PulseHeatmapWindow window,
    String? topicId,
    required String errorCode,
    required String errorMessage,
  }) {
    return PulseHeatmapControllerState._(
      window: window,
      topicId: topicId,
      status: PulseHeatmapLoadStatus.error,
      response: null,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  PulseHeatmapQuery get query =>
      PulseHeatmapQuery(window: window, topicId: topicId);

  bool get isLoading => status == PulseHeatmapLoadStatus.loading;

  bool get isLoaded => status == PulseHeatmapLoadStatus.loaded;

  bool get isOffline => status == PulseHeatmapLoadStatus.offline;

  bool get isError => status == PulseHeatmapLoadStatus.error;

  bool get canRetry => isOffline || isError;

  /// Whether the loaded response legitimately represents a suppressed/empty
  /// view (`suppressedNotice == true` or zero emitted cells).
  bool get isSuppressedEmpty {
    if (!isLoaded) return false;
    final data = response;
    if (data == null) return false;
    return data.suppressedNotice || data.cells.isEmpty;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapControllerState &&
          other.window == window &&
          other.topicId == topicId &&
          other.status == status &&
          other.response == response &&
          other.errorCode == errorCode &&
          other.errorMessage == errorMessage);

  @override
  int get hashCode =>
      Object.hash(window, topicId, status, response, errorCode, errorMessage);

  @override
  String toString() =>
      'PulseHeatmapControllerState(status: ${status.name}, '
      'window: ${window.wireValue}, topicId: $topicId, '
      'hasResponse: ${response != null}, errorCode: $errorCode)';
}

const Set<String> _offlineErrorCodes = <String>{
  SyncErrorCode.cloudUnavailable,
  SyncErrorCode.networkUnavailable,
  SyncErrorCode.authRequired,
  SyncErrorCode.sessionExpired,
};

/// Race-safe Social Pulse heatmap controller.
///
/// Invariants:
/// - Every request gets a monotonically increasing id; completions with a
///   stale id are ignored so rapid window/topic switches never let an older
///   response or error overwrite a newer query's state.
/// - No persisted heatmap cache is read or claimed; offline/error states
///   expose a truthful placeholder plus [retry].
/// - No state write occurs after disposal (`ref.mounted` guarded).
/// - Errors are sanitized through [mapSupabasePulseError]; raw server text is
///   never stored in state.
final class PulseHeatmapController
    extends Notifier<PulseHeatmapControllerState> {
  late PulseHeatmapRemoteDataSource _dataSource;
  PulseHeatmapWindow _window = kPulseHeatmapDefaultWindow;
  String? _topicId;
  int _requestId = 0;

  @override
  PulseHeatmapControllerState build() {
    _dataSource = ref.watch(pulseHeatmapRemoteDataSourceProvider);
    _window = kPulseHeatmapDefaultWindow;
    _topicId = null;
    // Invalidate any in-flight request from a previous build without resetting
    // the monotonic counter (resetting could collide with an older completion).
    final initialToken = ++_requestId;
    unawaited(
      Future<void>.microtask(() async {
        if (!ref.mounted || _requestId != initialToken) return;
        await _request(showLoading: false);
      }),
    );
    return PulseHeatmapControllerState.loading(window: _window);
  }

  /// Updates the requested time window and reloads when it changes.
  Future<void> setWindow(PulseHeatmapWindow window) {
    if (_window == window) {
      return Future<void>.value();
    }
    _window = window;
    return _request();
  }

  /// Updates the optional topic drill-down filter and reloads when it changes.
  ///
  /// Empty/whitespace topic IDs normalize to `null` (global heatmap).
  Future<void> setTopicId(String? topicId) {
    final normalized = _normalizeTopicId(topicId);
    if (_topicId == normalized) {
      return Future<void>.value();
    }
    _topicId = normalized;
    return _request();
  }

  /// Atomically updates both the time [window] and optional [topicId], then
  /// triggers a single reload when the query changes.
  ///
  /// Used by `/pulse/heatmap/:topicId` so mounting a drill-down (or `Try All
  /// time`) never fires an intermediate global/topic request. The same
  /// monotonic request-id guard as [setWindow]/[setTopicId] discards stale
  /// completions; whitespace topic IDs normalize to `null`.
  ///
  /// When [force] is true the query is reloaded even if it matches the current
  /// query (used on route mount so re-entering a screen refreshes stale
  /// in-memory data); request-id race safety is preserved.
  Future<void> setQuery({
    required PulseHeatmapWindow window,
    String? topicId,
    bool force = false,
  }) {
    final normalized = _normalizeTopicId(topicId);
    if (!force && _window == window && _topicId == normalized) {
      return Future<void>.value();
    }
    _window = window;
    _topicId = normalized;
    return _request();
  }

  /// Re-requests the current query after an offline or error state.
  Future<void> retry() => _request();

  String? _normalizeTopicId(String? topicId) {
    if (topicId == null) return null;
    final trimmed = topicId.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _request({bool showLoading = true}) async {
    if (!ref.mounted) return;
    final requestId = ++_requestId;
    final window = _window;
    final topicId = _topicId;
    if (showLoading) {
      state = PulseHeatmapControllerState.loading(
        window: window,
        topicId: topicId,
      );
    }
    try {
      final response = await _dataSource.fetchHeatmap(
        window: window,
        topicId: topicId,
      );
      if (!ref.mounted || requestId != _requestId) return;
      state = PulseHeatmapControllerState.loaded(
        window: window,
        topicId: topicId,
        response: response,
      );
    } catch (error) {
      if (!ref.mounted || requestId != _requestId) return;
      final mapped = mapSupabasePulseError(error);
      if (_offlineErrorCodes.contains(mapped.code)) {
        state = PulseHeatmapControllerState.offline(
          window: window,
          topicId: topicId,
          errorCode: mapped.code,
          errorMessage: _offlineMessageForCode(mapped.code),
        );
      } else {
        state = PulseHeatmapControllerState.error(
          window: window,
          topicId: topicId,
          errorCode: mapped.code,
          errorMessage: mapped.message,
        );
      }
    }
  }

  String _offlineMessageForCode(String code) {
    if (code == SyncErrorCode.authRequired ||
        code == SyncErrorCode.sessionExpired) {
      return 'Collective trends need a cloud connection.';
    }
    return 'Collective trends need a connection.';
  }
}

/// Provides the race-safe [PulseHeatmapController].
final pulseHeatmapControllerProvider =
    NotifierProvider<PulseHeatmapController, PulseHeatmapControllerState>(
      PulseHeatmapController.new,
    );
