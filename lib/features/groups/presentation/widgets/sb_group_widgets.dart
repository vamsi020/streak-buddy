import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/groups/group_models.dart';
import '../../../../domain/groups/group_streak_engine.dart';
import '../../../../domain/models/habit_models.dart';
import '../../../habits/data/habit_repository.dart';
import '../../application/group_controller.dart';

const groupPrivacyMessage =
    'Others see only your handle and the days you complete your linked habit.';

class SbGroupPrivacyBanner extends StatelessWidget {
  const SbGroupPrivacyBanner({super.key, this.longForm = false});

  final bool longForm;

  @override
  Widget build(BuildContext context) => SbInfoBanner(
    title: 'Habit-only squads',
    message: longForm
        ? "$groupPrivacyMessage They never see your habit's name, notes, or anything private."
        : groupPrivacyMessage,
    icon: Icons.privacy_tip_outlined,
  );
}

class SbCloudSyncRequiredBanner extends StatelessWidget {
  const SbCloudSyncRequiredBanner({
    super.key,
    required this.isCloudOff,
    this.lastUpdated,
    this.onTurnOnCloudSync,
  });

  final bool isCloudOff;
  final DateTime? lastUpdated;
  final VoidCallback? onTurnOnCloudSync;

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    return Semantics(
      liveRegion: true,
      child: SbInfoBanner(
        neutral: true,
        icon: Icons.cloud_off_outlined,
        title: isCloudOff
            ? 'Cloud sync is off'
            : 'Offline · showing cached details',
        message: isCloudOff
            ? 'Groups need optional anonymous cloud sync to create, join, or update. Your personal habits still work on this device.'
            : 'Last updated ${formatGroupTimestamp(lastUpdated)}. Group actions are available when you\'re back online and cloud sync is on.',
        action: isCloudOff && onTurnOnCloudSync != null
            ? TextButton(
                onPressed: onTurnOnCloudSync,
                style: TextButton.styleFrom(
                  minimumSize: Size.fromHeight(spacing.touchMin),
                  foregroundColor: context.sbLinkColor,
                ),
                child: const Text('Turn on cloud sync'),
              )
            : null,
      ),
    );
  }
}

class SbGroupCard extends StatelessWidget {
  const SbGroupCard({super.key, required this.group, required this.onTap});

  final GroupOverviewState group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final model = group.snapshot.group;
    final memberCount = group.activeMembers.length;
    final role = group.isOwner ? 'Owner' : 'Member';
    final cadence = model.frequency == GroupFrequency.daily
        ? 'Daily'
        : 'Weekly · ${model.weeklyTarget}-day target';
    final status = groupStatus(group);

