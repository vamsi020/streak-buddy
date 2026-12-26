import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// 12-option icon picker grid mapping all allowlisted `icon_key` values with
/// `>= 48x48dp` touch targets, semantic labels, and non-color selection state.
class SbIconPickerGrid extends StatelessWidget {
  final String selectedIconKey;
  final String accentColorKey;
  final ValueChanged<String>? onSelected;

  const SbIconPickerGrid({
    super.key,
    required this.selectedIconKey,
    required this.accentColorKey,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final accent = colors.habitAccent(accentColorKey);

    return Wrap(
      spacing: spacing.sm,
      runSpacing: spacing.sm,
      children: [
        for (final iconKey in HabitIcons.orderedKeys)
          _IconTile(
            meta: HabitIcons.metaFor(iconKey),
            isSelected: iconKey == selectedIconKey,
            accent: accent,
            colors: colors,
            spacing: spacing,
            radii: radii,
            onTap: onSelected == null
                ? null
                : () {
                    unawaited(HapticFeedback.selectionClick());
                    onSelected!(iconKey);
                  },
          ),
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  final HabitIconMeta meta;
  final bool isSelected;
  final HabitAccentPalette accent;
  final StreakBuddyColors colors;
  final StreakBuddySpacing spacing;
  final StreakBuddyRadii radii;
  final VoidCallback? onTap;

  const _IconTile({
    required this.meta,
    required this.isSelected,
    required this.accent,
    required this.colors,
    required this.spacing,
    required this.radii,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = context.sbDuration(const Duration(milliseconds: 120));

    return Semantics(
      button: true,
      selected: isSelected,
      label: meta.semanticLabel,
      child: Tooltip(
        message: meta.semanticLabel,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radii.control),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            width: spacing.touchMin,
            height: spacing.touchMin,
            decoration: BoxDecoration(
              color: isSelected ? accent.container : colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.control),
              border: Border.all(
                color: isSelected ? accent.accent : colors.borderHairline,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  meta.icon,
                  size: 24,
                  color: isSelected ? accent.onContainer : colors.textPrimary,
                ),
                if (isSelected)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: accent.accent,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 6-option semantic color picker mapping all allowlisted `color_key` values
/// with `>= 48x48dp` targets, human-readable labels, and a high-contrast
/// checkmark indicator so selection never relies on color alone.
class SbColorPickerRow extends StatelessWidget {
  final String selectedColorKey;
  final ValueChanged<String>? onSelected;

  const SbColorPickerRow({
    super.key,
    required this.selectedColorKey,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final duration = context.sbDuration(const Duration(milliseconds: 120));

    return Wrap(
      spacing: spacing.sm,
      runSpacing: spacing.sm,
      children: [
        for (final colorKey in HabitIcons.orderedColorKeys)
          Builder(
            builder: (context) {
              final palette = colors.habitAccent(colorKey);
              final isSelected = colorKey == selectedColorKey;

              return Semantics(
                button: true,
                selected: isSelected,
                label: palette.semanticLabel,
                child: Tooltip(
                  message: palette.semanticLabel,
                  child: InkWell(
                    onTap: onSelected == null
                        ? null
                        : () {
                            unawaited(HapticFeedback.selectionClick());
                            onSelected!(colorKey);
                          },
                    borderRadius: BorderRadius.circular(radii.pill),
                    child: AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      width: spacing.touchMin,
                      height: spacing.touchMin,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: palette.accent,
                        border: Border.all(
                          color: isSelected
                              ? colors.textPrimary
                              : colors.borderHairline,
                          width: isSelected ? 2.5 : 1,
                        ),
                      ),
                      child: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              color: palette.onAccent,
                              size: 22,
                            )
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Formats the derived weekly rest-day allowance helper text for `1..6` target
/// days per week (e.g., `"4 days/week — 3 rest days built in"`).
String formatWeeklyRestDayHelper(int targetDaysPerWeek) {
  final restDays = 7 - targetDaysPerWeek;
  final dayWord = targetDaysPerWeek == 1 ? 'day' : 'days';
  final restWord = restDays == 1 ? 'rest day' : 'rest days';
  return '$targetDaysPerWeek $dayWord/week — $restDays $restWord built in';
}

/// Discrete `1..6` weekly target day selector (`>= 48x48dp` targets) with a
/// polite live-region helper describing derived rest days.
class SbWeeklyTargetSelector extends StatelessWidget {
  final int targetDaysPerWeek;
  final String accentColorKey;
  final ValueChanged<int>? onChanged;

  const SbWeeklyTargetSelector({
    super.key,
    required this.targetDaysPerWeek,
    required this.accentColorKey,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final accent = colors.habitAccent(accentColorKey);
    final duration = context.sbDuration(const Duration(milliseconds: 120));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Target days per week', style: textTheme.labelLarge),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            for (var day = 1; day <= 6; day++)
              Builder(
                builder: (context) {
                  final isSelected = day == targetDaysPerWeek;
                  final label = day == 1
                      ? '1 day per week'
                      : '$day days per week';

                  return Semantics(
                    button: true,
                    selected: isSelected,
                    label: label,
                    child: InkWell(
                      onTap: onChanged == null
                          ? null
                          : () {
                              unawaited(HapticFeedback.selectionClick());
                              onChanged!(day);
                            },
                      borderRadius: BorderRadius.circular(radii.control),
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        constraints: BoxConstraints(
                          minWidth: spacing.touchMin,
                          minHeight: spacing.touchMin,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? accent.accent
                              : colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(radii.control),
                          border: Border.all(
                            color: isSelected
                                ? accent.accent
                                : colors.borderStrong,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          '$day',
                          style: textTheme.labelLarge?.copyWith(
                            color: isSelected
                                ? accent.onAccent
                                : colors.textPrimary,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        SizedBox(height: spacing.sm),
        Semantics(
          liveRegion: true,
          child: Text(
            formatWeeklyRestDayHelper(targetDaysPerWeek),
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ),
      ],
    );
  }
}
