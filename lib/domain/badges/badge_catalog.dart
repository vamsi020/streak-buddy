/// Immutable metadata describing a milestone badge in [BadgeCatalog].
final class BadgeDefinition {
  /// Stable catalog identifier persisted in `badge_unlocks.badge_id`.
  final String id;

  /// Human-readable display title.
  final String title;

  /// Clear unlock criterion description shown in the Badges UI.
  final String description;

  const BadgeDefinition({
    required this.id,
    required this.title,
    required this.description,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BadgeDefinition &&
            other.id == id &&
            other.title == title &&
            other.description == description);
  }

  @override
  int get hashCode => Object.hash(id, title, description);

  @override
  String toString() =>
      'BadgeDefinition(id: $id, title: $title, description: $description)';
}

/// Static catalog of all Slice 1 milestone badges in canonical display order.
abstract final class BadgeCatalog {
  static const String firstCheckIn = 'first_checkin';
  static const String streak3 = 'streak_3';
  static const String streak7 = 'streak_7';
  static const String streak14 = 'streak_14';
  static const String streak30 = 'streak_30';
  static const String streak100 = 'streak_100';
  static const String shieldSaver = 'shield_saver';

  /// Ordered list of all 7 milestone badges defined by Spec 001.
  static const List<BadgeDefinition> all = [
    BadgeDefinition(
      id: firstCheckIn,
      title: 'First Step',
      description: 'Complete your first habit check-in.',
    ),
    BadgeDefinition(
      id: streak3,
      title: 'Momentum',
      description: 'Reach a 3-day or 3-week streak on any habit.',
    ),
    BadgeDefinition(
      id: streak7,
      title: 'One Week Strong',
      description: 'Reach a 7-day or 7-week streak on any habit.',
    ),
    BadgeDefinition(
      id: streak14,
      title: 'Fortnight Flame',
      description: 'Reach a 14-day or 14-week streak on any habit.',
    ),
    BadgeDefinition(
      id: streak30,
      title: 'Monthly Master',
      description: 'Reach a 30-day or 30-week streak on any habit.',
    ),
    BadgeDefinition(
      id: streak100,
      title: 'Centurion',
      description: 'Reach a 100-day or 100-week streak on any habit.',
    ),
    BadgeDefinition(
      id: shieldSaver,
      title: 'Shield Saver',
      description: 'Have a streak shield automatically protect your streak.',
    ),
  ];

  /// Looks up a [BadgeDefinition] by [id], returning `null` if unknown.
  static BadgeDefinition? byId(String id) {
    for (final badge in all) {
      if (badge.id == id) return badge;
    }
    return null;
  }
}
