import 'package:drift/drift.dart';

/// Singleton metadata row (`id = 'local'`) describing the local Pulse key
/// envelope without storing any DEK bytes or recovery secrets (ADR 009).
@DataClassName('PulseKeyEnvelopeMetaRow')
class PulseKeyEnvelopeMeta extends Table {
  @override
  String get tableName => 'pulse_key_envelope_meta';

  TextColumn get id => text().withDefault(const Constant('local'))();

  IntColumn get envelopeVersion => integer().named('envelope_version')();

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  IntColumn get hasRecoveryEnvelope =>
      integer().named('has_recovery_envelope')();

  TextColumn get syncedAt => text().named('synced_at').nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (has_recovery_envelope IN (0, 1))',
  ];
}
