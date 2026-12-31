import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../account/application/account_providers.dart';
import '../../account/presentation/cloud_ui_helpers.dart';
import '../../account/presentation/widgets/cloud_sync_card.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../habits/application/habit_providers.dart';
import '../../habits/data/habit_repository.dart';
import '../../onboarding/application/identity_providers.dart';

/// Anonymous Profile & Settings screen (`/profile`) displaying the device's
/// zero-PII cryptographic identity, state-aware storage reminder, live Cloud
/// Sync & Account card, Appearance theme switcher, and archived habits
/// restoration.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final Set<String> _restoringHabitIds = <String>{};

  Future<void> _copyFingerprint(String fingerprint) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: fingerprint));
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text('Fingerprint copied'),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text("Couldn't copy fingerprint"),
          ),
        );
    }
  }

  Future<void> _restoreHabit(Habit habit) async {
    if (_restoringHabitIds.contains(habit.id)) return;
    setState(() => _restoringHabitIds.add(habit.id));
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await controller.unarchiveHabit(habitId: habit.id);
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text("Restored '${habit.title}' to Today"),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not restore this habit')),
        );
    } finally {
      if (mounted) {
        setState(() => _restoringHabitIds.remove(habit.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final identityAsync = ref.watch(identityControllerProvider);
    final archivedAsync = ref.watch(archivedHabitsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final config = ref.watch(supabaseConfigProvider);
    final cloudAccountState = config.cloudMode == CloudMode.available
        ? ref.watch(cloudAccountStateProvider).asData?.value.accountState ??
              AccountState.localOnly
        : AccountState.localOnly;
    final spacing = context.sbSpacing;

    final colors = context.sbColors;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Privacy'),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: spacing.lg),
            child: Center(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.34,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.md,
                    vertical: spacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(radii.pill),
                    border: Border.all(color: colors.borderHairline, width: 1),
                  ),
                  child: Text(
                    'ANONYMOUS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        AppTheme.codeMono(
                          textTheme,
                          color: colors.textSecondary,
                        ).copyWith(
                          fontSize: textTheme.labelSmall?.fontSize,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const SbBottomNav(currentIndex: 2),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 840;

            final identitySection = identityAsync.when(
              loading: () => const _ProfileCardSkeleton(height: 180),
              error: (_, _) => SbErrorBanner(
                title: "Couldn't load identity",
                message:
                    'There was a problem reading your local cryptographic '
                    'identity. Please try again.',
                onRetry: () {
                  ref.read(identityControllerProvider.notifier).retry();
                },
              ),
              data: (identity) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SbIdentityCard(
                    identity: identity,
                    onCopyFingerprint: () =>
                        _copyFingerprint(identity.publicKeyFingerprint),
                  ),
                  SizedBox(height: spacing.lg),
                  CloudStorageReminderCard(
                    identity: identity,
                    accountState: cloudAccountState,
                    cloudMode: config.cloudMode,
                  ),
                ],
              ),
            );

            final cloudSection = const CloudSyncCard();

            final reflectionsSection = _PulseReflectionsCard(
              onTap: () => context.push(AppRoutes.pulseQuestions),
            );
            final groupsSection = _HabitGroupsCard(
              onTap: () => context.push(AppRoutes.groups),
            );

            final appearanceSection = _AppearanceCard(
              themeMode: themeMode,
              onThemeModeChanged: (mode) {
                ref.read(themeModeProvider.notifier).setThemeMode(mode);
              },
            );

            final archivedSection = _ArchivedHabitsSection(
              archivedAsync: archivedAsync,
              restoringHabitIds: _restoringHabitIds,
              onRestore: _restoreHabit,
              onRetry: () => ref.invalidate(archivedHabitsProvider),
            );

            final versionSuffix = config.cloudMode == CloudMode.available
                ? 'Cloud Enabled'
                : 'Local Only';
            final versionCaption = Padding(
              padding: EdgeInsets.symmetric(vertical: spacing.sm),
              child: Text(
                'Streak Buddy · v1.0.0 ($versionSuffix)',
                textAlign: TextAlign.center,
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            );

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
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
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  identitySection,
                                  SizedBox(height: spacing.lg),
                                  cloudSection,
                                  SizedBox(height: spacing.lg),
                                  reflectionsSection,
                                  SizedBox(height: spacing.lg),
                                  groupsSection,
                                ],
                              ),
                            ),
                            SizedBox(width: spacing.xxl),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  appearanceSection,
                                  SizedBox(height: spacing.lg),
                                  archivedSection,
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: spacing.lg),
                        versionCaption,
                      ],
                    ),
                  ),
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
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
                      identitySection,
                      SizedBox(height: spacing.lg),
                      cloudSection,
                      SizedBox(height: spacing.lg),
                      reflectionsSection,
                      SizedBox(height: spacing.lg),
                      groupsSection,
                      SizedBox(height: spacing.lg),
                      appearanceSection,
                      SizedBox(height: spacing.lg),
                      archivedSection,
                      SizedBox(height: spacing.md),
                      versionCaption,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Displays the device-bound zero-PII anonymous identity with deterministic
