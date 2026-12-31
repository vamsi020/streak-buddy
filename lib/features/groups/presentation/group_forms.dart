import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/groups/group_models.dart';
import '../../../domain/groups/group_wire.dart';
import '../../../domain/models/habit_models.dart';
import '../../habits/application/habit_providers.dart';
import '../../habits/data/habit_repository.dart';
import '../application/group_controller.dart';
import '../application/group_providers.dart';
import 'widgets/sb_group_widgets.dart';

List<Habit> linkableGroupHabits(
  List<Habit> habits, [
  Set<String>? authoritativeIds,
]) => List<Habit>.unmodifiable(
  habits.where(
    (habit) =>
        habit.isActive &&
        habit.habitKind == HabitKind.standard &&
        (authoritativeIds == null || authoritativeIds.contains(habit.id)),
  ),
);

const _habitSelectionError =
    'Choose an active synced personal habit before continuing.';

bool isAuthoritativeGroupHabitSelection(
  String? habitId,
  List<Habit> habits,
  Set<String> authoritativeIds,
) =>
    habitId != null &&
    authoritativeIds.contains(habitId) &&
    habits.any((habit) => habit.id == habitId);

String groupMutationErrorMessage(Object error, {required bool join}) {
  final code = error is GroupException ? error.code : 'internal_error';
  return switch (code) {
    GroupErrorCode.inviteNotFound => "We couldn't find that invite code. Check the 8 characters and try again.",
    GroupErrorCode.inviteExpired => 'This invite code has expired or was revoked. Ask the group owner for a new one.',
    GroupErrorCode.groupFull =>
      'This group already has 8 members. Ask the owner if they can make room.',
    GroupErrorCode.habitNotLinkable => "That habit can't be linked to a group. Choose a different personal habit.",
    GroupErrorCode.rateLimited =>
      'Too many join attempts. Please wait a few minutes and try again.',
    GroupErrorCode.notMember => "You're no longer a member of this group.",
    GroupErrorCode.notOwner => "You're no longer the owner of this group.",
    'network_unavailable' =>
      join
          ? "Couldn't join right now. Your personal habits are unchanged."
          : "Couldn't update right now. Your personal habits are unchanged.",
    'auth_required' ||
    'session_expired' ||
    'invalid_token' ||
    'cloud_unavailable' ||
    'device_key_not_bound' ||
    'account_merged' =>
      join
          ? "Couldn't join right now. Check your cloud connection and try again. Your personal habits are unchanged."
          : "Couldn't complete this change. Check your cloud connection and try again.",
    _ => join ? "Couldn't join right now. Your personal habits are unchanged." : "Couldn't complete this change right now. Your personal habits are unchanged.",
  };
}

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});
  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _name = TextEditingController();
  final _title = TextEditingController();
  GroupFrequency _frequency = GroupFrequency.daily;
  int _weeklyTarget = 4;
  String? _selectedHabitId;
  String? _fieldError;
  String? _submitError;
  bool _submitting = false;
  bool _allowPop = false;

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _name.text.isNotEmpty ||
      _title.text.isNotEmpty ||
      _selectedHabitId != null;

  Future<void> _submit() async {
    if (_submitting) return;
    final name = _name.text.trim();
    final title = _title.text.trim();
    if (!isValidGroupName(name)) {
      setState(() => _fieldError = 'Enter a group name (1–48 characters).');
      return;
    }
    if (!isValidSharedHabitTitle(title)) {
      setState(
        () => _fieldError = 'Enter a shared habit title (1–60 characters).',
      );
      return;
    }
    final habitId = _selectedHabitId;
    final groupsState = ref.read(groupsStateProvider).asData?.value;
    final authoritativeIds = groupsState?.linkableHabitIds ?? const <String>{};
    final habits = linkableGroupHabits(
      ref.read(activeHabitsProvider).asData?.value ?? const [],
      authoritativeIds,
    );
    if (!isAuthoritativeGroupHabitSelection(
      habitId,
      habits,
      authoritativeIds,
    )) {
      setState(() {
        _fieldError = _habitSelectionError;
        _submitError = null;
      });
      return;
    }
    final selectedHabitId = habitId!;
    setState(() {
      _submitting = true;
      _submitError = null;
      _fieldError = null;
    });
    try {
      final result = await ref
          .read(groupsControllerProvider)
          .create(
            name: name,
            title: title,
            frequency: _frequency,
            target: _frequency == GroupFrequency.daily ? 7 : _weeklyTarget,
            habitId: selectedHabitId,
          );
      if (!mounted) return;
      final id = result['group_id'] ?? result['id'];
      _allowPop = true;
      if (id is String && id.isNotEmpty) {
        context.go('/groups/$id', extra: 'Group created');
      } else {
        context.go(AppRoutes.groups, extra: 'Group created');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = groupMutationErrorMessage(error, join: false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final habitsAsync = ref.watch(activeHabitsProvider);
    final availability = ref.watch(groupsStateProvider).asData?.value.status;
    final managementAvailable =
        availability == GroupControllerStatus.ready ||
        availability == GroupControllerStatus.empty;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.sbColors;
    final authoritativeIds =
        ref.watch(groupsStateProvider).asData?.value.linkableHabitIds ??
        const {};
    final habits = linkableGroupHabits(
      habitsAsync.asData?.value ?? const [],
      authoritativeIds,
    );
    final hasSelectedHabit = isAuthoritativeGroupHabitSelection(
      _selectedHabitId,
      habits,
      authoritativeIds,
    );
    if (_selectedHabitId != null && !hasSelectedHabit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !isAuthoritativeGroupHabitSelection(
              _selectedHabitId,
              habits,
              authoritativeIds,
            )) {
          setState(() => _selectedHabitId = null);
        }
      });
    }
    final valid =
        isValidGroupName(_name.text.trim()) &&
        isValidSharedHabitTitle(_title.text.trim()) &&
        hasSelectedHabit;
    return PopScope(
      canPop: _allowPop || !_dirty || _submitting,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_dirty || _submitting) return;
        final leave = await _confirmDiscard(context);
        if (leave && context.mounted) {
          _allowPop = true;
          setState(() {});
          context.pop();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(title: const Text('Create a group')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.xl,
                        spacing.lg,
                        spacing.xl,
                        spacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!managementAvailable) ...[
                            SbCloudSyncRequiredBanner(
                              isCloudOff:
                                  availability ==
                                  GroupControllerStatus.cloudOff,
                              lastUpdated: ref
                                  .read(groupsStateProvider)
                                  .asData
                                  ?.value
                                  .lastUpdated,
                              onTurnOnCloudSync: () =>
                                  context.push(AppRoutes.account),
                            ),
                            SizedBox(height: spacing.lg),
                          ],
                          const SbGroupPrivacyBanner(longForm: true),
                          SizedBox(height: spacing.xl),
                          _SectionLabel('GROUP DETAILS'),
                          SizedBox(height: spacing.md),
                          TextField(
                            controller: _name,
                            enabled: !_submitting,
                            maxLength: 48,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Group name',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          SizedBox(height: spacing.md),
                          TextField(
                            controller: _title,
                            enabled: !_submitting,
                            maxLength: 60,
                            decoration: const InputDecoration(
                              labelText: 'Shared habit title',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          SizedBox(height: spacing.lg),
                          SegmentedButton<GroupFrequency>(
                            segments: const [
                              ButtonSegment(
                                value: GroupFrequency.daily,
                                label: Text('Daily'),
                              ),
                              ButtonSegment(
                                value: GroupFrequency.weekly,
                                label: Text('Weekly'),
                              ),
                            ],
                            selected: {_frequency},
                            onSelectionChanged: _submitting
                                ? null
                                : (value) =>
                                      setState(() => _frequency = value.first),
                          ),
                          SizedBox(height: spacing.md),
                          if (_frequency == GroupFrequency.weekly)
                            _WeeklyTarget(
                              value: _weeklyTarget,
                              onChanged: _submitting
                                  ? null
                                  : (value) =>
                                        setState(() => _weeklyTarget = value),
                            )
                          else
                            Text(
                              'Every day · 7-day target',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          SizedBox(height: spacing.sm),
                          Text(
                            "Frequency and weekly target can't be changed after you create the group.",
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          SizedBox(height: spacing.xl),
                          _SectionLabel('CHOOSE YOUR LINKED HABIT'),
                          SizedBox(height: spacing.md),
                          habitsAsync.when(
                            loading: () => const LinearProgressIndicator(),
                            error: (_, _) => const SbErrorBanner(
                              title: "Couldn't load habits",
                              message: 'Your personal habits are untouched. Please try again.',
                            ),
                            data: (_) => SbLinkableHabitPicker(
                              habits: habits,
                              selectedHabitId: _selectedHabitId,
                              onSelected: (id) =>
                                  setState(() => _selectedHabitId = id),
                              onCreateHabit: () =>
                                  context.push(AppRoutes.newHabit),
                              enabled: !_submitting,
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          Text(
                            'Only your active personal habits can be linked. Checking it in on Today counts for the group automatically — you never check in twice.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          SizedBox(height: spacing.xs),
                          Text(
                            'Your personal streak and shields are never affected by the group.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          if (_fieldError != null) ...[
                            SizedBox(height: spacing.lg),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _fieldError!,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: colors.error,
                                ),
                              ),
                            ),
                          ],
                          if (_submitError != null) ...[
                            SizedBox(height: spacing.lg),
                            SbErrorBanner(
                              title: "Couldn't create the group",
                              message: _submitError!,
                              onRetry: _submit,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      spacing.xl,
                      spacing.sm,
                      spacing.xl,
                      spacing.md,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: !valid || !managementAvailable || _submitting
                            ? null
                            : _submit,
                        child: _submitting
                            ? const _InlineProgress('Creating your group…')
                            : const Text('Create group'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Deliberately single-step: the only network call is the final [Join group].
class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key});
  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  String? _selectedHabitId;
  String? _error;
  String? _codeError;
  bool _submitting = false;
  bool _allowPop = false;

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_submitting) return;
    if (!isValidGroupInviteCode(_code.text)) {
      setState(() => _codeError = 'Enter the 8-character invite code.');
      _codeFocus.requestFocus();
      return;
    }
    final habitId = _selectedHabitId;
    final groupsState = ref.read(groupsStateProvider).asData?.value;
    final authoritativeIds = groupsState?.linkableHabitIds ?? const <String>{};
    final habits = linkableGroupHabits(
      ref.read(activeHabitsProvider).asData?.value ?? const [],
      authoritativeIds,
    );
    if (!isAuthoritativeGroupHabitSelection(
      habitId,
      habits,
      authoritativeIds,
    )) {
      setState(() {
        _error = _habitSelectionError;
        _codeError = null;
      });
      return;
    }
    final selectedHabitId = habitId!;
    setState(() {
      _submitting = true;
      _error = null;
      _codeError = null;
    });
    try {
      final result = await ref
          .read(groupsControllerProvider)
          .join(code: _code.text, habitId: selectedHabitId);
      if (!mounted) return;
      final id = result['group_id'];
      _allowPop = true;
      if (id is String && id.isNotEmpty) {
        context.go(
          '/groups/$id',
          extra:
              'You joined the group. You\'ll count from the next period. '
              'Checking in your linked habit adds your days automatically.',
        );
      } else {
        context.go(
          AppRoutes.groups,
          extra: 'You joined the group. You\'ll count from the next period.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = groupMutationErrorMessage(error, join: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final habitsAsync = ref.watch(activeHabitsProvider);
    final groupsAsync = ref.watch(groupsStateProvider);
    final availability = groupsAsync.asData?.value.status;
    final managementAvailable =
        availability == GroupControllerStatus.ready ||
        availability == GroupControllerStatus.empty;
    final authoritativeIds =
        groupsAsync.asData?.value.linkableHabitIds ?? const <String>{};
    final habits = linkableGroupHabits(
      habitsAsync.asData?.value ?? const [],
      authoritativeIds,
    );
    final hasSelectedHabit = isAuthoritativeGroupHabitSelection(
      _selectedHabitId,
      habits,
      authoritativeIds,
    );
    if (_selectedHabitId != null && !hasSelectedHabit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !isAuthoritativeGroupHabitSelection(
              _selectedHabitId,
              habits,
              authoritativeIds,
            )) {
          setState(() => _selectedHabitId = null);
        }
      });
    }
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final dirty = _code.text.isNotEmpty || _selectedHabitId != null;
    return PopScope(
      canPop: _allowPop || !dirty || _submitting,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !dirty || _submitting) return;
        if (await _confirmDiscard(context) && context.mounted) {
          _allowPop = true;
          setState(() {});
          context.pop();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(title: const Text('Join with a code')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.xl,
                        spacing.lg,
                        spacing.xl,
                        spacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!managementAvailable) ...[
                            SbCloudSyncRequiredBanner(
                              isCloudOff:
                                  availability ==
                                  GroupControllerStatus.cloudOff,
                              lastUpdated:
                                  groupsAsync.asData?.value.lastUpdated,
                              onTurnOnCloudSync: () =>
                                  context.push(AppRoutes.account),
                            ),
                            SizedBox(height: spacing.lg),
                          ],
                          const _SectionLabel('INVITE CODE'),
                          SizedBox(height: spacing.md),
                          SbInviteCodeField(
                            controller: _code,
                            focusNode: _codeFocus,
                            enabled: !_submitting,
                            errorText: _codeError,
                            onSubmitted: (_) => _join(),
                          ),
                          if (_codeError != null)
                            Semantics(
                              liveRegion: true,
                              label: _codeError,
                              child: const SizedBox.shrink(),
                            ),
                          SizedBox(height: spacing.xl),
                          const SbGroupPrivacyBanner(longForm: true),
                          SizedBox(height: spacing.xl),
                          const _SectionLabel('CHOOSE YOUR LINKED HABIT'),
                          SizedBox(height: spacing.md),
                          habitsAsync.when(
                            loading: () => const LinearProgressIndicator(),
                            error: (_, _) => const SbErrorBanner(
                              title: "Couldn't load habits",
                              message: 'Your personal habits are untouched. Please try again.',
                            ),
                            data: (_) => SbLinkableHabitPicker(
                              habits: habits,
                              selectedHabitId: _selectedHabitId,
                              enabled: !_submitting,
                              onSelected: (id) =>
                                  setState(() => _selectedHabitId = id),
                              emptyContext: 'Create an active personal habit first, then come back to join.',
                              onCreateHabit: () =>
                                  context.push(AppRoutes.newHabit),
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          Text(
                            "You'll count from the next period. Checking in your linked habit adds your days automatically — you never check in twice.",
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          SizedBox(height: spacing.xs),
                          Text(
                            'Your personal streak and shields are never affected by the group.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          if (_error != null) ...[
                            SizedBox(height: spacing.lg),
                            SbErrorBanner(
                              title: "Couldn't join the group",
                              message: _error!,
                              onRetry: _join,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      spacing.xl,
                      spacing.sm,
                      spacing.xl,
                      spacing.md,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed:
                            !isValidGroupInviteCode(_code.text) ||
                                !hasSelectedHabit ||
                                !managementAvailable ||
                                _submitting
                            ? null
                            : _join,
                        child: _submitting
                            ? const _InlineProgress('Joining group…')
                            : const Text('Join group'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> _confirmDiscard(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (dialogContext) => AlertDialog(
    title: const Text('Discard changes?'),
    content: const Text('Your entered details will not be saved.'),
    actions: [
      OutlinedButton(
        autofocus: true,
        onPressed: () => Navigator.pop(dialogContext, false),
        child: const Text('Keep editing'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(dialogContext, true),
        child: const Text('Discard'),
      ),
    ],
  ),
).then((value) => value ?? false);

class _WeeklyTarget extends StatelessWidget {
  const _WeeklyTarget({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    initialValue: value,
    decoration: const InputDecoration(labelText: 'Weekly target'),
    items: [
      for (var i = 1; i <= 6; i++)
        DropdownMenuItem(value: i, child: Text('$i days a week')),
    ],
    onChanged: onChanged == null
        ? null
        : (next) {
            if (next != null) onChanged!(next);
          },
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label,
      style: AppTheme.codeMono(
        Theme.of(context).textTheme,
        color: context.sbColors.textSecondary,
      ).copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class _InlineProgress extends StatelessWidget {
  const _InlineProgress(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: context.sbSpacing.sm),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
