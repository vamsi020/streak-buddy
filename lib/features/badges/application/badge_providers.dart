import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/database/database_provider.dart';
import '../../../domain/badges/badge_catalog.dart';
import '../data/badge_repository.dart';

/// Pairs a static [BadgeDefinition] from [BadgeCatalog] with its persisted
/// [BadgeUnlock] record (if unlocked).
final class BadgeWithStatus {
  final BadgeDefinition definition;
  final BadgeUnlock? unlock;

  const BadgeWithStatus({
    required this.definition,
    required this.unlock,
  });

  /// Whether the user has unlocked this milestone badge.
  bool get isUnlocked => unlock != null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BadgeWithStatus &&
            other.definition == definition &&
            other.unlock == unlock);
  }

  @override
  int get hashCode => Object.hash(definition, unlock);
}

/// Provides [BadgeRepository] wired to [appDatabaseProvider] and
/// [localDateClockProvider].
final badgeRepositoryProvider = Provider<BadgeRepository>((ref) {
  return BadgeRepository(
    database: ref.watch(appDatabaseProvider),
    clock: ref.watch(localDateClockProvider),
  );
});

/// Streams all unlocked milestone badges ordered by `unlocked_at ASC`.
final unlockedBadgesProvider = StreamProvider<List<BadgeUnlock>>((ref) {
  return ref.watch(badgeRepositoryProvider).watchUnlockedBadges();
});

/// Exposes all 7 catalog badges in canonical order with their unlocked status.
final badgesWithStatusProvider = FutureProvider<List<BadgeWithStatus>>((
  ref,
) async {
  final unlocks = await ref.watch(unlockedBadgesProvider.future);
  final unlocksById = <String, BadgeUnlock>{
    for (final unlock in unlocks) unlock.badgeId: unlock,
  };

  return List<BadgeWithStatus>.unmodifiable([
    for (final definition in BadgeCatalog.all)
      BadgeWithStatus(
        definition: definition,
        unlock: unlocksById[definition.id],
      ),
  ]);
});
