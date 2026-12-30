import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_cloud_widgets.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/groups/group_models.dart';
import '../../../domain/groups/group_wire.dart';
import '../../habits/application/habit_providers.dart';
import '../application/group_controller.dart';
import '../application/group_providers.dart';
import 'group_forms.dart';
import 'widgets/sb_group_widgets.dart';

class GroupOverviewScreen extends ConsumerStatefulWidget {
  const GroupOverviewScreen({
    super.key,
    required this.groupId,
    this.resultMessage,
  });
  final String groupId;
  final String? resultMessage;
  @override
  ConsumerState<GroupOverviewScreen> createState() =>
      _GroupOverviewScreenState();
}

class _GroupOverviewScreenState extends ConsumerState<GroupOverviewScreen> {
  bool _mutationBusy = false;
  GroupException? _mutationError;
  String? _mutationTitle;
  Future<void> Function()? _retryMutation;
  bool _ownerControlsRevoked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.resultMessage case final message?) {
        _showMessage(message);
      }
      ref.read(groupOverviewControllerProvider(widget.groupId)).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(groupOverviewStateProvider(widget.groupId));
    final state = async.asData?.value;
    final title = state?.group(widget.groupId)?.snapshot.group.name ?? 'Group';
    final controller = ref.read(
      groupOverviewControllerProvider(widget.groupId),
    );
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(title)),
        actions:
            state?.group(widget.groupId) != null &&
                state!.status == GroupControllerStatus.ready
            ? [
                IconButton(
                  onPressed: () => _leave(state.group(widget.groupId)!),
                  tooltip: 'Leave group',
                  icon: const Icon(Icons.logout_rounded),
                ),
              ]
            : null,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const _OverviewLoading(),
          error: (_, _) => _OverviewError(onRetry: controller.refresh),
          data: (value) {
            final group = value.group(widget.groupId);
            if (group == null) {
              return value.status == GroupControllerStatus.loading
                  ? const _OverviewLoading()
                  : Center(
                      child: SbErrorBanner(
                        title: "Couldn't load this group",
                        message:
                            value.errorMessage ??
                            "You're no longer a member of this group.",
                        retryLabel: 'Back to groups',
                        onRetry: () => context.go(AppRoutes.groups),
                      ),
                    );
            }
            return RefreshIndicator(
              onRefresh: controller.refresh,
              child: _OverviewContent(
                group: group,
                state: value,
                mutationBusy: _mutationBusy,
                mutationError: _mutationError,
                mutationTitle: _mutationTitle,
                retryMutation: _retryMutation,
                ownerControlsRevoked: _ownerControlsRevoked,
                onDismissMutationError: () => setState(() {
                  _mutationError = null;
                  _mutationTitle = null;
                  _retryMutation = null;
                }),
                onCreateInvite: () => _createInvite(group),
                onRevokeInvite: (code) => _revokeInvite(group, code),
                onRelink: () => _showRelink(group),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _runMutation(
    String title,
    Future<void> Function() action,
  ) async {
    if (_mutationBusy) return;
    setState(() {
      _mutationBusy = true;
      _mutationError = null;
      _mutationTitle = null;
      _retryMutation = null;
    });
    try {
      await action();
    } catch (error) {
      final mapped = error is GroupException
          ? error
          : GroupException('internal_error', 'Group mutation failed.');
      if (!mounted) return;
      setState(() {
        _mutationError = mapped;
        _mutationTitle = title;
        _retryMutation = isTransientGroupMutationError(mapped.code)
            ? () => _runMutation(title, action)
            : null;
        if (mapped.code == GroupErrorCode.notOwner) {
          _ownerControlsRevoked = true;
        }
      });
    } finally {
      if (mounted) setState(() => _mutationBusy = false);
    }
  }

  Future<void> _createInvite(GroupOverviewState group) =>
      _runMutation("Couldn't create invite code", () async {
        await ref
            .read(groupOverviewControllerProvider(widget.groupId))
            .createInvite(group.snapshot.group.id);
        if (mounted) _showMessage('New invite code ready');
      });

  Future<void> _revokeInvite(GroupOverviewState group, String code) async {
    final confirm = await showSbConfirmDialog(
      context: context,
      title: 'Revoke this invite code?',
      paragraphs: const [
        'The code stops working immediately. People who already joined stay in the group.',
      ],
      cancelLabel: 'Keep code',
      confirmLabel: 'Revoke code',
      destructive: true,
    );
    if (!mounted || !confirm) return;
    await _runMutation('Invite code not revoked', () async {
      await ref
          .read(groupOverviewControllerProvider(widget.groupId))
          .revokeInvite(code);
      if (mounted) _showMessage('Invite code revoked');
    });
  }

  Future<void> _leave(GroupOverviewState group) async {
    if (_mutationBusy) return;
    final members = [...group.activeMembers]
      ..sort((a, b) => a.member.joinedAtUtc.compareTo(b.member.joinedAtUtc));
    final nextOwner = members
        .where((item) => item.member.role != GroupRole.owner)
        .firstOrNull;
    final body = members.length == 1
        ? "You're the only member. This group will be removed for everyone. Your personal habit, streak and shields stay exactly as they are."
        : group.isOwner
        ? "You're the owner. Ownership passes to ${nextOwner?.member.displayHandle ?? 'the longest-standing member'}, the longest-standing member. Your personal habit, streak and shields stay exactly as they are."
        : 'Your personal habit, streak and shields stay exactly as they are. The group continues for the other members.';
    final confirm = await showSbConfirmDialog(
      context: context,
      title: 'Leave ${group.snapshot.group.name}?',
      paragraphs: [body],
      cancelLabel: 'Stay',
      confirmLabel: 'Leave group',
      destructive: true,
    );
    if (!mounted || !confirm) return;
    await _runMutation("Couldn't leave the group", () async {
      await ref
          .read(groupOverviewControllerProvider(widget.groupId))
          .leave(group.snapshot.group.id);
      if (!mounted) return;
      context.go(
        AppRoutes.groups,
        extra:
            'You left ${group.snapshot.group.name} · Your personal streak is unchanged.',
      );
    });
  }

  Future<void> _showRelink(GroupOverviewState group) async {
    String? selected;
    String? sheetError;
    bool busy = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: context.sbColors.surfaceCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.sbRadii.sheetTop),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) => Consumer(
            builder: (consumerContext, sheetRef, _) {
              final spacing = context.sbSpacing;
              final habitsAsync = sheetRef.watch(activeHabitsProvider);
              final ids =
                  sheetRef
                      .watch(groupOverviewStateProvider(widget.groupId))
                      .asData
                      ?.value
                      .linkableHabitIds ??
                  const <String>{};
              final habits = linkableGroupHabits(
                habitsAsync.asData?.value ?? const [],
                ids,
              );
              final hasSelectedHabit = isAuthoritativeGroupHabitSelection(
                selected,
                habits,
                ids,
              );
              if (selected != null && !hasSelectedHabit) selected = null;
              return PopScope(
                canPop: !busy,
                child: SafeArea(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.xl,
                        spacing.lg,
                        spacing.xl,
                        spacing.xl,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Choose a habit',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          SbLinkableHabitPicker(
                            habits: habits,
                            selectedHabitId: selected,
                            enabled: !busy,
                            onSelected: (id) =>
                                setSheetState(() => selected = id),
                            onCreateHabit: () async {
                              await context.push(AppRoutes.newHabit);
                              if (!context.mounted) return;
                              setSheetState(() {});
                            },
                          ),
                          SizedBox(height: spacing.md),
                          Text(
                            'Past check-ins stay with the group. Your personal streak and shields are never affected.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: context.sbColors.textSecondary,
                                ),
                          ),
                          if (sheetError != null) ...[
                            SizedBox(height: spacing.md),
                            SbErrorBanner(
                              title: "Couldn't update your habit",
                              message: sheetError!,
                            ),
                          ],
                          SizedBox(height: spacing.xl),
                          FilledButton(
                            onPressed: !hasSelectedHabit || busy
                                ? null
                                : () async {
                                    final currentIds =
                                        sheetRef
                                            .read(
                                              groupOverviewStateProvider(
                                                widget.groupId,
                                              ),
                                            )
                                            .asData
                                            ?.value
                                            .linkableHabitIds ??
                                        const <String>{};
                                    final currentHabits = linkableGroupHabits(
                                      sheetRef
                                              .read(activeHabitsProvider)
                                              .asData
                                              ?.value ??
                                          const [],
                                      currentIds,
                                    );
                                    final habitId = selected;
                                    if (!isAuthoritativeGroupHabitSelection(
                                      habitId,
                                      currentHabits,
                                      currentIds,
                                    )) {
                                      if (!context.mounted) return;
                                      setSheetState(() {
                                        selected = null;
                                        sheetError = 'Choose an active synced personal habit before continuing.';
                                      });
                                      return;
                                    }
                                    setSheetState(() {
                                      busy = true;
                                      sheetError = null;
                                    });
                                    try {
                                      await ref
                                          .read(
                                            groupOverviewControllerProvider(
                                              widget.groupId,
                                            ),
                                          )
                                          .link(
                                            groupId: group.snapshot.group.id,
                                            habitId: habitId!,
                                          );
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                        _showMessage(
                                          'Habit updated · Past check-ins stay.',
                                        );
                                      }
                                    } catch (error) {
                                      if (!context.mounted) return;
                                      setSheetState(() {
                                        busy = false;
                                        sheetError = groupMutationErrorMessage(
                                          error,
                                          join: false,
                                        );
                                      });
                                    }
                                  },
                            child: Text(
                              busy ? 'Updating your habit…' : 'Save habit',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Semantics(liveRegion: true, child: Text(message))),
      );
  }
}

bool isTransientGroupMutationError(String code) =>
    code == 'network_unavailable';

class _OverviewContent extends ConsumerWidget {
  const _OverviewContent({
    required this.group,
    required this.state,
    required this.mutationBusy,
    required this.mutationError,
    required this.mutationTitle,
    required this.retryMutation,
    required this.ownerControlsRevoked,
    required this.onDismissMutationError,
    required this.onCreateInvite,
    required this.onRevokeInvite,
    required this.onRelink,
  });
  final GroupOverviewState group;
  final GroupControllerState state;
  final bool mutationBusy;
  final GroupException? mutationError;
  final String? mutationTitle;
  final Future<void> Function()? retryMutation;
  final bool ownerControlsRevoked;
  final VoidCallback onDismissMutationError;
  final Future<void> Function() onCreateInvite;
  final Future<void> Function(String) onRevokeInvite;
  final VoidCallback onRelink;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final model = group.snapshot.group;
    final active = group.activeMembers.length;
    final manage = state.status == GroupControllerStatus.ready;
    final ownerCanManage = group.isOwner && !ownerControlsRevoked;
    final habitsAsync = ref.watch(activeHabitsProvider);
    final linked = habitsAsync.asData?.value
        .where((habit) => habit.id == group.ownLink?.habitId)
        .firstOrNull;
    final role = group.isOwner ? 'Owner' : 'Member';
    final cadence = model.frequency == GroupFrequency.daily
        ? 'Daily'
        : 'Weekly · ${model.weeklyTarget}-day target';
    final children = <Widget>[
      Text(
        '$role · $active members · $cadence',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: colors.textSecondary),
      ),
      SizedBox(height: spacing.lg),
      if (state.status == GroupControllerStatus.cloudOff ||
          state.status == GroupControllerStatus.offline) ...[
        SbCloudSyncRequiredBanner(
          isCloudOff: state.status == GroupControllerStatus.cloudOff,
          lastUpdated: state.lastUpdated,
          onTurnOnCloudSync: () => context.push(AppRoutes.account),
        ),
        SizedBox(height: spacing.lg),
      ],
      SbSharedStreakHero(group: group),
      SizedBox(height: spacing.lg),
      SbGroupPeriodCard(group: group),
      SizedBox(height: spacing.lg),
      if (group.needsRelink)
        SbInfoBanner(
          title: 'Relink your habit',
          message: "The habit you linked is no longer active. You're still part of this group and your personal streak is untouched. Choose another habit so your check-ins count again. Other members see only your handle and the days you complete it — never your habit's name or notes.",
          icon: Icons.link_off_rounded,
          action: manage
              ? FilledButton.tonal(
                  onPressed: mutationBusy ? null : onRelink,
                  child: const Text('Choose a habit'),
                )
              : null,
        )
      else
        SbLinkedHabitCard(
          habit: linked,
          onChange: manage && !mutationBusy ? onRelink : null,
        ),
      SizedBox(height: spacing.lg),
      if (ownerCanManage && manage)
        SbInviteCodeCard(
          activeInvite: group.activeInvite,
          isFull: active >= 8,
          isBusy: mutationBusy,
          onCopy: () async {
            final invite = group.activeInvite;
            if (invite == null) return;
            try {
              await Clipboard.setData(ClipboardData(text: invite.code));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Code copied')));
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Select and copy the code above.'),
                  ),
                );
              }
            }
          },
          onCreate: onCreateInvite,
          onRevoke: onRevokeInvite,
        ),
      if (mutationError != null) ...[
        SizedBox(height: spacing.lg),
        SbErrorBanner(
          title: mutationTitle ?? 'Change not completed',
          message: groupMutationErrorMessage(mutationError!, join: false),
          onRetry: retryMutation,
        ),
        SizedBox(height: spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: onDismissMutationError,
            child: const Text('Cancel'),
          ),
        ),
      ],
    ];
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        spacing.xl,
        spacing.lg,
        spacing.xl,
        spacing.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _OverviewLoading extends StatelessWidget {
  const _OverviewLoading();
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.all(context.sbSpacing.xl),
    child: Semantics(
      liveRegion: true,
      label: 'Loading your group…',
      child: Column(
        children: [
          for (final height in [180.0, 300.0, 120.0]) ...[
            Container(
              height: height,
              decoration: BoxDecoration(
                color: context.sbColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(context.sbRadii.card),
              ),
            ),
            SizedBox(height: context.sbSpacing.lg),
          ],
          const Text('Loading your group…'),
        ],
      ),
    ),
  );
}

class _OverviewError extends StatelessWidget {
  const _OverviewError({required this.onRetry});
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(context.sbSpacing.xl),
    child: SbErrorBanner(
      title: "Couldn't load this group",
      message: 'There was a problem reading your cached group details. Your personal habits are untouched — please try again. Your data is still on this device — nothing was changed.',
      onRetry: onRetry,
    ),
  );
}
