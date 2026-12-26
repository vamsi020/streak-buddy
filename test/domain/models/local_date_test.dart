import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/domain/models/local_date.dart';

void main() {
  group('LocalDate.parse', () {
    test('parses valid ISO-8601 calendar dates including leap days', () {
      expect(LocalDate.parse('2026-01-05'), LocalDate(2026, 1, 5));
      expect(LocalDate.parse('2024-02-29'), LocalDate(2024, 2, 29));
      expect(LocalDate.parse('2000-02-29'), LocalDate(2000, 2, 29));
      expect(LocalDate.parse('2026-12-31'), LocalDate(2026, 12, 31));
    });

    test('rejects invalid calendar dates with FormatException', () {
      const invalidDates = [
        '2026-02-30',
        '2025-02-29', // non-leap year
        '1900-02-29', // century non-leap year
        '2026-04-31',
        '2026-13-01',
        '2026-00-10',
        '2026-01-00',
        '0000-01-01',
      ];

      for (final input in invalidDates) {
        expect(
          () => LocalDate.parse(input),
          throwsA(isA<FormatException>()),
          reason: 'Expected FormatException for $input',
        );
      }
    });

    test('rejects non-strict formats with FormatException', () {
      const malformed = [
        '',
        '2026-1-5',
        '2026/01/05',
        '2026-01-05T00:00:00Z',
        ' 2026-01-05',
        '2026-01-05 ',
        '26-01-05',
        'abcd-ef-gh',
      ];

      for (final input in malformed) {
        expect(
          () => LocalDate.parse(input),
          throwsA(isA<FormatException>()),
          reason: 'Expected FormatException for "$input"',
        );
      }
    });
  });

  group('LocalDate constructor & formatting', () {
    test('rejects invalid calendar dates with ArgumentError', () {
      expect(() => LocalDate(2026, 2, 30), throwsArgumentError);
      expect(() => LocalDate(2025, 2, 29), throwsArgumentError);
      expect(() => LocalDate(2026, 0, 10), throwsArgumentError);
      expect(() => LocalDate(2026, 13, 1), throwsArgumentError);
      expect(() => LocalDate(0, 1, 1), throwsArgumentError);
      expect(() => LocalDate(10000, 1, 1), throwsArgumentError);
    });

    test('toIsoString and toString format with zero-padded YYYY-MM-DD', () {
      final date = LocalDate(2026, 3, 7);
      expect(date.toIsoString(), '2026-03-07');
      expect(date.toString(), '2026-03-07');
      expect(LocalDate(42, 1, 2).toIsoString(), '0042-01-02');
    });

    test('fromDateTime extracts calendar components', () {
      final dt = DateTime(2026, 7, 19, 23, 59, 59);
      expect(LocalDate.fromDateTime(dt), LocalDate(2026, 7, 19));
    });
  });

  group('LocalDate arithmetic', () {
    test('addDays crosses month, leap-year, and year boundaries', () {
      expect(LocalDate(2024, 2, 28).addDays(1), LocalDate(2024, 2, 29));
      expect(LocalDate(2024, 2, 29).addDays(1), LocalDate(2024, 3, 1));
      expect(LocalDate(2025, 2, 28).addDays(1), LocalDate(2025, 3, 1));
      expect(LocalDate(2025, 12, 31).addDays(1), LocalDate(2026, 1, 1));
      expect(LocalDate(2026, 1, 1).addDays(-1), LocalDate(2025, 12, 31));
      expect(LocalDate(2026, 6, 15).addDays(0), LocalDate(2026, 6, 15));
    });

    test('differenceInDays returns exact signed calendar day delta', () {
      expect(
        LocalDate(2026, 1, 10).differenceInDays(LocalDate(2026, 1, 7)),
        3,
      );
      expect(
        LocalDate(2026, 1, 7).differenceInDays(LocalDate(2026, 1, 10)),
        -3,
      );
      expect(
        LocalDate(2026, 1, 10).differenceInDays(LocalDate(2026, 1, 10)),
        0,
      );
      // 2024 is a leap year (366 days).
      expect(
        LocalDate(2025, 1, 1).differenceInDays(LocalDate(2024, 1, 1)),
        366,
      );
      // 2025 is a common year (365 days).
      expect(
        LocalDate(2026, 1, 1).differenceInDays(LocalDate(2025, 1, 1)),
        365,
      );
    });
  });

  group('LocalDate.isoWeekMonday', () {
    test('returns Monday of the ISO-8601 Mon-Sun week across year boundaries', () {
      // Week of Mon 2025-12-29 .. Sun 2026-01-04
      final expectedMonday = LocalDate(2025, 12, 29);
      expect(LocalDate(2025, 12, 29).isoWeekMonday(), expectedMonday); // Mon
      expect(LocalDate(2025, 12, 31).isoWeekMonday(), expectedMonday); // Wed
      expect(LocalDate(2026, 1, 1).isoWeekMonday(), expectedMonday); // Thu
      expect(LocalDate(2026, 1, 4).isoWeekMonday(), expectedMonday); // Sun

      // Next week starts Mon 2026-01-05
      expect(LocalDate(2026, 1, 5).isoWeekMonday(), LocalDate(2026, 1, 5));
    });

    test('handles leap-year week spanning Feb 29 into March', () {
      final expectedMonday = LocalDate(2024, 2, 26);
      expect(LocalDate(2024, 2, 29).isoWeekMonday(), expectedMonday); // Thu
      expect(LocalDate(2024, 3, 3).isoWeekMonday(), expectedMonday); // Sun
      expect(LocalDate(2024, 3, 4).isoWeekMonday(), LocalDate(2024, 3, 4));
    });
  });

  group('LocalDate equality and ordering', () {
    test('supports equality, hashCode, compareTo, and relational operators', () {
      final d1 = LocalDate(2026, 5, 10);
      final d1Copy = LocalDate.parse('2026-05-10');
      final d2 = LocalDate(2026, 5, 11);
      final d3 = LocalDate(2026, 6, 1);

      expect(d1, equals(d1Copy));
      expect(d1.hashCode, equals(d1Copy.hashCode));
      expect(d1 == d2, isFalse);

      expect(d1.compareTo(d1Copy), 0);
      expect(d1.compareTo(d2), lessThan(0));
      expect(d2.compareTo(d1), greaterThan(0));

      expect(d1 < d2, isTrue);
      expect(d1 <= d1Copy, isTrue);
      expect(d2 > d1, isTrue);
      expect(d3 >= d2, isTrue);

      final unsorted = [d3, d1, d2];
      unsorted.sort();
      expect(unsorted, [d1, d2, d3]);
    });
  });

  group('FakeLocalDateClock', () {
    test('returns configured dates and advances deterministically', () {
      final clock = FakeLocalDateClock(today: LocalDate(2026, 12, 31));
      expect(clock.todayLocalDate(), LocalDate(2026, 12, 31));
      expect(clock.nowUtc().isUtc, isTrue);

      clock.advanceDays(1);
      expect(clock.todayLocalDate(), LocalDate(2027, 1, 1));

      clock.setToday(LocalDate(2026, 2, 1));
      expect(clock.todayLocalDate(), LocalDate(2026, 2, 1));
    });
  });
}
