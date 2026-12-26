import '../models/habit_models.dart';
import 'badge_catalog.dart';

/// A newly earned milestone badge paired with the triggering [habitId].
final class BadgeUnlockCandidate {
  /// Catalog identifier from [BadgeCatalog].
  final String badgeId;

  /// Identifier of the habit that satisfied the unlock criterion, if any.
  final String? habitId;

  const BadgeUnlockCandidate({
    required this.badgeId,
    required this.habitId,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BadgeUnlockCandidate &&
            other.badgeId == badgeId &&
            other.habitId == habitId);
  }

  @override
  int get hashCode => Object.hash(badgeId, habitId);

  @override
  String toString() =>
      'BadgeUnlockCandidate(badgeId: $badgeId, habitId: $habitId)';
}

/// Pure-Dart evaluator that determines newly earned milestone badges across
/// all evaluated habits.
abstract final class BadgeEvaluator {
  /// Returns newly earned [BadgeUnlockCandidate]s in [BadgeCatalog.all] order,
  /// skipping any badge ID already present in [alreadyUnlockedBadgeIds].
  ///
  /// When multiple habits satisfy the same criterion simultaneously, habit IDs
  /// are inspected in lexicographical order so the returned `habitId` is
  /// deterministic regardless of map iteration order.
  static List<BadgeUnlockCandidate> evaluateNewUnlocks({
    required Map<String, StreakEvaluationResult> evaluationsByHabitId,
    required Set<String> alreadyUnlockedBadgeIds,
  }) {
    if (evaluationsByHabitId.isEmpty) {
      return const [];
    }

    final sortedHabitIds = evaluationsByHabitId.keys.toList()..sort();

    var totalCheckInsAcrossAllHabits = 0;
    String? firstCheckInHabitId;
    String? shieldSaverHabitId;

    for (final habitId in sortedHabitIds) {
      final result = evaluationsByHabitId[habitId]!;
      totalCheckInsAcrossAllHabits += result.snapshot.totalCheckIns;
      if (firstCheckInHabitId == null && result.snapshot.totalCheckIns >= 1) {
        firstCheckInHabitId = habitId;
      }
      if (shieldSaverHabitId == null && result.appliedShieldUsages.isNotEmpty) {
        shieldSaverHabitId = habitId;
      }
    }

    String? firstHabitWithLongestStreakAtLeast(int threshold) {
      for (final habitId in sortedHabitIds) {
        final result = evaluationsByHabitId[habitId]!;
        if (result.snapshot.longestStreak >= threshold) {
          return habitId;
        }
      }
      return null;
    }

    final unlocks = <BadgeUnlockCandidate>[];

    for (final badge in BadgeCatalog.all) {
      if (alreadyUnlockedBadgeIds.contains(badge.id)) {
        continue;
      }

      final String? triggeringHabitId = switch (badge.id) {
        BadgeCatalog.firstCheckIn =>
          totalCheckInsAcrossAllHabits >= 1 ? firstCheckInHabitId : null,
        BadgeCatalog.streak3 => firstHabitWithLongestStreakAtLeast(3),
        BadgeCatalog.streak7 => firstHabitWithLongestStreakAtLeast(7),
        BadgeCatalog.streak14 => firstHabitWithLongestStreakAtLeast(14),
        BadgeCatalog.streak30 => firstHabitWithLongestStreakAtLeast(30),
        BadgeCatalog.streak100 => firstHabitWithLongestStreakAtLeast(100),
        BadgeCatalog.shieldSaver => shieldSaverHabitId,
        _ => null,
      };

      if (triggeringHabitId != null) {
        unlocks.add(
          BadgeUnlockCandidate(
            badgeId: badge.id,
            habitId: triggeringHabitId,
          ),
        );
      }
    }

    return List<BadgeUnlockCandidate>.unmodifiable(unlocks);
  }
}
