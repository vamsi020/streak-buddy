import 'package:material_ui/material_ui.dart';

/// Metadata mapping an allowlisted `icon_key` to a rounded Material icon and
/// human-readable semantic label.
@immutable
final class HabitIconMeta {
  final String key;
  final IconData icon;
  final String semanticLabel;

  const HabitIconMeta({
    required this.key,
    required this.icon,
    required this.semanticLabel,
  });
}

/// Canonical 1:1 mapping of the 12 allowlisted `icon_key` values and ordered
/// `color_key` values defined by Spec 001 and the Design System domain.
abstract final class HabitIcons {
  /// Ordered list of all 12 allowlisted `icon_key` values.
  static const List<String> orderedKeys = [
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
  ];

  /// Ordered list of all 6 allowlisted `color_key` values.
  static const List<String> orderedColorKeys = [
    'ember',
    'ocean',
    'forest',
    'sunset',
    'violet',
    'slate',
  ];

  static const Map<String, HabitIconMeta> _catalog = {
    'flame': HabitIconMeta(
      key: 'flame',
      icon: Icons.local_fire_department_rounded,
      semanticLabel: 'Flame icon',
    ),
    'run': HabitIconMeta(
      key: 'run',
      icon: Icons.directions_run_rounded,
      semanticLabel: 'Running icon',
    ),
    'book': HabitIconMeta(
      key: 'book',
      icon: Icons.menu_book_rounded,
      semanticLabel: 'Book icon',
    ),
    'water': HabitIconMeta(
      key: 'water',
      icon: Icons.water_drop_rounded,
      semanticLabel: 'Water icon',
    ),
    'meditate': HabitIconMeta(
      key: 'meditate',
      icon: Icons.self_improvement_rounded,
      semanticLabel: 'Meditation icon',
    ),
    'gym': HabitIconMeta(
      key: 'gym',
      icon: Icons.fitness_center_rounded,
      semanticLabel: 'Gym icon',
    ),
    'code': HabitIconMeta(
      key: 'code',
      icon: Icons.code_rounded,
      semanticLabel: 'Coding icon',
    ),
    'sleep': HabitIconMeta(
      key: 'sleep',
      icon: Icons.bedtime_rounded,
      semanticLabel: 'Sleep icon',
    ),
    'bike': HabitIconMeta(
      key: 'bike',
      icon: Icons.directions_bike_rounded,
      semanticLabel: 'Cycling icon',
    ),
    'walk': HabitIconMeta(
      key: 'walk',
      icon: Icons.directions_walk_rounded,
      semanticLabel: 'Walking icon',
    ),
    'music': HabitIconMeta(
      key: 'music',
      icon: Icons.music_note_rounded,
      semanticLabel: 'Music icon',
    ),
    'journal': HabitIconMeta(
      key: 'journal',
      icon: Icons.edit_note_rounded,
      semanticLabel: 'Journal icon',
    ),
  };

  /// Returns the [HabitIconMeta] for [iconKey], falling back to `'flame'`.
  static HabitIconMeta metaFor(String iconKey) {
    return _catalog[iconKey] ?? _catalog['flame']!;
  }

  /// Returns the rounded Material [IconData] for [iconKey].
  static IconData iconFor(String iconKey) => metaFor(iconKey).icon;

  /// Returns the human-readable semantic label for [iconKey].
  static String labelFor(String iconKey) => metaFor(iconKey).semanticLabel;
}
