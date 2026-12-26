import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_date_clock.dart';

/// Provides the active [LocalDateClock] for calendar-date and UTC queries.
///
/// Override with [FakeLocalDateClock] in unit, repository, and widget tests.
final localDateClockProvider = Provider<LocalDateClock>((ref) {
  return const SystemLocalDateClock();
});
