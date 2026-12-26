import 'database_backup_policy_unsupported.dart'
    if (dart.library.io) 'database_backup_policy_io.dart';

/// Resolves the native SQLite file path. Web targets use WASM storage.
Future<String?> nativeDatabasePath() => resolveNativeDatabasePath();

/// Applies platform backup exclusion after Drift has successfully opened.
Future<void> excludeApplicationDataFromBackup() =>
    applyDatabaseBackupExclusion();
