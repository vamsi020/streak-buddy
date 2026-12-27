import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Platform channel handled by `ios/Runner/AppDelegate.swift`.
@visibleForTesting
const databaseBackupChannel = MethodChannel('streak_buddy/database_backup');

const _databaseDirectoryName = 'streak_buddy';
const _databaseFileName = 'streak_buddy.sqlite';

String? _databasePath;

/// Resolves and creates the dedicated application-documents directory that
/// stores the SQLite database and any sidecars.
Future<String?> resolveNativeDatabasePath() async {
  final directory = await getApplicationDocumentsDirectory();
  _databasePath = await resolveDatabasePathInDocumentsDirectory(directory);
  return _databasePath;
}

/// Resolves `<documents>/streak_buddy/streak_buddy.sqlite` and ensures the
/// dedicated directory exists. Directory isolation lets iOS exclude the whole
/// database directory, covering SQLite sidecars created after open.
@visibleForTesting
Future<String> resolveDatabasePathInDocumentsDirectory(
  Directory documentsDirectory,
) async {
  final dbDirectory = Directory(
    p.join(documentsDirectory.path, _databaseDirectoryName),
  );
  await dbDirectory.create(recursive: true);
  return p.join(dbDirectory.path, _databaseFileName);
}

/// Paths argued to the native handler on iOS.
///
/// The dedicated database directory is first so the native side can create it
/// if needed and so directory-level backup exclusion covers `-journal`,
/// `-wal`, and `-shm` sidecars created later (SQLite runs in DELETE journal
/// mode, so the active rollback journal is `$path-journal`).
@visibleForTesting
List<String> databaseBackupExclusionPaths(String databasePath) {
  return List<String>.unmodifiable(<String>[
    p.dirname(databasePath),
    databasePath,
    '$databasePath-journal',
    '$databasePath-wal',
    '$databasePath-shm',
  ]);
}

@visibleForTesting
void debugSetDatabasePathForTesting(String? path) {
  _databasePath = path;
}

/// Excludes the SQLite directory and sidecars from iCloud backup on iOS.
///
/// Native channel absence (`MissingPluginException`) is degraded for tests and
/// unsupported embedders only; native `PlatformException` failures propagate
/// so backup-exclusion errors surface during database open.
Future<void> applyDatabaseBackupExclusion() async {
  final path = _databasePath;
  if (defaultTargetPlatform != TargetPlatform.iOS || path == null) return;
  try {
    await databaseBackupChannel.invokeMethod<void>('excludeFromBackup', {
      'paths': databaseBackupExclusionPaths(path),
    });
  } on MissingPluginException {
    // Unit tests and unsupported embedders still run; a native iOS build owns
    // the backup-exclusion side of the policy.
  }
}
