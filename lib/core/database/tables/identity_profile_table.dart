import 'package:drift/drift.dart';

/// Singleton local identity metadata row (`id = 'local'`).
///
/// Never stores the Ed25519 private key seed; the seed lives exclusively in
/// OS secure storage (`flutter_secure_storage`).
@DataClassName('IdentityProfileRow')
class IdentityProfiles extends Table {
  @override
  String get tableName => 'identity_profile';

  TextColumn get id => text()();

  TextColumn get anonymousId => text().named('anonymous_id')();

  TextColumn get publicKeyB64 => text().named('public_key_b64')();

  TextColumn get publicKeyFingerprint =>
      text().named('public_key_fingerprint')();

  TextColumn get displayHandle => text().named('display_handle')();

  TextColumn get disclosureAcknowledgedAt =>
      text().named('disclosure_acknowledged_at').nullable()();

  TextColumn get createdAt => text().named('created_at')();

  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}
