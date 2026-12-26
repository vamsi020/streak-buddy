import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/habit_validation.dart';

void main() {
  group('HabitValidation allowlists', () {
    test('defines exact 12 icon keys and 6 color keys from Spec 001', () {
      expect(kAllowedHabitIconKeys.length, 12);
      expect(
        kAllowedHabitIconKeys,
        containsAll(const [
          'flame',
          'run',
          'book',
          'water',
          'meditate',
          'gym',
          'code',
          'sleep',
          'bike',
          'walk',
          'music',
          'journal',
        ]),
      );

      expect(kAllowedHabitColorKeys.length, 6);
      expect(
        kAllowedHabitColorKeys,
        containsAll(const [
          'ember',
          'ocean',
          'forest',
          'sunset',
          'violet',
          'slate',
        ]),
      );
    });
  });

  group('HabitValidation validators', () {
    test('validateTitle trims valid input and rejects empty or >60 chars', () {
      expect(HabitValidation.validateTitle('  Morning Run  '), 'Morning Run');
      expect(HabitValidation.validateTitle('a' * 60), 'a' * 60);

      expect(
        () => HabitValidation.validateTitle('   '),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'title')
              .having((e) => e.code, 'code', 'title_empty'),
        ),
      );
      expect(
        () => HabitValidation.validateTitle('a' * 61),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'title')
              .having((e) => e.code, 'code', 'title_too_long'),
        ),
      );
    });

    test('validateDescription normalizes blank to null and rejects >200 chars', () {
      expect(HabitValidation.validateDescription(null), isNull);
      expect(HabitValidation.validateDescription('   '), isNull);
      expect(HabitValidation.validateDescription('  5km  '), '5km');
      expect(HabitValidation.validateDescription('a' * 200), 'a' * 200);

      expect(
        () => HabitValidation.validateDescription('a' * 201),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'description')
              .having((e) => e.code, 'code', 'description_too_long'),
        ),
      );
    });

    test('validateNote normalizes blank to null and rejects >280 chars', () {
      expect(HabitValidation.validateNote(null), isNull);
      expect(HabitValidation.validateNote('   '), isNull);
      expect(HabitValidation.validateNote('  Felt great!  '), 'Felt great!');
      expect(HabitValidation.validateNote('a' * 280), 'a' * 280);

      expect(
        () => HabitValidation.validateNote('a' * 281),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'note')
              .having((e) => e.code, 'code', 'note_too_long'),
        ),
      );
    });

    test('validateTargetDays enforces 7 for daily and 1..6 for weekly', () {
      expect(
        () => HabitValidation.validateTargetDays(
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
        returnsNormally,
      );
      for (var d = 1; d <= 6; d++) {
        expect(
          () => HabitValidation.validateTargetDays(
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: d,
          ),
          returnsNormally,
        );
      }

      for (final badDaily in [0, 1, 6, 8]) {
        expect(
          () => HabitValidation.validateTargetDays(
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: badDaily,
          ),
          throwsA(
            isA<DomainValidationException>()
                .having((e) => e.field, 'field', 'targetDaysPerWeek')
                .having((e) => e.code, 'code', 'invalid_target_days'),
          ),
        );
      }

      for (final badWeekly in [0, 7, 8, -1]) {
        expect(
          () => HabitValidation.validateTargetDays(
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: badWeekly,
          ),
          throwsA(
            isA<DomainValidationException>()
                .having((e) => e.field, 'field', 'targetDaysPerWeek')
                .having((e) => e.code, 'code', 'invalid_target_days'),
          ),
        );
      }
    });

    test('validateIconKey and validateColorKey enforce allowlists', () {
      expect(HabitValidation.validateIconKey('flame'), 'flame');
      expect(HabitValidation.validateColorKey('ember'), 'ember');

      expect(
        () => HabitValidation.validateIconKey('invalid_icon'),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'iconKey')
              .having((e) => e.code, 'code', 'invalid_icon_key'),
        ),
      );
      expect(
        () => HabitValidation.validateColorKey('neon_pink'),
        throwsA(
          isA<DomainValidationException>()
              .having((e) => e.field, 'field', 'colorKey')
              .having((e) => e.code, 'code', 'invalid_color_key'),
        ),
      );
    });

    test('HabitStateException supports code-only and code+message', () {
      const e1 = HabitStateException('habit_not_active');
      const e2 = HabitStateException('habit_not_active', 'Archived habit');
      expect(e1.code, 'habit_not_active');
      expect(e2.message, 'Archived habit');
    });
  });

  group('Enum wire value round-trips', () {
    test('FrequencyType, StreakStatus, and ShieldUsageReason round-trip', () {
      for (final value in FrequencyType.values) {
        expect(FrequencyType.fromWireValue(value.wireValue), value);
      }
      for (final value in StreakStatus.values) {
        expect(StreakStatus.fromWireValue(value.wireValue), value);
      }
      for (final value in ShieldUsageReason.values) {
        expect(ShieldUsageReason.fromWireValue(value.wireValue), value);
      }
      expect(ShieldUsageReason.missedDay.wireValue, 'missed_day');
      expect(ShieldUsageReason.missedWeek.wireValue, 'missed_week');
    });
  });
}
