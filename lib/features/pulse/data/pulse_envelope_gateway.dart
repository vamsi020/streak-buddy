import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import 'pulse_encryption_service.dart';
import 'pulse_remote_gateway.dart';

/// Owner-scoped remote gateway for `pulse_key_envelopes` (ADR 009).
///
/// Security invariants:
/// - Exchanges ONLY Argon2id-wrapped key envelopes — never plaintext DEKs,
///   recovery codes, or passphrases.
/// - Errors are mapped through [mapSupabasePulseError] so raw server payloads
///   or secrets are never surfaced in exceptions or logs.
abstract interface class PulseEnvelopeGateway {
  /// Fetches the authenticated user's wrapped DEK envelope, or `null` if none
  /// has been uploaded yet.
  Future<PulseKeyEnvelope?> fetchEnvelope();

  /// Inserts or updates the authenticated user's wrapped DEK envelope.
  Future<void> upsertEnvelope(PulseKeyEnvelope envelope);
}

/// No-network [PulseEnvelopeGateway] used when [CloudMode.unavailable].
final class UnavailablePulseEnvelopeGateway implements PulseEnvelopeGateway {
  const UnavailablePulseEnvelopeGateway();

  @override
  Future<PulseKeyEnvelope?> fetchEnvelope() async {
    throw const CloudUnavailableException();
  }

  @override
  Future<void> upsertEnvelope(PulseKeyEnvelope envelope) async {
    throw const CloudUnavailableException();
  }
}

/// Production [PulseEnvelopeGateway] backed by PostgREST SELECT/UPSERT on
/// `public.pulse_key_envelopes`, protected by owner-only RLS
/// (`auth.uid() = user_id`).
final class SupabasePulseEnvelopeGateway implements PulseEnvelopeGateway {
  static const String tableName = 'pulse_key_envelopes';
  static const String _selectColumns =
      'wrapped_dek_ciphertext,wrapped_dek_nonce,kdf_alg,kdf_params_json,'
      'kdf_salt,envelope_version';

  final supabase.SupabaseClient _client;

  const SupabasePulseEnvelopeGateway(this._client);

  String _requireUserId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw const PulseException(
        SyncErrorCode.authRequired,
        'Authentication is required.',
      );
    }
    return userId;
  }

  @override
  Future<PulseKeyEnvelope?> fetchEnvelope() async {
    final userId = _requireUserId();
    try {
      final row = await _client
          .from(tableName)
          .select(_selectColumns)
          .eq('user_id', userId)
          .maybeSingle();
      if (row == null) {
        return null;
      }
      return PulseKeyEnvelope.fromJson(
        <String, Object?>{
          for (final entry in row.entries) entry.key: entry.value,
        },
      );
    } on PulseCryptoException {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid Social Pulse key envelope.',
      );
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<void> upsertEnvelope(PulseKeyEnvelope envelope) async {
    final userId = _requireUserId();
    final payload = <String, Object?>{
      'user_id': userId,
      ...envelope.toJson(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _client.from(tableName).upsert(payload, onConflict: 'user_id');
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }
}

/// Deterministic in-memory [PulseEnvelopeGateway] test double.
final class FakePulseEnvelopeGateway implements PulseEnvelopeGateway {
  PulseKeyEnvelope? storedEnvelope;
  int fetchCount = 0;
  int upsertCount = 0;

  Object? nextFetchError;
  Object? nextUpsertError;

  FutureOr<PulseKeyEnvelope?> Function()? onFetch;
  FutureOr<void> Function(PulseKeyEnvelope envelope)? onUpsert;

  FakePulseEnvelopeGateway({this.storedEnvelope});

  @override
  Future<PulseKeyEnvelope?> fetchEnvelope() async {
    fetchCount++;
    final err = nextFetchError;
    if (err != null) {
      nextFetchError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onFetch;
    if (handler != null) {
      return await handler();
    }
    return storedEnvelope;
  }

  @override
  Future<void> upsertEnvelope(PulseKeyEnvelope envelope) async {
    upsertCount++;
    final err = nextUpsertError;
    if (err != null) {
      nextUpsertError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onUpsert;
    if (handler != null) {
      await handler(envelope);
    }
    storedEnvelope = envelope;
  }
}
