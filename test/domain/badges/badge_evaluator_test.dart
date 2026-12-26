import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/badges/badge_catalog.dart';
import 'package:streak_buddy/domain/badges/badge_evaluator.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';

StreakEvaluationResult _evalResult({
  int currentStreak = 0,
  int longestStreak = 0,
  int totalCheckIns = 0,
  List<ShieldUsageRecord> appliedShields = const [],
}) {
  return StreakEvaluationResult(
    snapshot: StreakSnapshot(
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      isCompletedToday: currentStreak > 0,
      weeklyProgressCount: 0,
      weeklyTarget: 7,
      effectiveWeeklyTarget: 7,
      shieldsRemaining: 1,
      streakStatus: currentStreak > 0
          ? StreakStatus.active
          : StreakStatus.broken,
      totalCheckIns: totalCheckIns,
    ),
    appliedShieldUsages: appliedShields,
    newlyAppliedShieldUsages: const [],
  );
}

void main() {
  group('BadgeCatalog', () {
    test('defines all 7 spec badges in canonical order', () {
      expect(BadgeCatalog.all.length, 7);
      expect(
        BadgeCatalog.all.map((b) => b.id).toList(),
        [
          'first_checkin',
          'streak_3',
          'streak_7',
          'streak_14',
          'streak_30',
          'streak_100',
          'shield_saver',
        ],
      );
      expect(
        BadgeCatalog.all.map((b) => b.title).toList(),
        [
          'First Step',
          'Momentum',
          'One Week Strong',
          'Fortnight Flame',
          'Monthly Master',
          'Centurion',
          'Shield Saver',
        ],
      );
      expect(BadgeCatalog.byId('streak_30')?.title, 'Monthly Master');
      expect(BadgeCatalog.byId('unknown_badge'), isNull);
    });
  });

  group('BadgeEvaluator.evaluateNewUnlocks', () {
    test('returns empty list when no habits or no qualifying stats exist', () {
      expect(
        BadgeEvaluator.evaluateNewUnlocks(
          evaluationsByHabitId: const {},
          alreadyUnlockedBadgeIds: const {},
        ),
        isEmpty,
      );

      expect(
        BadgeEvaluator.evaluateNewUnlocks(
          evaluationsByHabitId: {'h1': _evalResult()},
          alreadyUnlockedBadgeIds: const {},
        ),
        isEmpty,
      );
    });

    test('unlocks all 7 badges in catalog order when criteria are met', () {
      final unlocks = BadgeEvaluator.evaluateNewUnlocks(
        evaluationsByHabitId: {
          'h1': _evalResult(
            currentStreak: 100,
            longestStreak: 100,
            totalCheckIns: 100,
            appliedShields: [
              ShieldUsageRecord(
                coveredDate: LocalDate(2026, 3, 15),
                reason: ShieldUsageReason.missedDay,
              ),
            ],
          ),
        },
        alreadyUnlockedBadgeIds: const {},
      );

      expect(
        unlocks,
        const [
          BadgeUnlockCandidate(badgeId: 'first_checkin', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'streak_3', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'streak_7', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'streak_14', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'streak_30', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'streak_100', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'shield_saver', habitId: 'h1'),
        ],
      );
    });

    test('respects exact streak milestone thresholds (3, 7, 14, 30, 100)', () {
      List<String> idsForLongest(int longest) {
        return BadgeEvaluator.evaluateNewUnlocks(
          evaluationsByHabitId: {
            'h1': _evalResult(
              longestStreak: longest,
              totalCheckIns: longest,
            ),
          },
          alreadyUnlockedBadgeIds: const {},
        ).map((u) => u.badgeId).toList();
      }

      expect(idsForLongest(1), ['first_checkin']);
      expect(idsForLongest(2), ['first_checkin']);
      expect(idsForLongest(3), ['first_checkin', 'streak_3']);
      expect(idsForLongest(6), ['first_checkin', 'streak_3']);
      expect(idsForLongest(7), ['first_checkin', 'streak_3', 'streak_7']);
      expect(idsForLongest(14), [
        'first_checkin',
        'streak_3',
        'streak_7',
        'streak_14',
      ]);
      expect(idsForLongest(30), [
        'first_checkin',
        'streak_3',
        'streak_7',
        'streak_14',
        'streak_30',
      ]);
      expect(idsForLongest(100), [
        'first_checkin',
        'streak_3',
        'streak_7',
        'streak_14',
        'streak_30',
        'streak_100',
      ]);
    });

    test('is monotonically idempotent — skips already unlocked badge IDs', () {
      final unlocks = BadgeEvaluator.evaluateNewUnlocks(
        evaluationsByHabitId: {
          'h1': _evalResult(
            longestStreak: 14,
            totalCheckIns: 14,
            appliedShields: [
              ShieldUsageRecord(
                coveredDate: LocalDate(2026, 6, 1),
                reason: ShieldUsageReason.missedDay,
              ),
            ],
          ),
        },
        alreadyUnlockedBadgeIds: const {'first_checkin', 'streak_3', 'streak_7'},
      );

      expect(
        unlocks,
        const [
          BadgeUnlockCandidate(badgeId: 'streak_14', habitId: 'h1'),
          BadgeUnlockCandidate(badgeId: 'shield_saver', habitId: 'h1'),
        ],
      );
    });

    test('evaluates across multiple habits and selects deterministic habitId', () {
      // Insert in reverse lexicographical order to verify deterministic sorting.
      final unlocks = BadgeEvaluator.evaluateNewUnlocks(
        evaluationsByHabitId: {
          'habit-b': _evalResult(
            longestStreak: 7,
            totalCheckIns: 7,
            appliedShields: [
              ShieldUsageRecord(
                coveredDate: LocalDate(2026, 6, 1),
                reason: ShieldUsageReason.missedWeek,
              ),
            ],
          ),
          'habit-a': _evalResult(
            longestStreak: 3,
            totalCheckIns: 3,
          ),
        },
        alreadyUnlockedBadgeIds: const {},
      );

      expect(
        unlocks,
        const [
          BadgeUnlockCandidate(badgeId: 'first_checkin', habitId: 'habit-a'),
          BadgeUnlockCandidate(badgeId: 'streak_3', habitId: 'habit-a'),
          BadgeUnlockCandidate(badgeId: 'streak_7', habitId: 'habit-b'),
          BadgeUnlockCandidate(badgeId: 'shield_saver', habitId: 'habit-b'),
        ],
      );
    });
  });
}
