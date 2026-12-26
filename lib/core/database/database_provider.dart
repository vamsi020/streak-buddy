import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Provides the singleton [AppDatabase] instance and closes it on disposal.
///
/// Override with `AppDatabase.forTesting(NativeDatabase.memory())` in tests.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
