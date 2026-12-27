import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/crypto/identity_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../habits/application/habit_providers.dart';
import '../../habits/data/habit_repository.dart';
import '../../onboarding/application/identity_providers.dart';

/// Anonymous Profile & Settings screen (`/profile`) displaying the device's
/// zero-PII cryptographic identity, Appearance theme switcher, Device-Loss
/// Reminder banner, non-interactive Slice 2 informational card, and archived
/// habits restoration.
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
    final spacing = context.sbSpacing;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Privacy'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push(AppRoutes.badges),
            icon: const Icon(Icons.emoji_events_outlined, size: 20),
            label: const Text('Badges'),
          ),
          SizedBox(width: spacing.xs),
        ],
      ),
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
                  _DeviceLossReminderCard(identity: identity),
                ],
              ),
            );

            final slice2Section = const SbUpcomingFeatureCard();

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

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(spacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              identitySection,
                              SizedBox(height: spacing.lg),
                              slice2Section,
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
                  ),
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      identitySection,
                      SizedBox(height: spacing.lg),
                      appearanceSection,
                      SizedBox(height: spacing.lg),
                      slice2Section,
                      SizedBox(height: spacing.lg),
                      archivedSection,
                      SizedBox(height: spacing.lg),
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
                decoration: BoxDecoration(
                  color: colors.brandPrimaryContainer,
                  borderRadius: BorderRadius.circular(radii.control),
                ),
                child: Icon(
                  Icons.fingerprint_rounded,
                  color: colors.brandOnPrimaryContainer,
                  size: 24,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Anonymous Identity',
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    Text(
                      identity.displayHandle,
                      style: textTheme.headlineMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.lg),
          Text(
            'Anonymous ID',
            style: textTheme.labelMedium?.copyWith(color: colors.textSecondary),
          ),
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
            ),
            child: Text(
              identity.anonymousId,
              style: AppTheme.codeMono(
                textTheme,
                color: colors.textPrimary,
              ).copyWith(
                fontWeight: FontWeight.w400,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
          SizedBox(height: spacing.md),
          Text(
            'Public Key Fingerprint',
            style: textTheme.labelMedium?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.xs),
          Semantics(
            label: 'Public key fingerprint: ${identity.publicKeyFingerprint}',
            child: ExcludeSemantics(
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.md,
                  vertical: spacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radii.control),
                ),
                child: Text(
                  identity.publicKeyFingerprint,
                  style: AppTheme.codeMono(
                    textTheme,
                    color: colors.textPrimary,
                  ).copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.lg),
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
    );
  }
}

class _DeviceLossReminderCard extends StatelessWidget {
  final AnonymousIdentity identity;

  const _DeviceLossReminderCard({required this.identity});

  @override
  Widget build(BuildContext context) {
    final acknowledgedAt = identity.disclosureAcknowledgedAt;
    final timestampLine = acknowledgedAt == null
        ? 'Device-loss notice has not been acknowledged yet.'
        : 'Device-loss notice acknowledged on '
              '${_formatShortDate(acknowledgedAt.toLocal())}.';

    return SbWarningBanner(
      title: 'Local-Only Storage',
      message:
          'Your cryptographic key and streak history are stored only on this '
          'device in Slice 1. Clearing app storage or losing your device '
          'cannot be undone. $timestampLine',
      icon: Icons.security_rounded,
    );
  }
}

/// Strictly non-interactive informational placeholder for Slice 2 cloud sync
/// and cryptographic account claiming.
class SbUpcomingFeatureCard extends StatelessWidget {
  const SbUpcomingFeatureCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label:
          'Cloud Sync and Claim Account, coming in Slice 2. Optional cloud '
          'backup, multi-device sync, and cryptographic account claiming will '
          'use this device keypair.',
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          backgroundColor: colors.surfaceSubtle,
          borderColor: colors.borderHairline,
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    Icons.cloud_outlined,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: spacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceCard,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(
                        color: colors.borderHairline,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      'Coming soon',
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.sm),
              Text(
                'Cloud Sync & Claim Account — Coming in Slice 2',
                style: textTheme.titleMedium,
              ),
              SizedBox(height: spacing.xs),
              Text(
                'Optional cloud backup, multi-device sync, and cryptographic '
                'account claiming will arrive in Slice 2 using this device\'s '
                'existing keypair.',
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

class _AppearanceCard extends StatelessWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const _AppearanceCard({
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Appearance', style: textTheme.titleMedium),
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
                  '$loadedCount',
                  style: textTheme.labelLarge?.copyWith(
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
            borderRadius: BorderRadius.circular(radii.control),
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
