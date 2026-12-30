import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';

void main() {
  group('HabitKind wire contract', () {
    test('wire values and strict parsing round-trip', () {
      expect(HabitKind.standard.wireValue, 'standard');
      expect(HabitKind.reflection.wireValue, 'reflection');
      expect(HabitKind.fromWireValue('standard'), HabitKind.standard);
      expect(HabitKind.fromWireValue('reflection'), HabitKind.reflection);
      expect(HabitKind.standard.isReflection, isFalse);
      expect(HabitKind.reflection.isReflection, isTrue);
    });

    test('strict parser rejects unknown values', () {
      expect(
        () => HabitKind.fromWireValue('mindfulness'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('robust parseOrDefault falls back to standard for absent/unknown', () {
      expect(HabitKind.parseOrDefault('reflection'), HabitKind.reflection);
      expect(HabitKind.parseOrDefault('standard'), HabitKind.standard);
      expect(HabitKind.parseOrDefault(null), HabitKind.standard);
      expect(HabitKind.parseOrDefault(''), HabitKind.standard);
      expect(HabitKind.parseOrDefault('unknown'), HabitKind.standard);
      expect(HabitKind.parseOrDefault(7), HabitKind.standard);
    });

    test(
      'HabitConfig defaults habitKind to standard and preserves equality',
      () {
        const base = HabitConfig(
          id: 'h1',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        );
        const explicit = HabitConfig(
          id: 'h1',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
          habitKind: HabitKind.standard,
        );
        const reflection = HabitConfig(
          id: 'h1',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
          habitKind: HabitKind.reflection,
        );
        expect(base.habitKind, HabitKind.standard);
        expect(base, explicit);
        expect(base == reflection, isFalse);
        expect(base.hashCode, explicit.hashCode);
        expect(reflection.toString(), contains('habitKind: reflection'));
      },
    );
  });
}
