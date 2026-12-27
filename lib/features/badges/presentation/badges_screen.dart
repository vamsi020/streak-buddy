import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/badges/badge_catalog.dart';
import '../application/badge_providers.dart';

/// Milestone Badges screen (`/badges`) displaying overall unlock progress and
/// all 7 catalog badges from [badgesWithStatusProvider].
///
/// Badges are monotonic: once unlocked, they remain unlocked permanently.
class BadgesScreen extends ConsumerWidget {
  const BadgesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badgesAsync = ref.watch(badgesWithStatusProvider);
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;

    final loadedBadges = badgesAsync.asData?.value;
    final unlockedCount = loadedBadges == null
        ? 0
        : loadedBadges.where((b) => b.isUnlocked).length;
    final totalCount = loadedBadges?.length ?? BadgeCatalog.all.length;

    final radii = context.sbRadii;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Milestone Badges'),
        actions: [
          if (loadedBadges != null)
            Padding(
              padding: EdgeInsets.only(right: spacing.lg),
              child: Center(
                // Match Material's AppBar title text-scale clamp so the
                // summary pill never overflows the action row at 2.0x.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.34,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.md,
                      vertical: spacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.warningContainer,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(
                        color: colors.warning.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$unlockedCount / $totalCount unlocked',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.onWarningContainer,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: const SbBottomNav(currentIndex: 1),
      body: SafeArea(
        child: badgesAsync.when(
          loading: () => _BadgesLoadingSkeleton(spacing: spacing),
          error: (_, _) => Center(
            child: Padding(
              padding: EdgeInsets.all(spacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SbErrorBanner(
                  title: "Couldn't load badges",
                  message:
                      'There was a problem reading your milestone badges from '
                      'local storage. Please try again.',
                  onRetry: () {
                    ref.invalidate(badgesWithStatusProvider);
                  },
                ),
              ),
            ),
          ),
          data: (badges) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final columns = width >= 840 && textScale <= 1.5
                    ? 3
                    : width >= 600 && textScale <= 1.5
                    ? 2
                    : 1;
                final maxWidth = columns == 3
                    ? 960.0
                    : columns == 2
                    ? 720.0
                    : 640.0;

                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.lg,
                        spacing.lg,
                        spacing.lg,
                        spacing.xxl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _BadgesProgressBanner(
                            unlockedCount: unlockedCount,
                            totalCount: badges.length,
                          ),
                          SizedBox(height: spacing.lg),
                          if (columns == 1)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < badges.length; i++) ...[
                                  if (i > 0) SizedBox(height: spacing.md),
                                  SbBadgeCard(badge: badges[i]),
                                ],
                              ],
                            )
                          else
                            _AdaptiveBadgeRows(
                              badges: badges,
                              columns: columns,
                              gap: spacing.md,
                            ),
                          if (unlockedCount == 0) ...[
                            SizedBox(height: spacing.xl),
                            Align(
                              alignment: Alignment.center,
                              child: OutlinedButton(
                                onPressed: () => context.go(AppRoutes.today),
                                child: const Text('Back to Today'),
                              ),
                            ),
                          ],
                          SizedBox(height: spacing.lg),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BadgesProgressBanner extends StatelessWidget {
  final int unlockedCount;
  final int totalCount;

  const _BadgesProgressBanner({
    required this.unlockedCount,
    required this.totalCount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final progress = totalCount <= 0
        ? 0.0
        : (unlockedCount / totalCount).clamp(0.0, 1.0);
    final percent = (progress * 100).round();

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Milestone Progress',
                  style: textTheme.titleMedium,
                ),
              ),
              SizedBox(width: spacing.sm),
              Text(
                '$percent%',
                style: textTheme.titleMedium?.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(radii.pill),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: context.sbDuration(const Duration(milliseconds: 220)),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: colors.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(colors.brandPrimary),
              ),
            ),
          ),
          SizedBox(height: spacing.sm),
          Text(
            'Badges stay unlocked forever, even if a streak resets.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _AdaptiveBadgeRows extends StatelessWidget {
  final List<BadgeWithStatus> badges;
  final int columns;
  final double gap;

  const _AdaptiveBadgeRows({
    required this.badges,
    required this.columns,
    required this.gap,
  });

  @override
  Widget build(BuildContext context) {
    final rowCount = (badges.length + columns - 1) ~/ columns;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < rowCount; row++) ...[
          if (row > 0) SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var col = 0; col < columns; col++) ...[
                  if (col > 0) SizedBox(width: gap),
                  Expanded(
                    child: (row * columns + col) < badges.length
                        ? SbBadgeCard(badge: badges[row * columns + col])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Displays a single milestone badge card with non-color-only unlocked vs
/// locked differentiation (checkmark + unlock date vs lock icon + criterion).
class SbBadgeCard extends StatelessWidget {
  final BadgeWithStatus badge;

  const SbBadgeCard({super.key, required this.badge});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final isUnlocked = badge.isUnlocked;
    final definition = badge.definition;
    final unlockDateText = badge.unlock == null
        ? null
        : _formatShortDate(badge.unlock!.unlockedAt.toLocal());

    final accentContainer = isUnlocked
        ? (definition.id == BadgeCatalog.shieldSaver
              ? colors.statusProtected.container
              : colors.brandPrimaryContainer)
        : colors.surfaceSubtle;
    final accentForeground = isUnlocked
        ? (definition.id == BadgeCatalog.shieldSaver
              ? colors.statusProtected.foreground
              : colors.brandOnPrimaryContainer)
        : colors.textSecondary;

    final statusBg = isUnlocked
        ? colors.statusActive.container
        : colors.surfaceSubtle;
    final statusFg = isUnlocked
        ? colors.statusActive.foreground
        : colors.textSecondary;

    final semanticLabel = isUnlocked
        ? '${definition.title}, unlocked on $unlockDateText'
        : '${definition.title}, locked. ${definition.description}';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          backgroundColor: isUnlocked
              ? colors.surfaceCard
              : colors.surfaceSubtle,
          borderColor: isUnlocked
              ? accentForeground.withValues(alpha: 0.25)
              : colors.borderHairline,
          padding: EdgeInsets.all(spacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accentContainer,
                  borderRadius: BorderRadius.circular(radii.iconBox),
                ),
                child: Icon(
                  isUnlocked
                      ? _badgeIconFor(definition.id)
                      : Icons.lock_outline_rounded,
                  color: accentForeground,
                  size: 22,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: spacing.sm,
                      runSpacing: spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          definition.title,
                          style: textTheme.titleMedium?.copyWith(
                            color: isUnlocked
                                ? colors.textPrimary
                                : colors.textSecondary,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.sm,
                            vertical: spacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(radii.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isUnlocked
                                    ? Icons.check_circle_rounded
                                    : Icons.lock_outline_rounded,
                                size: 12,
                                color: statusFg,
                              ),
                              SizedBox(width: spacing.xs),
                              Text(
                                isUnlocked ? 'Unlocked' : 'Locked',
                                style: textTheme.labelMedium?.copyWith(
                                  color: statusFg,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: spacing.xs),
                    Text(
                      isUnlocked
                          ? 'Unlocked $unlockDateText'
                          : definition.description,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _badgeIconFor(String badgeId) {
  return switch (badgeId) {
    BadgeCatalog.firstCheckIn => Icons.flag_rounded,
    BadgeCatalog.streak3 => Icons.bolt_rounded,
    BadgeCatalog.streak7 => Icons.local_fire_department_rounded,
    BadgeCatalog.streak14 => Icons.whatshot_rounded,
    BadgeCatalog.streak30 => Icons.workspace_premium_rounded,
    BadgeCatalog.streak100 => Icons.military_tech_rounded,
    BadgeCatalog.shieldSaver => Icons.shield_rounded,
    _ => Icons.emoji_events_rounded,
  };
}

class _BadgesLoadingSkeleton extends StatelessWidget {
  final StreakBuddySpacing spacing;

  const _BadgesLoadingSkeleton({required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;

    return ListView.separated(
      padding: EdgeInsets.all(spacing.lg),
      itemCount: 4,
      separatorBuilder: (_, _) => SizedBox(height: spacing.md),
      itemBuilder: (_, _) => Container(
        height: 84,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radii.card),
        ),
      ),
    );
  }
}

String _formatShortDate(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
}