    return Semantics(
      button: true,
      label:
          '${model.name}, $role, $memberCount members, $cadence, shared streak ${groupStreakLabel(model, group.streak.currentStreakPeriods)}, ${group.streak.shieldsRemaining} of 3 team shields, status ${groupStatusLabel(status)}. Double tap to open group overview.',
      child: SbSurfaceCard(
        onTap: onTap,
        padding: EdgeInsets.all(spacing.lg),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.brandPrimaryContainer,
                      borderRadius: BorderRadius.circular(radii.iconBox),
                    ),
                    child: Icon(
                      Icons.groups_2_outlined,
                      color: colors.brandOnPrimaryContainer,
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(model.name, style: textTheme.titleMedium),
                        SizedBox(height: spacing.xs),
                        Text(
                          '$role · $memberCount members · $cadence',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colors.textSecondary,
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              const Divider(),
              SizedBox(height: spacing.sm),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Metric(
                    icon: Icons.local_fire_department_rounded,
                    label: groupStreakLabel(
                      model,
                      group.streak.currentStreakPeriods,
                    ),
                    iconColor: colors.warning,
                  ),
                  _Metric(
                    icon: Icons.shield_outlined,
                    label: '${group.streak.shieldsRemaining} / 3',
                    iconColor: colors.statusProtected.foreground,
                  ),
                  _GroupStatusPill(status: status, compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SbSharedStreakHero extends StatelessWidget {
  const SbSharedStreakHero({super.key, required this.group});

  final GroupOverviewState group;

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final status = groupStatus(group);
    final streak = groupStreakLabel(
      group.snapshot.group,
      group.streak.currentStreakPeriods,
    );
    return SbHeroCard(
      padding: EdgeInsets.all(spacing.xl),
      child: Semantics(
        label:
            'Shared streak, $streak, status ${groupStatusLabel(status)}, ${group.streak.shieldsRemaining} of 3 team shields. Shared streak and team shields belong to the group.',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SHARED STREAK',
                style: AppTheme.codeMono(
                  textTheme,
                  color: colors.textSecondary,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
              SizedBox(height: spacing.md),
              Wrap(
                spacing: spacing.lg,
                runSpacing: spacing.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.warningContainer,
                      borderRadius: BorderRadius.circular(radii.iconBox),
                    ),
                    child: Icon(
                      Icons.local_fire_department_rounded,
                      color: colors.warning,
                    ),
                  ),
                  IntrinsicWidth(
                    child: Text(
                      streak,
                      style: textTheme.displaySmall?.copyWith(
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  _GroupStatusPill(status: status),
                  SbShieldPill(
                    shieldsRemaining: group.streak.shieldsRemaining,
                    showMax: true,
                  ),
                ],
              ),
              SizedBox(height: spacing.sm),
              Text(
                'Shared streak and team shields belong to the group.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SbGroupPeriodCard extends StatelessWidget {
  const SbGroupPeriodCard({super.key, required this.group});

  final GroupOverviewState group;

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final model = group.snapshot.group;
    final current = group.streak.periods.isEmpty
        ? null
        : group.streak.periods.last;
    final status = current?.status ?? GroupPeriodStatus.open;
    final isWeekly = model.frequency == GroupFrequency.weekly;
    final (headline, detail, icon) = switch (status) {
      GroupPeriodStatus.open => (
        isWeekly
            ? 'Waiting for the week to end everywhere'
            : 'Waiting for the day to end everywhere',
        'Results are final after 12:00 UTC the next day.',
        Icons.schedule_rounded,
      ),
      GroupPeriodStatus.completed => (
        'Everyone completed the period',
        'The whole group met the target.',
        Icons.check_circle_rounded,
      ),
      GroupPeriodStatus.missedShielded => (
        'A team shield covered the missed period',
        'The shared streak stays in place.',
        Icons.shield_rounded,
      ),
      GroupPeriodStatus.missedReset => (
        'Start fresh',
        'The group streak starts again. Your personal streak is unchanged.',
        Icons.restart_alt_rounded,
      ),
      GroupPeriodStatus.skipped => (
        'Waiting for the next period',
        'No member was required for this period.',
        Icons.schedule_rounded,
      ),
    };
    final members = [...group.activeMembers]
      ..sort(
        (a, b) => a.member.displayHandle.toLowerCase().compareTo(
          b.member.displayHandle.toLowerCase(),
        ),
      );

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isWeekly ? 'This week · Mon–Sun' : 'Today',
            style: textTheme.titleMedium,
          ),
          SizedBox(height: spacing.sm),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              Icon(icon, size: 20, color: colors.textSecondary),
              LayoutBuilder(
                builder: (context, constraints) => SizedBox(
                  width: constraints.maxWidth.isFinite
                      ? constraints.maxWidth.clamp(200.0, 520.0)
                      : 520,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headline, style: textTheme.titleSmall),
                      SizedBox(height: spacing.xs),
                      Text(
                        detail,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.lg),
          Text(
            'CURRENT PERIOD${current == null ? '' : ' · ${formatLocalDate(current.periodStart)} – ${formatLocalDate(current.periodEnd)}'}',
            style: AppTheme.codeMono(
              textTheme,
              color: colors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: spacing.sm),
          for (var i = 0; i < members.length; i++) ...[
            if (i > 0) const Divider(),
            _MemberProgressRow(
              progress: members[i],
              group: model,
              needsRelink:
                  group.needsRelink &&
                  group.ownLink?.userId == members[i].member.userId,
            ),
          ],
          SizedBox(height: spacing.md),
          Text(
            '${members.length} members · 3–8 suggested · max 8',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          if (group.isOwner && members.length < 3) ...[
            SizedBox(height: spacing.xs),
            Text(
              'Invite friends with your code',
              style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            ),
          ],
          SizedBox(height: spacing.md),
          Text(
            'Your personal streak is tracked separately and never changes here.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class SbLinkableHabitPicker extends StatelessWidget {
  const SbLinkableHabitPicker({
    super.key,
    required this.habits,
    required this.selectedHabitId,
    required this.onSelected,
    this.emptyContext =
        'Create an active personal habit first, then come back.',
    this.onCreateHabit,
    this.enabled = true,
  });

  final List<Habit> habits;
  final String? selectedHabitId;
  final ValueChanged<String> onSelected;
  final String emptyContext;
  final VoidCallback? onCreateHabit;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.sbColors;
    if (habits.isEmpty) {
      return SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('No habits you can link yet', style: textTheme.titleMedium),
            SizedBox(height: spacing.xs),
            Text(
              emptyContext,
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.md),
            OutlinedButton(
              onPressed: enabled ? onCreateHabit : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.sbLinkColor,
                minimumSize: Size.fromHeight(spacing.touchMin),
              ),
              child: const Text('Create a habit'),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < habits.length; i++) ...[
          if (i > 0) SizedBox(height: spacing.sm),
          _HabitOption(
            habit: habits[i],
            selected: habits[i].id == selectedHabitId,
            enabled: enabled,
            onTap: () => onSelected(habits[i].id),
          ),
        ],
      ],
    );
  }
}

class SbInviteCodeFormatter extends TextInputFormatter {
  const SbInviteCodeFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final value = newValue.text.toUpperCase().replaceAll(
      RegExp('[^${GroupLimits.crockfordBase32}]'),
      '',
    );
    final clipped = value.length > GroupLimits.inviteCodeLength
        ? value.substring(0, GroupLimits.inviteCodeLength)
        : value;
    return TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: clipped.length),
    );
  }
}

class SbInviteCodeField extends StatelessWidget {
  const SbInviteCodeField({
    super.key,
    required this.controller,
    this.focusNode,
    this.errorText,
    this.enabled = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      inputFormatters: const [SbInviteCodeFormatter()],
      onSubmitted: onSubmitted,
      style: AppTheme.codeMono(
        textTheme,
        color: context.sbColors.textPrimary,
      ).copyWith(fontFeatures: AppTheme.tabularFigures, letterSpacing: 2),
      decoration: InputDecoration(
        labelText: 'Invite code',
        hintText: '8 characters',
        helperText: '8 characters · Expires 7 days after the owner creates it',
        errorText: errorText,
        constraints: BoxConstraints(minHeight: context.sbSpacing.touchMin),
      ),
    );
  }
}

class SbInviteCodeCard extends StatelessWidget {
  const SbInviteCodeCard({
    super.key,
    required this.activeInvite,
    required this.isFull,
    required this.isBusy,
    this.onCopy,
    this.onCreate,
    this.onRevoke,
  });

  final GroupInvite? activeInvite;
  final bool isFull;
  final bool isBusy;
  final VoidCallback? onCopy;
  final Future<void> Function()? onCreate;
  final Future<void> Function(String code)? onRevoke;

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final active = activeInvite;
    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'INVITE CODE',
            style: AppTheme.codeMono(
              textTheme,
              color: colors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: spacing.md),
          if (active != null) ...[
            SelectableText(
              active.code,
              style: AppTheme.codeMono(textTheme, color: colors.textPrimary)
                  .copyWith(
                    fontSize: textTheme.headlineSmall?.fontSize,
                    letterSpacing: 2,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
            ),
            SizedBox(height: spacing.md),
            Wrap(
              spacing: spacing.md,
              runSpacing: spacing.sm,
              children: [
                FilledButton.tonalIcon(
                  onPressed: isBusy ? null : onCopy,
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Copy code'),
                ),
                OutlinedButton(
                  onPressed: isBusy ? null : () => onRevoke?.call(active.code),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                  ),
                  child: const Text('Revoke'),
                ),
              ],
            ),
            SizedBox(height: spacing.sm),
            Text(
              'Expires in 7 days',
              style: textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
            SizedBox(height: spacing.sm),
            Text(
              'Anyone with this code can join until it expires or you revoke it. They choose their own habit to link.',
              style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            ),
          ] else if (isFull) ...[
            Text(
              'This group has 8 members — the maximum.',
              style: textTheme.bodyMedium,
            ),
          ] else ...[
            Text('No active invite code', style: textTheme.titleMedium),
            SizedBox(height: spacing.xs),
            Text(
              'Create a new 8-character code. Old codes stop working right away.',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.md),
            FilledButton(
              onPressed: isBusy ? null : onCreate,
              child: const Text('Create new invite code'),
            ),
          ],
          SizedBox(height: spacing.md),
          Text(
            '3–8 people suggested · max 8',
            style: textTheme.labelMedium?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class SbLinkedHabitCard extends StatelessWidget {
  const SbLinkedHabitCard({
    super.key,
    required this.habit,
    required this.onChange,
  });

  final Habit? habit;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'YOUR LINKED HABIT',
            style: AppTheme.codeMono(
              textTheme,
              color: colors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: spacing.md),
          Text(
            habit?.title ?? 'Habit unavailable',
            style: textTheme.titleMedium,
          ),
          SizedBox(height: spacing.xs),
          Text(
            habit == null
                ? 'Choose an active habit'
                : habitCadenceLabel(habit!),
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.md),
          if (onChange != null)
            TextButton(
              onPressed: onChange,
              style: TextButton.styleFrom(
                foregroundColor: context.sbLinkColor,
                minimumSize: Size.fromHeight(spacing.touchMin),
              ),
              child: const Text('Change habit'),
            ),
          Text(
            'Other members don\'t see this habit\'s name — only your handle and the days you check in.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _HabitOption extends StatelessWidget {
  const _HabitOption({
    required this.habit,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });
  final Habit habit;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final accent = colors.habitAccent(habit.colorKey);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${habit.title}, ${habitCadenceLabel(habit)}. Double tap to select. ${selected ? 'Selected' : 'Not selected'}.',
      child: SbSurfaceCard(
        onTap: enabled ? onTap : null,
        borderColor: selected ? colors.brandPrimary : colors.borderHairline,
        backgroundColor: selected
            ? colors.brandPrimaryContainer
            : colors.surfaceCard,
        padding: EdgeInsets.all(spacing.md),
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.container,
                  borderRadius: BorderRadius.circular(radii.iconBox),
                ),
                child: Icon(
                  HabitIcons.iconFor(habit.iconKey),
                  color: accent.onContainer,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(habit.title, style: textTheme.titleSmall),
                    SizedBox(height: spacing.xs),
                    Text(
                      habitCadenceLabel(habit),
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected
                    ? colors.brandOnPrimaryContainer
                    : colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberProgressRow extends StatelessWidget {
  const _MemberProgressRow({
    required this.progress,
    required this.group,
    required this.needsRelink,
  });
  final GroupMemberProgress progress;
  final HabitGroup group;
  final bool needsRelink;
  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final weekly = group.frequency == GroupFrequency.weekly;
    final label = needsRelink
        ? 'Relink needed'
        : weekly
        ? '${progress.completedThisWeek} of ${group.weeklyTarget} days'
        : progress.completedToday
        ? 'Checked in today'
        : 'Not yet';
    final icon = needsRelink
        ? Icons.link_off_rounded
        : (weekly
              ? progress.completedThisWeek >= group.weeklyTarget
              : progress.completedToday)
        ? Icons.check_circle_rounded
        : Icons.schedule_rounded;
    return Semantics(
      label: '${progress.member.displayHandle}, $label',
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: spacing.sm),
          child: Wrap(
            spacing: spacing.md,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(progress.member.displayHandle, style: textTheme.titleSmall),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: colors.textSecondary),
                  SizedBox(width: spacing.xs),
                  Text(
                    label,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.label,
    required this.iconColor,
  });
  final IconData icon;
  final String label;
  final Color iconColor;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: iconColor),
      SizedBox(width: context.sbSpacing.xs),
      Text(
        label,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontFeatures: AppTheme.tabularFigures),
      ),
    ],
  );
}

enum GroupVisualStatus { waiting, onTrack, shielded, fresh }

class _GroupStatusPill extends StatelessWidget {
  const _GroupStatusPill({required this.status, this.compact = false});
  final GroupVisualStatus status;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final (label, icon, fg, bg) = switch (status) {
      GroupVisualStatus.waiting => (
        compact ? 'Waiting' : groupStatusLabel(status),
        Icons.schedule_rounded,
        colors.textSecondary,
        colors.surfaceSubtle,
      ),
      GroupVisualStatus.onTrack => (
        'On track',
        Icons.check_circle_rounded,
        colors.statusActive.foreground,
        colors.statusActive.container,
      ),
      GroupVisualStatus.shielded => (
        'Shield used',
        Icons.shield_rounded,
        colors.statusProtected.foreground,
        colors.statusProtected.container,
      ),
      GroupVisualStatus.fresh => (
        'Start fresh',
        Icons.restart_alt_rounded,
        colors.statusBroken.foreground,
        colors.statusBroken.container,
      ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(context.sbRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

GroupVisualStatus groupStatus(GroupOverviewState group) =>
    switch (group.streak.periods.lastOrNull?.status ?? GroupPeriodStatus.open) {
      GroupPeriodStatus.open ||
      GroupPeriodStatus.skipped => GroupVisualStatus.waiting,
      GroupPeriodStatus.completed => GroupVisualStatus.onTrack,
      GroupPeriodStatus.missedShielded => GroupVisualStatus.shielded,
      GroupPeriodStatus.missedReset => GroupVisualStatus.fresh,
    };

String groupStatusLabel(GroupVisualStatus status) => switch (status) {
  GroupVisualStatus.waiting => 'Waiting for the period to end everywhere',
  GroupVisualStatus.onTrack => 'On track',
  GroupVisualStatus.shielded => 'Shield used',
  GroupVisualStatus.fresh => 'Start fresh',
};

String groupStreakLabel(HabitGroup group, int streak) {
  final unit = group.frequency == GroupFrequency.daily ? 'day' : 'week';
  return '$streak ${streak == 1 ? unit : '${unit}s'}';
}

String habitCadenceLabel(Habit habit) =>
    habit.frequencyType == FrequencyType.daily
    ? 'Daily'
    : 'Weekly · ${habit.targetDaysPerWeek} days';

String formatLocalDate(dynamic date) {
  final value = date.toString();
  return value.length >= 10 ? value.substring(5, 10) : value;
}

String formatGroupTimestamp(DateTime? value) {
  if (value == null) return 'not yet';
  final local = value.toLocal();
  final hour = local.hour > 12
      ? local.hour - 12
      : (local.hour == 0 ? 12 : local.hour);
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? 'PM' : 'AM';
  return '${local.month}/${local.day} at $hour:$minute $period';
}

extension GroupNavigation on BuildContext {
  void openGroup(String id) => push('/groups/$id');
  void openGroups() => go(AppRoutes.groups);
}
