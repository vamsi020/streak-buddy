import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/domain/sync/sync_errors.dart';
import 'package:streak_buddy/features/account/data/account_data_providers.dart';
import 'package:streak_buddy/features/account/data/auth_gateway.dart';
import 'package:streak_buddy/features/account/data/secure_session_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

supabase.Session _makeSession({
  String userId = 'user-1',
  String accessToken = 'eyJhbGciOiJIUzI1NiJ9.payload.sig',
  bool isAnonymous = true,
}) {
  return supabase.Session(
    accessToken: accessToken,
    refreshToken: 'refresh-token-1',
    tokenType: 'bearer',
    expiresIn: 3600,
    user: supabase.User(
      id: userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-12-27T00:00:00.000Z',
      isAnonymous: isAnonymous,
    ),
  );
}

final class _FakeGoTrueClient extends Fake implements supabase.GoTrueClient {
  final StreamController<supabase.AuthState> controller =
      StreamController<supabase.AuthState>.broadcast();

  supabase.Session? session;
  int signOutCalls = 0;
  supabase.SignOutScope? lastSignOutScope;
  supabase.Session? nextAnonymousSession;
  supabase.Session? nextVerifySession;
  supabase.Session? nextRecoveredSession;
  Object? nextRecoverError;
  Object? nextSignOutError;

  @override
  supabase.Session? get currentSession => session;

  @override
  Stream<supabase.AuthState> get onAuthStateChange => controller.stream;

  @override
  Future<supabase.AuthResponse> signInAnonymously({
    Map<String, dynamic>? data,
    String? captchaToken,
  }) async {
    final next = nextAnonymousSession ?? _makeSession();
    session = next;
    controller.add(supabase.AuthState(supabase.AuthChangeEvent.signedIn, next));
    return supabase.AuthResponse(session: next, user: next.user);
  }

  @override
  Future<supabase.AuthResponse> verifyOTP({
    String? email,
    String? phone,
    String? token,
    required supabase.OtpType type,
    String? redirectTo,
    String? captchaToken,
    String? tokenHash,
  }) async {
    final next = nextVerifySession ??
        _makeSession(userId: 'claimed-1', isAnonymous: false);
    session = next;
    controller.add(supabase.AuthState(supabase.AuthChangeEvent.signedIn, next));
    return supabase.AuthResponse(session: next, user: next.user);
  }

  @override
  Future<supabase.AuthResponse> recoverSession(String jsonStr) async {
    final err = nextRecoverError;
    if (err != null) {
      nextRecoverError = null;
      throw err;
    }
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final recovered = nextRecoveredSession ??
        supabase.Session.fromJson(decoded) ??
        _makeSession();
    session = recovered;
    controller.add(
      supabase.AuthState(supabase.AuthChangeEvent.tokenRefreshed, recovered),
    );
    return supabase.AuthResponse(session: recovered, user: recovered.user);
  }

  @override
  Future<void> signOut({
    supabase.SignOutScope scope = supabase.SignOutScope.local,
  }) async {
    signOutCalls++;
    lastSignOutScope = scope;
    final err = nextSignOutError;
    if (err != null) {
      nextSignOutError = null;
      throw err;
    }
    session = null;
    controller.add(
      const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
    );
  }

  @override
  Future<void> dispose() => controller.close();
}

