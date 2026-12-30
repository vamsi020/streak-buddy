import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/pulse/pulse_regions.dart';

void main() {
  group('pulseCountryDisplayName', () {
    test('maps GLOBAL and common ISO alpha-2 countries', () {
      expect(pulseCountryDisplayName('GLOBAL'), 'Global');
      expect(pulseCountryDisplayName('US'), 'United States');
      expect(pulseCountryDisplayName('IN'), 'India');
      expect(pulseCountryDisplayName('GB'), 'United Kingdom');
      expect(pulseCountryDisplayName('CA'), 'Canada');
      expect(pulseCountryDisplayName('AU'), 'Australia');
      expect(pulseCountryDisplayName('DE'), 'Germany');
      expect(pulseCountryDisplayName('JP'), 'Japan');
      expect(pulseCountryDisplayName('BR'), 'Brazil');
      expect(pulseCountryDisplayName('ZA'), 'South Africa');
    });

    test('is case-insensitive and falls back to uppercase code', () {
      expect(pulseCountryDisplayName('us'), 'United States');
      expect(pulseCountryDisplayName('in'), 'India');
      expect(pulseCountryDisplayName('zz'), 'ZZ');
      expect(pulseCountryDisplayName('QQ'), 'QQ');
      expect(pulseCountryDisplayName('  gb  '), 'United Kingdom');
      expect(pulseCountryDisplayName(''), '');
    });
  });

  group('pulseRegionDisplayName', () {
    test('maps required subdivisions', () {
      expect(pulseRegionDisplayName('US-CA'), 'California');
      expect(pulseRegionDisplayName('US-NY'), 'New York');
      expect(pulseRegionDisplayName('US-DC'), 'District of Columbia');
      expect(pulseRegionDisplayName('CA-ON'), 'Ontario');
      expect(pulseRegionDisplayName('CA-QC'), 'Quebec');
      expect(pulseRegionDisplayName('AU-NSW'), 'New South Wales');
      expect(pulseRegionDisplayName('AU-VIC'), 'Victoria');
      expect(pulseRegionDisplayName('IN-MH'), 'Maharashtra');
      expect(pulseRegionDisplayName('IN-KA'), 'Karnataka');
      expect(pulseRegionDisplayName('IN-DL'), 'Delhi');
      expect(pulseRegionDisplayName('IN-UP'), 'Uttar Pradesh');
      expect(pulseRegionDisplayName('GB-LND'), 'London');
      expect(pulseRegionDisplayName('GLOBAL'), 'Global');
    });

    test('maps all US states and DC', () {
      const usCodes = <String>[
        'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'FL', 'GA', //
        'HI', 'ID', 'IL', 'IN', 'IA', 'KS', 'KY', 'LA', 'ME', 'MD', //
        'MA', 'MI', 'MN', 'MS', 'MO', 'MT', 'NE', 'NV', 'NH', 'NJ', //
        'NM', 'NY', 'NC', 'ND', 'OH', 'OK', 'OR', 'PA', 'RI', 'SC', //
        'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV', 'WI', 'WY', //
        'DC',
      ];
      for (final code in usCodes) {
        final label = pulseRegionDisplayName('US-$code');
        expect(label, isNot('US-$code'), reason: 'US-$code should resolve');
        expect(label, isNotEmpty);
      }
    });

    test('is case-insensitive and falls back to the raw region code', () {
      expect(pulseRegionDisplayName('us-ca'), 'California');
      expect(pulseRegionDisplayName('in-mh'), 'Maharashtra');
      expect(pulseRegionDisplayName('XX-YY'), 'XX-YY');
      expect(pulseRegionDisplayName('UNKNOWN'), 'UNKNOWN');
      expect(pulseRegionDisplayName(''), '');
    });
  });

  group('pulseRegionRemainderDisplayLabel', () {
    test('uses the human-readable country name', () {
      expect(
        pulseRegionRemainderDisplayLabel('IN'),
        'Other areas in India',
      );
      expect(
        pulseRegionRemainderDisplayLabel('US'),
        'Other areas in United States',
      );
      expect(
        pulseRegionRemainderDisplayLabel('GB'),
        'Other areas in United Kingdom',
      );
      expect(
        pulseRegionRemainderDisplayLabel('ZZ'),
        'Other areas in ZZ',
      );
    });
  });
}
