import 'dart:async';

import 'local_date_clock.dart';

/// Fires [onRollover] at each upcoming device-local midnight according to
/// [clock], then reschedules for the following midnight.
///
/// UI screens use this to refresh snapshots whose `todayLocalDate` inputs
/// change while the app stays foregrounded across midnight. Tests can drive
/// the callback deterministically by advancing a `FakeLocalDateClock` and
/// pumping past the scheduled timer delay.
class DayRolloverTimer {
  final LocalDateClock clock;
  final void Function() onRollover;

  Timer? _timer;
  bool _disposed = false;

  DayRolloverTimer({
    required this.clock,
    required this.onRollover,
  });

  /// Schedules the next midnight rollover callback.
  void start() {
    if (_disposed) return;
    _scheduleNext();
  }

  void _scheduleNext() {
    if (_disposed) return;
    final localNow = clock.nowUtc().toLocal();
    final nextMidnight = DateTime(
      localNow.year,
      localNow.month,
      localNow.day + 1,
    );
    var delay = nextMidnight.difference(localNow);
    if (delay <= Duration.zero) {
      delay = const Duration(seconds: 1);
    }
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (_disposed) return;
      onRollover();
      _scheduleNext();
    });
  }

  /// Cancels any pending rollover timer.
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