void main() {
  group('CloudAuthSession', () {
    test('toString never exposes accessToken', () {
      const secretJwt = 'eyJhbGciOiJIUzI1NiJ9.payload.signature';
      final session = CloudAuthSession(
        userId: 'user-123',
        accessToken: secretJwt,
        isAnonymous: false,
        expiresAt: DateTime.utc(2027, 1, 1),
      );
      final text = session.toString();
      expect(text, contains('user-123'));
      expect(text, isNot(contains(secretJwt)));
      expect(text, isNot(contains('accessToken')));
    });
  });

  group('mapSupabaseAuthError', () {
    test('sanitizes emails, JWTs, and bearer tokens', () {
      final err = supabase.AuthApiException(
        'Failed for alice@example.com with Bearer secret_token_123 and '
        'eyJhbGciOiJIUzI1NiJ9.abc.def',
        statusCode: '401',
        code: 'session_expired',
      );
      final mapped = mapSupabaseAuthError(err);
      expect(mapped.code, equals(SyncErrorCode.sessionExpired));
      final output = mapped.toString();
      expect(output, isNot(contains('alice@example.com')));
      expect(output, isNot(contains('secret_token_123')));
      expect(output, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    });

    test('maps auth missing, otp expired, and network errors accurately', () {
      expect(
        mapSupabaseAuthError(supabase.AuthSessionMissingException()).code,
        equals(SyncErrorCode.authRequired),
      );
      expect(
        mapSupabaseAuthError(
          const supabase.AuthApiException(
            'OTP expired',
            statusCode: '401',
            code: 'otp_expired',
          ),
        ).code,
        equals(SyncErrorCode.invalidToken),
      );
      expect(
        mapSupabaseAuthError(
          supabase.AuthRetryableFetchException(message: 'offline'),
        ).code,
        equals(SyncErrorCode.networkUnavailable),
      );
      expect(
        mapSupabaseAuthError(const SocketException('unreachable')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
      expect(
        mapSupabaseAuthError(http.ClientException('Failed to fetch')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
      expect(
        mapSupabaseAuthError(TimeoutException('timeout')).code,
        equals(SyncErrorCode.networkUnavailable),
      );
    });
  });

  group('UnavailableAuthGateway & providers', () {
    test('returns UnavailableAuthGateway and null client when unconfigured',
        () async {
      final container = ProviderContainer(
        overrides: [
          supabaseConfigProvider.overrideWithValue(
            const SupabaseConfig(url: '', anonKey: ''),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(supabaseClientProvider), isNull);
      final gateway = container.read(authGatewayProvider);
      expect(gateway, isA<UnavailableAuthGateway>());
      expect(await gateway.restoreSession(), isNull);
      expect(gateway.currentSession(), isNull);
      expect(gateway.isAnonymousSession, isFalse);
      expect(await gateway.sessionChanges.isEmpty, isTrue);

      await expectLater(
        gateway.signInAnonymously(),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        gateway.requestEmailOtp('user@example.com'),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        gateway.verifyEmailOtp(email: 'user@example.com', code: '123456'),
        throwsA(isA<CloudUnavailableException>()),
      );
      await expectLater(
        gateway.signOut(),
        throwsA(isA<CloudUnavailableException>()),
      );
    });
  });

  group('FakeAuthGateway', () {
    test('supports anonymous sign-in, OTP verification, stream, and sign-out',
        () async {
      final fake = FakeAuthGateway();
      addTearDown(fake.dispose);

      final emitted = <CloudAuthSession?>[];
      final sub = fake.sessionChanges.listen(emitted.add);
      addTearDown(sub.cancel);

      final anon = await fake.signInAnonymously();
      expect(anon.isAnonymous, isTrue);
      expect(fake.isAnonymousSession, isTrue);
      expect(fake.currentSession(), equals(anon));

      await fake.requestEmailOtp('alice@example.com');
      final claimed = await fake.verifyEmailOtp(
        email: 'alice@example.com',
        code: '654321',
      );
      expect(claimed.isAnonymous, isFalse);
      expect(fake.isAnonymousSession, isFalse);

      await fake.signOut();
      expect(fake.currentSession(), isNull);

      await Future<void>.delayed(Duration.zero);
      expect(emitted, equals([anon, claimed, null]));
    });

    test('supports failure injection with sanitized AuthException', () async {
      final fake = FakeAuthGateway();
      addTearDown(fake.dispose);

      fake.nextVerifyOtpError = const supabase.AuthApiException(
        'Invalid code for bob@example.com',
        statusCode: '401',
        code: 'otp_expired',
      );

      await expectLater(
        fake.verifyEmailOtp(email: 'bob@example.com', code: '000000'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', SyncErrorCode.invalidToken)
              .having(
                (e) => e.toString(),
                'toString',
                isNot(contains('bob@example.com')),
              ),
        ),
      );
    });
  });

  group('SupabaseAuthGateway persistence, listener safety & rollback', () {
    test('persists session and restores it across a fresh gateway instance',
        () async {
      final store = InMemoryCloudSessionStore();
      final auth1 = _FakeGoTrueClient();
      final gw1 = SupabaseAuthGateway.fromAuth(auth1, sessionStore: store);

      final created = await gw1.signInAnonymously();
      expect(store.storedSession, isNotNull);
      await gw1.dispose();
      await auth1.dispose();

      final auth2 = _FakeGoTrueClient();
      final gw2 = SupabaseAuthGateway.fromAuth(auth2, sessionStore: store);
      addTearDown(() async {
        await gw2.dispose();
        await auth2.dispose();
      });

      final restored = await gw2.restoreSession();
      expect(restored, isNotNull);
      expect(restored!.userId, equals(created.userId));
      expect(restored.accessToken, equals(created.accessToken));
      expect(restored.isAnonymous, isTrue);
      expect(gw2.currentSession(), equals(restored));
    });

    test('clears expired persisted session and preserves on network error',
        () async {
      final store = InMemoryCloudSessionStore(
        initialSession: jsonEncode(_makeSession().toJson()),
      );
      final auth = _FakeGoTrueClient();
      final gw = SupabaseAuthGateway.fromAuth(auth, sessionStore: store);
      addTearDown(() async {
        await gw.dispose();
        await auth.dispose();
      });

      auth.nextRecoverError = supabase.AuthRetryableFetchException(
        message: 'offline',
      );
      await expectLater(
        gw.restoreSession(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.networkUnavailable,
          ),
        ),
      );
      expect(store.storedSession, isNotNull);

      auth.nextRecoverError = const supabase.AuthApiException(
        'expired',
        statusCode: '401',
        code: 'session_expired',
      );
      expect(await gw.restoreSession(), isNull);
      expect(store.storedSession, isNull);
    });

    test('swallows keystore faults in onAuthStateChange without uncaught errors',
        () async {
      final uncaught = <Object>[];
      await runZonedGuarded(
        () async {
          final store = InMemoryCloudSessionStore(
            failOnWrite: true,
            failOnClear: true,
          );
          final auth = _FakeGoTrueClient();
          final gw = SupabaseAuthGateway.fromAuth(auth, sessionStore: store);

          auth.controller.add(
            supabase.AuthState(
              supabase.AuthChangeEvent.tokenRefreshed,
              _makeSession(),
            ),
          );
          auth.controller.add(
            const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
          );

          await Future<void>.delayed(Duration.zero);
          await gw.dispose();
          await auth.dispose();
        },
        (error, stackTrace) {
          uncaught.add(error);
        },
      );
      expect(uncaught, isEmpty);
    });

    test('rolls back local session when writeSession fails on sign-in & OTP',
        () async {
      final store = InMemoryCloudSessionStore(failOnWrite: true);
      final auth = _FakeGoTrueClient();
      final gw = SupabaseAuthGateway.fromAuth(auth, sessionStore: store);
      addTearDown(() async {
        await gw.dispose();
        await auth.dispose();
      });

      await expectLater(
        gw.signInAnonymously(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.internalError,
          ),
        ),
      );
      expect(auth.signOutCalls, equals(1));
      expect(auth.lastSignOutScope, equals(supabase.SignOutScope.local));
      expect(auth.currentSession, isNull);

      await expectLater(
        gw.verifyEmailOtp(email: 'alice@example.com', code: '123456'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.internalError,
          ),
        ),
      );
      expect(auth.signOutCalls, equals(2));
      expect(auth.currentSession, isNull);
    });
  });
}
