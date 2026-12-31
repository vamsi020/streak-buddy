import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../application/group_controller.dart';
import '../application/group_providers.dart';
import 'widgets/sb_group_widgets.dart';

class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key, this.resultMessage});

  final String? resultMessage;

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.resultMessage case final message?) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Semantics(liveRegion: true, child: Text(message))),
        );
      }
      ref.read(groupsControllerProvider).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(groupsStateProvider);
    final controller = ref.read(groupsControllerProvider);
    final spacing = context.sbSpacing;
    return Scaffold(
      appBar: AppBar(title: const Text('Groups')),
      bottomNavigationBar: const SbBottomNav(currentIndex: 2),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 840;
              final maxWidth = wide ? 1040.0 : 720.0;
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: stateAsync.when(
                    loading: () => const _GroupsLoading(),
                    error: (_, _) =>
                        _GroupsFailure(onRetry: controller.refresh),
                    data: (state) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        spacing.xl,
                        spacing.lg,
                        spacing.xl,
                        spacing.xxl,
                      ),
                      child: _GroupsContent(
                        state: state,
                        onRetry: controller.refresh,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GroupsContent extends StatelessWidget {
  const _GroupsContent({required this.state, required this.onRetry});
  final GroupControllerState state;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final unavailable =
        state.status == GroupControllerStatus.cloudOff ||
        state.status == GroupControllerStatus.offline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SbGroupPrivacyBanner(),
        SizedBox(height: spacing.lg),
        if (state.status == GroupControllerStatus.error) ...[
          _GroupsFailure(onRetry: onRetry),
        ] else ...[
          if (unavailable) ...[
            SbCloudSyncRequiredBanner(
              isCloudOff: state.status == GroupControllerStatus.cloudOff,
              lastUpdated: state.lastUpdated,
              onTurnOnCloudSync: () => context.push(AppRoutes.account),
            ),
            SizedBox(height: spacing.lg),
          ],
          if (state.groups.isEmpty) ...[
            SbSurfaceCard(
              padding: EdgeInsets.all(spacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.groups_2_outlined,
                    size: 40,
                    color: colors.brandPrimary,
                  ),
                  SizedBox(height: spacing.md),
                  Text(
                    'No groups yet',
                    style: textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: spacing.sm),
                  Text(
                    'Start a small group with trusted friends, or join one with an invite code. Everyone links their own personal habit.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  Text(
                    'Only pseudonymous handles and check-in days are shared. Never habit titles, notes, or private writings.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'YOUR GROUPS',
                      style: AppTheme.codeMono(
                        textTheme,
                        color: colors.textSecondary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Text(
                  '${state.groups.length} groups',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            SizedBox(height: spacing.md),
            LayoutBuilder(
              builder: (context, cardConstraints) {
                final twoColumns = cardConstraints.maxWidth >= 640;
                final cards = [
                  for (final group in state.groups)
                    SbGroupCard(
                      group: group,
                      onTap: () =>
                          context.push('/groups/${group.snapshot.group.id}'),
                    ),
                ];
                if (!twoColumns) {
                  return Column(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) SizedBox(height: spacing.md),
                        cards[i],
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < cards.length; i += 2) ...[
                      if (i > 0) SizedBox(height: spacing.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[i]),
                          SizedBox(width: spacing.md),
                          Expanded(
                            child: i + 1 < cards.length
                                ? cards[i + 1]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
          SizedBox(height: spacing.lg),
          if (!unavailable) ...[
            FilledButton.icon(
              onPressed: () => context.push(AppRoutes.newGroup),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create a group'),
            ),
            SizedBox(height: spacing.md),
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.joinGroup),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.sbLinkColor,
              ),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('Join with a code'),
            ),
            SizedBox(height: spacing.md),
          ],
          Text(
            'Your personal streaks and shields never change because of a group.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          if (state.groups.isEmpty &&
              state.status != GroupControllerStatus.cloudOff) ...[
            SizedBox(height: spacing.lg),
            SbInfoBanner(
              title: 'Cloud sync is needed for groups',
              message: 'Creating and joining use optional anonymous cloud sync. Your personal habits keep working offline.',
              neutral: true,
              action: TextButton(
                onPressed: () => context.push(AppRoutes.account),
                child: Text(
                  'Turn on cloud sync',
                  style: TextStyle(color: context.sbLinkColor),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _GroupsLoading extends StatelessWidget {
  const _GroupsLoading();
  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    return SingleChildScrollView(
      padding: EdgeInsets.all(spacing.xl),
      child: Semantics(
        liveRegion: true,
        label: 'Loading your groups…',
        child: Column(
          children: [
            const _Skeleton(height: 110),
            SizedBox(height: spacing.md),
            const _Skeleton(height: 180),
            SizedBox(height: spacing.md),
            const _Skeleton(height: 180),
            SizedBox(height: spacing.md),
            Text(
              'Loading your groups…',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupsFailure extends StatelessWidget {
  const _GroupsFailure({required this.onRetry});
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => SbErrorBanner(
    title: "Couldn't load your groups",
    message: 'There was a problem reading your cached groups. Your personal habits are untouched — please try again. Your data is still on this device — nothing was changed.',
    onRetry: onRetry,
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.height});
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: context.sbColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(context.sbRadii.card),
    ),
  );
}
