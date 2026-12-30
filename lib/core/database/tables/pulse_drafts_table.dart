import 'package:drift/drift.dart';

/// Local-only encrypted autosave drafts for Social Pulse writings.
///
/// Never synced and never counted toward the weekly creation quota (D4).
@DataClassName('PulseDraftRow')
class PulseDrafts extends Table {
  @override
  String get tableName => 'pulse_drafts';

  TextColumn get id => text()();

  TextColumn get bodyCiphertext => text().named('body_ciphertext')();

  TextColumn get bodyNonce => text().named('body_nonce')();

  IntColumn get cipherVersion =>
      integer().named('cipher_version').withDefault(const Constant(1))();

  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}
