import 'habit_models.dart';

/// Allowlisted habit icon keys (12 keys) per Spec 001.
const Set<String> kAllowedHabitIconKeys = {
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
};

/// Allowlisted semantic habit color keys (6 keys) per Spec 001.
const Set<String> kAllowedHabitColorKeys = {
  'ember',
  'ocean',
  'forest',
  'sunset',
  'violet',
  'slate',
};

/// Typed validation error thrown when domain input violates field constraints.
final class DomainValidationException implements Exception {
  /// Name of the offending input field (e.g. `'title'`, `'targetDaysPerWeek'`).
  final String field;

  /// Machine-readable error code (e.g. `'title_empty'`, `'invalid_icon_key'`).
  final String code;

  /// Human-readable validation message.
  final String message;

  const DomainValidationException(this.field, this.code, this.message);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DomainValidationException &&
            other.field == field &&
            other.code == code &&
            other.message == message);
  }

  @override
  int get hashCode => Object.hash(field, code, message);

  @override
  String toString() =>
      'DomainValidationException(field: $field, code: $code, message: $message)';
}

/// Typed exception thrown when an operation is invalid for a habit's lifecycle
/// state (for example, checking in on an archived or soft-deleted habit).
final class HabitStateException implements Exception {
  /// Machine-readable error code (e.g. `'habit_not_active'`).
  final String code;

  /// Human-readable explanation.
  final String message;

  const HabitStateException(this.code, [this.message = '']);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HabitStateException &&
            other.code == code &&
            other.message == message);
  }

  @override
  int get hashCode => Object.hash(code, message);

  @override
  String toString() => 'HabitStateException(code: $code, message: $message)';
}

/// Pure-Dart input validators and normalizers shared by repositories and
/// presentation forms.
abstract final class HabitValidation {
  /// Maximum trimmed length for a habit title.
  static const int maxTitleLength = 60;

  /// Maximum trimmed length for an optional habit description.
  static const int maxDescriptionLength = 200;

  /// Maximum trimmed length for an optional check-in note.
  static const int maxNoteLength = 280;

  /// Validates and returns a trimmed habit title (`1..60` characters).
  ///
  /// Throws [DomainValidationException] with code `'title_empty'` or
  /// `'title_too_long'`.
  static String validateTitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const DomainValidationException(
        'title',
        'title_empty',
        'Habit title is required.',
      );
    }
    if (trimmed.length > maxTitleLength) {
      throw const DomainValidationException(
        'title',
        'title_too_long',
        'Habit title must be at most $maxTitleLength characters.',
      );
    }
    return trimmed;
  }

  /// Validates and normalizes an optional habit description (`<= 200` chars).
  ///
  /// Empty or whitespace-only values are normalized to `null`. Throws
  /// [DomainValidationException] with code `'description_too_long'`.
  static String? validateDescription(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxDescriptionLength) {
      throw const DomainValidationException(
        'description',
        'description_too_long',
        'Description must be at most $maxDescriptionLength characters.',
      );
    }
    return trimmed;
  }

  /// Validates and normalizes an optional check-in note (`<= 280` chars).
  ///
  /// Empty or whitespace-only values are normalized to `null`. Throws
  /// [DomainValidationException] with code `'note_too_long'`.
  static String? validateNote(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxNoteLength) {
      throw const DomainValidationException(
        'note',
        'note_too_long',
        'Check-in note must be at most $maxNoteLength characters.',
      );
    }
    return trimmed;
  }

  /// Validates [targetDaysPerWeek] against [frequencyType].
  ///
  /// `daily` requires `7`; `weekly` requires `1..6`. Throws
  /// [DomainValidationException] with code `'invalid_target_days'`.
  static void validateTargetDays({
    required FrequencyType frequencyType,
    required int targetDaysPerWeek,
  }) {
    final isValid = switch (frequencyType) {
      FrequencyType.daily => targetDaysPerWeek == 7,
      FrequencyType.weekly => targetDaysPerWeek >= 1 && targetDaysPerWeek <= 6,
    };
    if (!isValid) {
      throw const DomainValidationException(
        'targetDaysPerWeek',
        'invalid_target_days',
        'Daily habits require 7 target days; weekly habits require 1 to 6.',
      );
    }
  }

  /// Validates that [iconKey] is in [kAllowedHabitIconKeys].
  ///
  /// Throws [DomainValidationException] with code `'invalid_icon_key'`.
  static String validateIconKey(String iconKey) {
    if (!kAllowedHabitIconKeys.contains(iconKey)) {
      throw DomainValidationException(
        'iconKey',
        'invalid_icon_key',
        'Unsupported icon key "$iconKey".',
      );
    }
    return iconKey;
  }

  /// Validates that [colorKey] is in [kAllowedHabitColorKeys].
  ///
  /// Throws [DomainValidationException] with code `'invalid_color_key'`.
  static String validateColorKey(String colorKey) {
    if (!kAllowedHabitColorKeys.contains(colorKey)) {
      throw DomainValidationException(
        'colorKey',
        'invalid_color_key',
        'Unsupported color key "$colorKey".',
      );
    }
    return colorKey;
  }
}
