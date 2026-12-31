import 'package:drift/drift.dart';

/// Singleton local cloud-account state row (`id = 'local'`).
///
/// Tracks optional Supabase cloud sync state, pseudonymous visibility tier,
/// incremental pull cursor, and Claim Account idempotency key without ever
/// storing tokens, emails, or cryptographic seeds.
@DataClassName('CloudAccountRow')
class CloudAccount extends Table {
  @override
  String get tableName => 'cloud_account';

  TextColumn get id => text().withDefault(const Constant('local'))();

  TextColumn get userId => text().named('user_id').nullable()();

  /// Account-level primary pseudonym handle adopted/preserved by Claim or
  /// sign-in, persisted so it survives local reloads (never an email/token).
  TextColumn get primaryHandle => text().named('primary_handle').nullable()();

  TextColumn get accountState =>
      text().named('account_state').withDefault(const Constant('local_only'))();

  TextColumn get visibilityTier => text()
      .named('visibility_tier')
      .withDefault(const Constant('anonymous'))();

  IntColumn get lastPulledRev =>
      integer().named('last_pulled_rev').withDefault(const Constant(0))();

  /// Incremental cursor for `pulse_pull` (reset on disconnect or user switch).
  IntColumn get lastPulseRev =>
      integer().named('last_pulse_rev').withDefault(const Constant(0))();

  TextColumn get lastSyncedAt => text().named('last_synced_at').nullable()();

  /// Timestamp of the last committed Habit Groups snapshot (independent of
  /// Slice 2 incremental sync freshness).
  TextColumn get lastGroupsPulledAt =>
      text().named('last_groups_pulled_at').nullable()();

  TextColumn get lastSyncError => text().named('last_sync_error').nullable()();

  TextColumn get claimIdempotencyKey =>
      text().named('claim_idempotency_key').nullable()();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (account_state IN ('local_only', 'anonymous_cloud', 'claimed'))",
    "CHECK (visibility_tier IN ('anonymous', 'public'))",
  ];
}
