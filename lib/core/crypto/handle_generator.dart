import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Deterministic public identifiers derived solely from a 32-byte Ed25519
/// public key (`sha256(publicKeyBytes)`).
final class DerivedPublicIdentity {
  /// `'anon_'` + first 16 lowercase hex chars of `sha256(publicKeyBytes)`
  /// (21 characters total).
  final String anonymousId;

  /// Standard base64url (no padding) of the 32-byte Ed25519 public key
  /// (43 characters).
  final String publicKeyB64;

  /// First 8 bytes of `sha256(publicKeyBytes)` formatted as uppercase
  /// `XXXX-XXXX-XXXX-XXXX` (19 characters).
  final String publicKeyFingerprint;

  /// Deterministic `<Adjective>-<Noun>-<4 UPPER HEX>` pseudonym derived from
  /// bytes `8..11` of `sha256(publicKeyBytes)`.
  final String displayHandle;

  const DerivedPublicIdentity({
    required this.anonymousId,
    required this.publicKeyB64,
    required this.publicKeyFingerprint,
    required this.displayHandle,
  });

  @override
  bool operator ==(Object other) =>
      other is DerivedPublicIdentity &&
      other.anonymousId == anonymousId &&
      other.publicKeyB64 == publicKeyB64 &&
      other.publicKeyFingerprint == publicKeyFingerprint &&
      other.displayHandle == displayHandle;

  @override
  int get hashCode => Object.hash(
    anonymousId,
    publicKeyB64,
    publicKeyFingerprint,
    displayHandle,
  );
}

/// Encodes [bytes] as unpadded URL-safe base64 (RFC 4648 section 5).
String base64UrlNoPadEncode(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Decodes an unpadded URL-safe base64 string into raw bytes.
///
/// Throws [FormatException] if [value] contains padding characters (`=`) or
/// invalid base64url characters.
Uint8List base64UrlNoPadDecode(String value) {
  if (value.isEmpty || value.contains('=')) {
    throw const FormatException(
      'Expected non-empty unpadded base64url string.',
    );
  }
  return base64Url.decode(base64Url.normalize(value));
}

/// Deterministic public identifier and handle generator per ADR 002.
abstract final class IdentityHandleGenerator {
  static final Sha256 _sha256 = Sha256();

  /// Fixed 64-entry adjective list indexed by byte 8 of `sha256(publicKey)`.
  static const List<String> adjectives = <String>[
    'Amber',
    'Arctic',
    'Bold',
    'Brave',
    'Bright',
    'Brisk',
    'Calm',
    'Cedar',
    'Clear',
    'Clever',
    'Cobalt',
    'Copper',
    'Coral',
    'Crisp',
    'Daring',
    'Dawn',
    'Eager',
    'Ember',
    'Fierce',
    'Fleet',
    'Frost',
    'Gentle',
    'Golden',
    'Grand',
    'Harbor',
    'Hardy',
    'Honest',
    'Indigo',
    'Iron',
    'Ivory',
    'Jade',
    'Keen',
    'Kind',
    'Lively',
    'Lucid',
    'Lunar',
    'Mighty',
    'Misty',
    'Nimble',
    'Noble',
    'Ochre',
    'Olive',
    'Opal',
    'Peak',
    'Pine',
    'Proud',
    'Quick',
    'Quiet',
    'Radiant',
    'Rapid',
    'River',
    'Rocky',
    'Scarlet',
    'Serene',
    'Silver',
    'Solar',
    'Solid',
    'Spark',
    'Steady',
    'Storm',
    'Sunny',
    'Swift',
    'Timber',
    'Vivid',
  ];

  /// Fixed 64-entry noun list indexed by byte 9 of `sha256(publicKey)`.
  static const List<String> nouns = <String>[
    'Acorn',
    'Anchor',
    'Arrow',
    'Badger',
    'Beacon',
    'Bison',
    'Breeze',
    'Brook',
    'Canyon',
    'Cedar',
    'Comet',
    'Condor',
    'Coral',
    'Crane',
    'Crest',
    'Dolphin',
    'Eagle',
    'Falcon',
    'Fern',
    'Finch',
    'Flame',
    'Forest',
    'Fox',
    'Glacier',
    'Grove',
    'Harbor',
    'Hawk',
    'Heron',
    'Horizon',
    'Jaguar',
    'Kestrel',
    'Lagoon',
    'Lark',
    'Lynx',
    'Maple',
    'Meadow',
    'Meteor',
    'Osprey',
    'Otter',
    'Owl',
    'Panther',
    'Peak',
    'Pebble',
    'Phoenix',
    'Puma',
    'Quartz',
    'Raven',
    'Reef',
    'Ridge',
    'River',
    'Robin',
    'Sequoia',
    'Spruce',
    'Starling',
    'Summit',
    'Swift',
    'Tiger',
    'Trail',
    'Valley',
    'Voyager',
    'Wave',
    'Willow',
    'Wolf',
    'Wren',
  ];

  /// Derives all public anonymous identifiers from a 32-byte Ed25519 public key.
  static Future<DerivedPublicIdentity> derive(List<int> publicKeyBytes) async {
    if (publicKeyBytes.length != 32) {
      throw ArgumentError.value(
        publicKeyBytes.length,
        'publicKeyBytes',
        'Ed25519 public key must be exactly 32 bytes.',
      );
    }

    final hash = await _sha256.hash(publicKeyBytes);
    final digest = hash.bytes;

    final lowerHex8 = _bytesToHex(digest.sublist(0, 8), uppercase: false);
    final upperHex8 = lowerHex8.toUpperCase();

    final anonymousId = 'anon_$lowerHex8';
    final publicKeyB64 = base64UrlNoPadEncode(publicKeyBytes);
    final publicKeyFingerprint =
        '${upperHex8.substring(0, 4)}-'
        '${upperHex8.substring(4, 8)}-'
        '${upperHex8.substring(8, 12)}-'
        '${upperHex8.substring(12, 16)}';

    final adjective = adjectives[digest[8] % adjectives.length];
    final noun = nouns[digest[9] % nouns.length];
    final suffix = _bytesToHex(digest.sublist(10, 12), uppercase: true);
    final displayHandle = '$adjective-$noun-$suffix';

    return DerivedPublicIdentity(
      anonymousId: anonymousId,
      publicKeyB64: publicKeyB64,
      publicKeyFingerprint: publicKeyFingerprint,
      displayHandle: displayHandle,
    );
  }

  static String _bytesToHex(List<int> bytes, {required bool uppercase}) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      final hex = byte.toRadixString(16).padLeft(2, '0');
      buffer.write(uppercase ? hex.toUpperCase() : hex);
    }
    return buffer.toString();
  }
}
