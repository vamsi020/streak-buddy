import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';

void main() {
  group('SupabaseConfig', () {
    test('defaults to unavailable when env defines are absent', () {
      final config = SupabaseConfig.fromEnvironment();
      expect(config.isConfigured, isFalse);
      expect(config.cloudMode, CloudMode.unavailable);
      expect(config.uri, isNull);
    });

    test('returns unavailable for empty, invalid, http, or missing-key values', () {
      const invalidCases = <SupabaseConfig>[
        SupabaseConfig(url: '', anonKey: 'anon-key'),
        SupabaseConfig(url: '   ', anonKey: 'anon-key'),
        SupabaseConfig(url: 'not-a-url', anonKey: 'anon-key'),
        SupabaseConfig(url: 'http://example.supabase.co', anonKey: 'anon-key'),
        SupabaseConfig(url: 'https://', anonKey: 'anon-key'),
        SupabaseConfig(url: 'https://example.supabase.co', anonKey: ''),
        SupabaseConfig(url: 'https://example.supabase.co', anonKey: '   '),
      ];

      for (final config in invalidCases) {
        expect(config.isConfigured, isFalse, reason: '$config');
        expect(config.cloudMode, CloudMode.unavailable, reason: '$config');
      }
    });

    test('returns available for valid https URL and non-empty key without echoing key', () {
      const secretLookingKey = 'public-anon-key-value-12345';
      const config = SupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: secretLookingKey,
      );

      expect(config.isConfigured, isTrue);
      expect(config.cloudMode, CloudMode.available);
      expect(config.uri, Uri.parse('https://example.supabase.co'));
      expect(config.toString(), isNot(contains(secretLookingKey)));
      expect(config.toString(), contains('example.supabase.co'));
    });
  });
}