/// handle, anonymous ID, grouped monospace fingerprint, and one-tap copy button.
class SbIdentityCard extends StatelessWidget {
  final AnonymousIdentity identity;
  final VoidCallback onCopyFingerprint;

  const SbIdentityCard({
    super.key,
    required this.identity,
    required this.onCopyFingerprint,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final initials = _handleInitials(identity.displayHandle);
    final monoSectionStyle =
        AppTheme.codeMono(textTheme, color: colors.textSecondary).copyWith(
          fontSize: textTheme.labelSmall?.fontSize,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        );

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.brandPrimaryContainer,
                  borderRadius: BorderRadius.circular(radii.iconBox),
                  border: Border.all(
                    color: colors.brandPrimary.withValues(alpha: 0.25),
                    width: 1,
                  ),
                ),
                child: Text(
                  initials,
                  style: textTheme.labelLarge?.copyWith(
                    color: colors.brandOnPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      identity.displayHandle,
                      style: textTheme.headlineMedium,
                    ),
                    Text(
                      'Local Ed25519 identity',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.lg),
          Text('ANONYMOUS ID', style: monoSectionStyle),
          SizedBox(height: spacing.xs),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.control),
              border: Border.all(color: colors.borderHairline, width: 1),
            ),
            child: Text(
              identity.anonymousId,
              style: AppTheme.codeMono(textTheme, color: colors.textPrimary)
                  .copyWith(
                    fontWeight: FontWeight.w400,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
            ),
          ),
          SizedBox(height: spacing.md),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.control),
              border: Border.all(color: colors.borderHairline, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PUBLIC KEY FINGERPRINT', style: monoSectionStyle),
                SizedBox(height: spacing.xs),
                Semantics(
                  label:
                      'Public key fingerprint: ${identity.publicKeyFingerprint}',
                  child: ExcludeSemantics(
                    child: Text(
                      identity.publicKeyFingerprint,
                      style:
                          AppTheme.codeMono(
                            textTheme,
                            color: colors.textPrimary,
                          ).copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                    ),
                  ),
                ),
                SizedBox(height: spacing.md),
                SizedBox(
                  width: double.infinity,
                  child: Semantics(
                    button: true,
                    label: 'Copy public key fingerprint to clipboard',
                    child: FilledButton.tonalIcon(
                      onPressed: onCopyFingerprint,
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Fingerprint'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseReflectionsCard extends StatelessWidget {
  final VoidCallback onTap;

  const _PulseReflectionsCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'Private Reflections. Browse prompts and write encrypted reflections.',
      child: SbSurfaceCard(
        onTap: onTap,
        padding: EdgeInsets.all(spacing.lg),
        child: ExcludeSemantics(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.statusActive.container,
                  borderRadius: BorderRadius.circular(radii.iconBox),
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  color: colors.statusActive.foreground,
                  size: 20,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Private Reflections', style: textTheme.titleMedium),
                    Text(
                      'Encrypted thoughts & weekly prompts',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitGroupsCard extends StatelessWidget {
  const _HabitGroupsCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Habit Groups. Create or join a private habit-only squad.',
      child: SbSurfaceCard(
        onTap: onTap,
        padding: EdgeInsets.all(spacing.lg),
        child: ExcludeSemantics(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.brandPrimaryContainer,
                  borderRadius: BorderRadius.circular(radii.iconBox),
                ),
                child: Icon(
                  Icons.groups_2_outlined,
                  color: colors.brandOnPrimaryContainer,
                  size: 20,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Habit Groups', style: textTheme.titleMedium),
                    Text(
                      'Private, habit-only squads',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const _AppearanceCard({
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'APPEARANCE',
              style: AppTheme.codeMono(textTheme, color: colors.textSecondary)
                  .copyWith(
                    fontSize: textTheme.labelSmall?.fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
            ),
          ),
          SizedBox(height: spacing.md),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text('System'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text('Light'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text('Dark'),
              ),
            ],
            selected: {themeMode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onThemeModeChanged(selection.first);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _ArchivedHabitsSection extends StatelessWidget {
  final AsyncValue<List<Habit>> archivedAsync;
  final Set<String> restoringHabitIds;
  final ValueChanged<Habit> onRestore;
  final VoidCallback onRetry;

  const _ArchivedHabitsSection({
    required this.archivedAsync,
    required this.restoringHabitIds,
    required this.onRestore,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final loadedCount = archivedAsync.asData?.value.length;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Archived Habits', style: textTheme.titleMedium),
                ),
              ),
              if (loadedCount != null)
                Text(
                  '$loadedCount archived',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
            ],
          ),
          SizedBox(height: spacing.md),
          archivedAsync.when(
            loading: () => const _ProfileCardSkeleton(height: 64),
            error: (_, _) => SbErrorBanner(
              title: "Couldn't load archived habits",
              message: 'Please try again.',
              onRetry: onRetry,
            ),
            data: (habits) {
              if (habits.isEmpty) {
                return Text(
                  'No archived habits — archived habits appear here so you '
                  'can restore them anytime.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < habits.length; i++) ...[
                    if (i > 0) Divider(height: spacing.lg),
                    SbArchivedHabitRow(
                      habit: habits[i],
                      isRestoring: restoringHabitIds.contains(habits[i].id),
                      onRestore: () => onRestore(habits[i]),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Row displaying an archived habit with its icon, color accent, title,
/// archived date, and a one-tap **"Restore"** button returning it to Today.
class SbArchivedHabitRow extends StatelessWidget {
  final Habit habit;
  final bool isRestoring;
  final VoidCallback onRestore;

  const SbArchivedHabitRow({
    super.key,
    required this.habit,
    required this.isRestoring,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final accent = colors.habitAccent(habit.colorKey);
    final archivedDateText = habit.archivedAt == null
        ? 'Archived'
        : 'Archived ${_formatShortDate(habit.archivedAt!.toLocal())}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.container,
            borderRadius: BorderRadius.circular(radii.iconBox),
          ),
          child: Icon(
            HabitIcons.iconFor(habit.iconKey),
            color: accent.onContainer,
            size: 20,
          ),
        ),
        SizedBox(width: spacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                habit.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
              Text(
                archivedDateText,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: spacing.sm),
        OutlinedButton(
          onPressed: isRestoring ? null : onRestore,
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.pill),
            ),
            foregroundColor: colors.brandOnPrimaryContainer,
            backgroundColor: colors.brandPrimaryContainer,
            side: BorderSide(
              color: colors.brandPrimary.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: const Text('Restore'),
        ),
      ],
    );
  }
}

class _ProfileCardSkeleton extends StatelessWidget {
  final double height;

  const _ProfileCardSkeleton({required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: context.sbColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(context.sbRadii.card),
      ),
    );
  }
}

String _handleInitials(String handle) {
  final parts = handle
      .split(RegExp(r'[-_\s]+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length >= 2) {
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  final cleaned = handle.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  if (cleaned.length >= 2) {
    return cleaned.substring(0, 2).toUpperCase();
  }
  return cleaned.isEmpty ? 'SB' : cleaned.toUpperCase();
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
