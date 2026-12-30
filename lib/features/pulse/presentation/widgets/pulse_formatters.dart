import '../../../../domain/models/local_date.dart';
import '../../../../domain/pulse/pulse_contracts.dart';

const List<String> _kShortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats an integer with ASCII thousands separators (e.g. `10000` -> `10,000`).
String formatPulseCount(int value) {
  final isNegative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[i]);
  }
  return isNegative ? '-$buffer' : buffer.toString();
}

/// Human-readable label for a [PulseQuestionFamily].
String pulseFamilyLabel(PulseQuestionFamily family) {
  return switch (family) {
    PulseQuestionFamily.selfReflection => 'Self-reflection',
    PulseQuestionFamily.societal => 'Societal',
  };
}

/// Formats a UTC timestamp into a concise local date string (`Dec 28, 2026`).
String formatPulseDate(DateTime utcDateTime) {
  final local = utcDateTime.toLocal();
  final month = _kShortMonths[local.month - 1];
  return '$month ${local.day}, ${local.year}';
}

/// Formats a Monday ISO `week_key` (`YYYY-MM-DD`) into a calm week section
/// heading relative to [currentWeekKey].
String formatPulseWeekHeading(String weekKey, String currentWeekKey) {
  LocalDate monday;
  try {
    monday = LocalDate.parse(weekKey);
  } on FormatException {
    return 'Week of $weekKey';
  }
  final sunday = monday.addDays(6);
  final range = _formatDateRange(monday, sunday);

  if (weekKey == currentWeekKey) {
    return 'This week · $range';
  }

  try {
    final currentMonday = LocalDate.parse(currentWeekKey);
    if (monday == currentMonday.addDays(-7)) {
      return 'Previous week · $range';
    }
  } on FormatException {
    // Fall through to generic label.
  }

  return 'Week of $range';
}

String _formatDateRange(LocalDate start, LocalDate end) {
  final startMonth = _kShortMonths[start.month - 1];
  final endMonth = _kShortMonths[end.month - 1];
  if (start.year != end.year) {
    return '$startMonth ${start.day}, ${start.year} – '
        '$endMonth ${end.day}, ${end.year}';
  }
  if (start.month == end.month) {
    return '$startMonth ${start.day} – ${end.day}';
  }
  return '$startMonth ${start.day} – $endMonth ${end.day}';
}

/// Returns the deterministic local-only `pulse_drafts.id` for create mode.
///
/// Never contains `|` so it remains valid for [PulseAad.encodeString].
String pulseCreateDraftKey({String? questionId}) {
  if (questionId == null || questionId.isEmpty) {
    return 'draft:free';
  }
  return 'draft:q:$questionId';
}

/// Returns the deterministic local-only `pulse_drafts.id` for edit mode.
///
/// Never contains `|` so it remains valid for [PulseAad.encodeString].
String pulseEditDraftKey(String writingId) => 'draft:edit:$writingId';
