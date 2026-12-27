import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/database_backup_policy_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const databasePath =
      '/var/mobile/Containers/Data/Application/APP/Documents/streak_buddy/streak_buddy.sqlite';
  const databaseDirectory =
      '/var/mobile/Containers/Data/Application/APP/Documents/streak_buddy';

  setUp(() {
    debugDefaultTargetPlatformOverride = null;
    debugSetDatabasePathForTesting(null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(databaseBackupChannel, null);
    debugDefaultTargetPlatformOverride = null;
    debugSetDatabasePathForTesting(null);
  });

  test(
    'resolveDatabasePathInDocumentsDirectory creates the dedicated database directory',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('streak-db-path-');
      addTearDown(() => tempDir.delete(recursive: true));

      final path = await resolveDatabasePathInDocumentsDirectory(tempDir);

      expect(path, '${tempDir.path}/streak_buddy/streak_buddy.sqlite');
      expect(Directory('${tempDir.path}/streak_buddy').existsSync(), isTrue);
    },
  );

  test(
    'iOS channel payload argues dedicated directory plus -journal/-wal/-shm sidecars',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      debugSetDatabasePathForTesting(databasePath);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(databaseBackupChannel, (call) async {
            calls.add(call);
            return null;
          });

      await applyDatabaseBackupExclusion();

      expect(calls, hasLength(1));
      expect(calls.single.method, 'excludeFromBackup');
      final arguments = Map<String, Object?>.from(
        calls.single.arguments as Map<Object?, Object?>,
      );
      expect(arguments['paths'], <String>[
        databaseDirectory,
        databasePath,
        '$databasePath-journal',
        '$databasePath-wal',
        '$databasePath-shm',
      ]);
    },
  );

  test('non-iOS platforms do not invoke the backup exclusion channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    debugSetDatabasePathForTesting(databasePath);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(databaseBackupChannel, (call) async {
          calls.add(call);
          return null;
        });

    await applyDatabaseBackupExclusion();

    expect(calls, isEmpty);
  });

  test('missing native plugin handler is degraded without throwing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugSetDatabasePathForTesting(databasePath);

    await expectLater(applyDatabaseBackupExclusion(), completes);
  });

  test('native PlatformException propagates instead of silently degrading', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugSetDatabasePathForTesting(databasePath);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(databaseBackupChannel, (call) async {
          throw PlatformException(
            code: 'backup_exclusion_failed',
            message: 'simulated failure',
          );
        });

    await expectLater(
      applyDatabaseBackupExclusion(),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'backup_exclusion_failed',
        ),
      ),
    );
  });
}
