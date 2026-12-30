import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/models/habit_models.dart';

/// Exact helper copy explaining that habit kind cannot be edited after create.
const String kHabitTypeImmutableHelper =
    "Habit type can't be changed after creation.";

/// Exact Standard option subtitle copy.
const String kHabitTypeStandardSubtitle = 'One-tap check-in on Today.';

/// Exact Reflection option subtitle copy.
const String kHabitTypeReflectionSubtitle =
    'Check-ins open the private Pulse editor. Completing a writing checks in '
    'today.';

/// Habit type (`Standard` / `Reflection`) selector used by `HabitFormScreen`.
///
/// - [SbHabitTypeSelector.create] renders two selectable option cards with
///   radio/check indicators and `selected` semantics (`Standard` default).
/// - [SbHabitTypeSelector.locked] renders a read-only `Locked` card for Edit
///   mode with no toggle or focus action; `habit_kind` is immutable after
///   creation.
class SbHabitTypeSelector extends StatelessWidget {
  final HabitKind selectedKind;
  final ValueChanged<HabitKind>? onSelected;
  final bool locked;
  final String? habitIconKey;
  final String? habitColorKey;

  /// Create-mode selectable selector.
  const SbHabitTypeSelector.create({
    super.key,
    required this.selectedKind,
    this.onSelected,
  }) : locked = false,
       habitIconKey = null,
       habitColorKey = null;

  /// Edit-mode read-only locked selector showing the persisted kind.
  const SbHabitTypeSelector.locked({
    super.key,
    required this.selectedKind,
    this.habitIconKey,
    this.habitColorKey,
  }) : locked = true,
       onSelected = null;

  static String _titleFor(HabitKind kind) {
    return kind == HabitKind.reflection ? 'Reflection' : 'Standard';
  }

  static String _subtitleFor(HabitKind kind) {
    return kind == HabitKind.reflection
        ? kHabitTypeReflectionSubtitle
        : kHabitTypeStandardSubtitle;
  }

  @override
  Widget build(BuildContext context) {
    if (locked) {
      return _buildLocked(context);
    }
    return _buildCreate(context);
  }

  Widget _buildCreate(BuildContext context) {
    final spacing = context.sbSpacing;
    final kind = selectedKind;
    final standardSelected = kind == HabitKind.standard;
    final reflectionSelected = kind == HabitKind.reflection;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: 'Habit type',
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TypeOptionCard(
                title: 'Standard',
                subtitle: kHabitTypeStandardSubtitle,
                isSelected: standardSelected,
                onTap: onSelected == null
                    ? null
                    : () {
                        unawaited(HapticFeedback.selectionClick());
                        onSelected!(HabitKind.standard);
                      },
              ),
              SizedBox(height: spacing.sm),
              _TypeOptionCard(
                title: 'Reflection',
                subtitle: kHabitTypeReflectionSubtitle,
                isSelected: reflectionSelected,
                onTap: onSelected == null
                    ? null
                    : () {
                        unawaited(HapticFeedback.selectionClick());
                        onSelected!(HabitKind.reflection);
                      },
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.sm),
        const _ImmutableHelper(),
      ],
    );
  }

  Widget _buildLocked(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final radii = context.sbRadii;
    final kind = selectedKind;
    final title = _titleFor(kind);
    final subtitle = _subtitleFor(kind);

    final HabitAccentPalette iconPalette;
    final IconData iconData;
    if (kind == HabitKind.reflection) {
      iconPalette = colors.habitAccent('ocean');
      iconData = Icons.edit_rounded;
    } else {
      iconPalette = colors.habitAccent(habitColorKey ?? 'ember');
      iconData = HabitIcons.iconFor(habitIconKey ?? 'flame');
    }

    final lockedLabel =
        'Habit type: $title. Locked. $subtitle $kHabitTypeImmutableHelper';

    return Semantics(
      container: true,
      label: lockedLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SbSurfaceCard(
              backgroundColor: colors.surfaceSubtle,
              padding: EdgeInsets.all(spacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconPalette.container,
                      borderRadius: BorderRadius.circular(radii.iconBox),
                    ),
                    child: Icon(
                      iconData,
                      color: iconPalette.onContainer,
                      size: 22,
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          spacing: spacing.sm,
                          runSpacing: spacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(title, style: textTheme.titleMedium),
                            const _LockedPill(),
                          ],
                        ),
                        SizedBox(height: spacing.xs),
                        Text(
                          subtitle,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: spacing.sm),
            const _ImmutableHelper(),
          ],
        ),
      ),
    );
  }
}

class _TypeOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback? onTap;

  const _TypeOptionCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final duration = context.sbDuration(const Duration(milliseconds: 140));
    final enabled = onTap != null;

    final titleColor = isSelected
        ? colors.brandOnPrimaryContainer
        : colors.textPrimary;
    final subtitleColor = isSelected
        ? colors.brandOnPrimaryContainer
        : colors.textSecondary;

    final semanticsLabel = '$title habit type. $subtitle';

    return Semantics(
      button: true,
      enabled: enabled,
      selected: isSelected,
      label: semanticsLabel,
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radii.control),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(minHeight: spacing.touchMin),
            padding: EdgeInsets.all(spacing.lg),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.brandPrimaryContainer
                  : colors.surfaceCard,
              borderRadius: BorderRadius.circular(radii.control),
              border: Border.all(
                color: isSelected ? colors.brandPrimary : colors.borderHairline,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RadioIndicator(isSelected: isSelected, enabled: enabled),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          color: titleColor,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        subtitle,
                        style: textTheme.bodySmall?.copyWith(
                          color: subtitleColor,
                          height: 1.35,
                        ),
                      ),
                    ],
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

class _RadioIndicator extends StatelessWidget {
  final bool isSelected;
  final bool enabled;

  const _RadioIndicator({required this.isSelected, required this.enabled});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final duration = context.sbDuration(const Duration(milliseconds: 140));

    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? colors.brandPrimary : Colors.transparent,
        border: Border.all(
          color: isSelected
              ? colors.brandPrimary
              : colors.borderStrong.withValues(alpha: enabled ? 1 : 0.6),
          width: 1.5,
        ),
      ),
      child: isSelected
          ? Icon(Icons.check_rounded, size: 14, color: colors.brandOnPrimary)
          : null,
    );
  }
}

class _LockedPill extends StatelessWidget {
  const _LockedPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 12, color: colors.textSecondary),
          SizedBox(width: spacing.xs),
          Text(
            'Locked',
            style: textTheme.labelMedium?.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImmutableHelper extends StatelessWidget {
  const _ImmutableHelper();

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: colors.textSecondary,
          ),
        ),
        SizedBox(width: spacing.xs),
        Expanded(
          child: Text(
            kHabitTypeImmutableHelper,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ),
      ],
    );
  }
}
