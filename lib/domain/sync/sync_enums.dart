import 'sync_errors.dart';

/// Wire-level entity families accepted by the transactional outbox and sync
/// protocol.
enum SyncEntityType {
  habit('habit'),
  habitPausePeriod('habit_pause_period'),
  checkIn('check_in'),
  shieldUsage('shield_usage'),
  badgeUnlock('badge_unlock'),
  profile('profile');

  const SyncEntityType(this.wireValue);

  /// Exact snake_case wire string stored in `sync_outbox.entity_type` and sent
  /// to `sync_push` / `sync_pull`.
  final String wireValue;

  /// Parses [value] into a [SyncEntityType].
  ///
  /// Throws [SyncException] with code [SyncErrorCode.unsupportedEntity] for
  /// unrecognized entity types.
  static SyncEntityType parse(String value) {
    for (final entity in values) {
      if (entity.wireValue == value) {
        return entity;
      }
    }
    throw SyncException(
      SyncErrorCode.unsupportedEntity,
      'Unsupported sync entity type.',
    );
  }
}

/// Wire-level mutation operation stored in `sync_outbox.operation` and sent to
/// `sync_push`.
enum SyncOperation {
  upsert('upsert'),
  delete('delete');

  const SyncOperation(this.wireValue);

  /// Exact lowercase wire string.
  final String wireValue;

  /// Parses [value] into a [SyncOperation].
  ///
  /// Throws [SyncException] with code [SyncErrorCode.invalidOperation] for
  /// unrecognized operations.
  static SyncOperation parse(String value) {
    for (final op in values) {
      if (op.wireValue == value) {
        return op;
      }
    }
    throw SyncException(
      SyncErrorCode.invalidOperation,
      'Unsupported sync operation.',
    );
  }
}

/// Local cloud account lifecycle state persisted in `cloud_account`.
enum AccountState {
  localOnly('local_only'),
  anonymousCloud('anonymous_cloud'),
  claimed('claimed');

  const AccountState(this.wireValue);

  /// Exact snake_case wire string persisted in SQLite `account_state`.
  final String wireValue;

  /// Parses [value] into an [AccountState].
  ///
  /// Throws [SyncException] with code [SyncErrorCode.invalidPayload] for
  /// unrecognized values.
  static AccountState parse(String value) {
    for (final state in values) {
      if (state.wireValue == value) {
        return state;
      }
    }
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid account state.',
    );
  }
}

/// Pseudonymous visibility tier for cloud profiles (ADR 007).
enum VisibilityTier {
  anonymous('anonymous'),
  public('public');

  const VisibilityTier(this.wireValue);

  /// Exact lowercase wire string stored in `cloud_account` and `profiles`.
  final String wireValue;

  /// Parses [value] into a [VisibilityTier].
  ///
  /// Throws [SyncException] with code [SyncErrorCode.invalidPayload] for
  /// unrecognized values.
  static VisibilityTier parse(String value) {
    for (final tier in values) {
      if (tier.wireValue == value) {
        return tier;
      }
    }
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid visibility tier.',
    );
  }
}
