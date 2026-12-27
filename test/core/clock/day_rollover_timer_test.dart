import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/day_rollover_timer.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/domain/models/local_date.dart';

void main() {
  testWidgets('DayRolloverTimer fires at the next local midnight', (
    tester,
  ) async {
    final nextMidnightLocal = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day + 1,
    );
    final justBeforeMidnight = nextMidnightLocal.subtract(
      const Duration(seconds: 1),
    );
    final clock = FakeLocalDateClock(
      today: LocalDate.fromDateTime(justBeforeMidnight),
      nowUtc: justBeforeMidnight.toUtc(),
    );

    var rollovers = 0;
    final timer = DayRolloverTimer(
      clock: clock,
      onRollover: () => rollovers += 1,
    );
    addTearDown(timer.dispose);
    timer.start();

    await tester.pump(const Duration(milliseconds: 500));
    expect(rollovers, 0);

    clock.setToday(
      LocalDate.fromDateTime(nextMidnightLocal),
      nowUtc: nextMidnightLocal.toUtc(),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(rollovers, 1);
    expect(clock.todayLocalDate(), LocalDate.fromDateTime(nextMidnightLocal));
  });
}
