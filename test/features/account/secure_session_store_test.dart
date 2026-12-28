import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/features/account/data/secure_session_store.dart';

final class _FakeFlutterSecureStorage extends Fake
    implements FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};
  final List<String> readKeys = <String>[];
  final List<String> writtenKeys = <String>[];
  final List<String> deletedKeys = <String>[];
  bool throwOnRead = false;
  bool throwOnWrite = false;
  bool throwOnDelete = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    readKeys.add(key);
    if (throwOnRead) {
      throw StateError('keystore read secret-token-leaked-here');
    }
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    writtenKeys.add(key);
    if (throwOnWrite) {
      throw StateError('keystore write user@example.com');
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deletedKeys.add(key);
    if (throwOnDelete) {
      throw StateError('keystore delete eyJhbGciOiJIUzI1NiJ9.a.b');
    }
    values.remove(key);
  }
}

void main() {
  group('FlutterSecureCloudSessionStore', () {
    test('uses exact key streak_buddy.cloud.session_v1', () async {
      final storage = _FakeFlutterSecureStorage();
      final store = FlutterSecureCloudSessionStore(storage: storage);

      expect(
        FlutterSecureCloudSessionStore.sessionStorageKey,
        equals('streak_buddy.cloud.session_v1'),
      );

      expect(await store.readSession(), isNull);
      await store.writeSession('{"access_token":"abc"}');
      expect(await store.readSession(), equals('{"access_token":"abc"}'));
      await store.clearSession();
      expect(await store.readSession(), isNull);

      expect(
        storage.readKeys,
        everyElement('streak_buddy.cloud.session_v1'),
      );
      expect(
        storage.writtenKeys,
        everyElement('streak_buddy.cloud.session_v1'),
      );
      expect(
        storage.deletedKeys,
        everyElement('streak_buddy.cloud.session_v1'),
      );
    });

    test('wraps storage failures without leaking underlying errors', () async {
      final storage = _FakeFlutterSecureStorage()
        ..throwOnRead = true
        ..throwOnWrite = true
        ..throwOnDelete = true;
      final store = FlutterSecureCloudSessionStore(storage: storage);

      await expectLater(
        store.readSession(),
        throwsA(
          isA<CloudSessionStorageException>().having(
            (e) => e.toString(),
            'toString',
            isNot(contains('secret-token-leaked-here')),
          ),
        ),
      );
      await expectLater(
        store.writeSession('{"access_token":"top-secret"}'),
        throwsA(
          isA<CloudSessionStorageException>().having(
            (e) => e.toString(),
            'toString',
            isNot(contains('user@example.com')),
          ),
        ),
      );
      await expectLater(
        store.clearSession(),
        throwsA(
          isA<CloudSessionStorageException>().having(
            (e) => e.toString(),
            'toString',
            isNot(contains('eyJhbGciOiJIUzI1NiJ9')),
          ),
        ),
      );
    });
  });

  group('InMemoryCloudSessionStore & SecureCloudLocalStorage', () {
    test('SecureCloudLocalStorage delegates exclusively to CloudSessionStore',
        () async {
      final store = InMemoryCloudSessionStore();
      final localStorage = SecureCloudLocalStorage(store);

      await localStorage.initialize();
      expect(await localStorage.hasAccessToken(), isFalse);
      expect(await localStorage.accessToken(), isNull);

      const sessionJson = '{"access_token":"tok_123","refresh_token":"ref_456"}';
      await localStorage.persistSession(sessionJson);
      expect(await localStorage.hasAccessToken(), isTrue);
      expect(await localStorage.accessToken(), equals(sessionJson));
      expect(store.storedSession, equals(sessionJson));

      await localStorage.removePersistedSession();
      expect(await localStorage.hasAccessToken(), isFalse);
      expect(store.storedSession, isNull);
      expect(store.readCount, greaterThan(0));
      expect(store.writeCount, equals(1));
      expect(store.clearCount, equals(1));
    });

    test('InMemoryCloudSessionStore supports fault injection', () async {
      final store = InMemoryCloudSessionStore(
        failOnRead: true,
        failOnWrite: true,
        failOnClear: true,
      );

      await expectLater(
        store.readSession(),
        throwsA(isA<CloudSessionStorageException>()),
      );
      await expectLater(
        store.writeSession('{}'),
        throwsA(isA<CloudSessionStorageException>()),
      );
      await expectLater(
        store.clearSession(),
        throwsA(isA<CloudSessionStorageException>()),
      );
    });
  });
}
