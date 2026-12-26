import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const _channel = MethodChannel('streak_buddy/database_backup');

String? _databasePath;

Future<String?> resolveNativeDatabasePath() async {
  final directory = await getApplicationDocumentsDirectory();
  _databasePath = p.join(directory.path, 'streak_buddy.sqlite');
  return _databasePath;
}

Future<void> applyDatabaseBackupExclusion() async {
  final path = _databasePath;
  if (!Platform.isIOS || path == null) return;
  try {
    await _channel.invokeMethod<void>('excludeFromBackup', {
      'paths': [path, '$path-wal', '$path-shm'],
    });
  } on MissingPluginException {
    // Unit tests and unsupported embedders still run; a native iOS build owns
    // the backup-exclusion side of the policy.
  }
}
