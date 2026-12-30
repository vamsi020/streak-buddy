import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../account/application/account_providers.dart';
import '../application/pulse_providers.dart';
import '../data/pulse_recovery_service.dart';
import '../data/pulse_writing_repository.dart';
import 'widgets/pulse_delete_sheet.dart';
import 'widgets/pulse_formatters.dart';
import 'widgets/sb_pulse_quota_card.dart';
import 'widgets/sb_pulse_writing_card.dart';

/// Author-only archive of encrypted Social Pulse writings (`/pulse/writings`).
///
/// Groups non-deleted writings by local calendar `week_key`, provides live
/// client-side search strictly when unlocked, surfaces truthful sync status
/// chips, and renders a calm **Locked State** placeholder (never raw
/// ciphertext) when rows cannot be decrypted with the local key.
class PulseMyWritingsScreen extends ConsumerStatefulWidget {
  const PulseMyWritingsScreen({super.key});

  @override
  ConsumerState<PulseMyWritingsScreen> createState() =>
      _PulseMyWritingsScreenState();
}

class _PulseMyWritingsScreenState extends ConsumerState<PulseMyWritingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      final next = _searchController.text;
      if (next != _searchQuery) {
        setState(() => _searchQuery = next);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  PulseSyncState _resolveTargetSyncState() {
    final config = ref.read(supabaseConfigProvider);
    if (config.cloudMode != CloudMode.available) {
      return PulseSyncState.localOnly;
    }
    final accountState = ref.read(cloudAccountStateProvider).asData?.value;
    if (accountState == null ||
        accountState.accountState == AccountState.localOnly) {
      return PulseSyncState.localOnly;
    }
    return PulseSyncState.pending;
  }

  Future<void> _confirmDelete(PulseDecryptedWriting writing) async {
    final currentWeekKey = weekKeyStringForLocalDate(
      ref.read(localDateClockProvider).todayLocalDate(),
    );
    final isCurrentWeek = writing.metadata.weekKey == currentWeekKey;
    final confirmed = await showPulseDeleteConfirmationSheet(
      context: context,
      isCurrentWeek: isCurrentWeek,
    );
    if (!confirmed || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pulseWritingRepositoryProvider).deleteWriting(
            writingId: writing.metadata.id,
            syncState: _resolveTargetSyncState(),
            draftKey: pulseEditDraftKey(writing.metadata.id),
          );
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(
              isCurrentWeek
                  ? 'Writing deleted — slot refilled'
                  : 'Writing deleted',
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Couldn't delete this writing right now."),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final writingsAsync = ref.watch(pulseWritingsProvider);
    final quotaAsync = ref.watch(pulseQuotaProvider);
    final vaultStateAsync = ref.watch(pulseVaultStateProvider);
    final questionsAsync = ref.watch(
      pulseQuestionsProvider(const PulseQuestionsFilter()),
    );

    final currentWeekKey = weekKeyStringForLocalDate(
      ref.read(localDateClockProvider).todayLocalDate(),
    );
    final quota = quotaAsync.asData?.value ??
        PulseQuotaSnapshot(
          weekKey: currentWeekKey,
          used: 0,
          limit: kPulseWeeklyQuotaLimit,
          remaining: kPulseWeeklyQuotaLimit,
          canCreate: true,
          canExtend: true,
          activeWritingIds: const <String>[],
        );

    final questionLabels = <String, String>{
      for (final q in questionsAsync.asData?.value ?? const <PulseQuestion>[])
        q.id: q.prompt,
    };

    final allWritings =
        writingsAsync.asData?.value ?? const <PulseDecryptedWriting>[];
    final hasLockedRows = allWritings.any((w) => w.isLocked);
    final vaultState =
        vaultStateAsync.asData?.value ?? PulseVaultState.unlocked;
    final showSearch =
        allWritings.isNotEmpty &&
        !hasLockedRows &&
        vaultState == PulseVaultState.unlocked;
    final showKeyConflictBanner =
        vaultState == PulseVaultState.keyConflictHold;
    final showReencryptBanner = vaultState == PulseVaultState.reencrypting;
    final showLockedBanner =
        !showKeyConflictBanner &&
        !showReencryptBanner &&
        (hasLockedRows || vaultState == PulseVaultState.lockedNewDevice);

    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: const Text('My writings')),
        actions: [
          TextButton.icon(
            onPressed: () => context.push(AppRoutes.pulseQuestions),
            icon: const Icon(Icons.explore_outlined, size: 18),
            label: const Text('Questions'),
          ),
          IconButton(
            onPressed: () => context.push(AppRoutes.pulseRecovery),
            tooltip: 'Recovery key',
            icon: const Icon(Icons.key_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth >= 840 ? 1040.0 : 680.0;

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          spacing.lg,
                          spacing.md,
                          spacing.lg,
                          spacing.fabClearance,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SbPulseQuotaCard(quota: quota, compact: true),
                            if (showKeyConflictBanner) ...[
                              SizedBox(height: spacing.md),
                              SbInfoBanner(
                                neutral: true,
                                icon: Icons.sync_problem_rounded,
                                title: 'Account key conflict',
                                message:
                                    'Another key is attached to this account. '
                                    'Outgoing sync is paused safely until you '
                                    'unlock your account key and re-encrypt '
                                    'your local writings.',
                                action: FilledButton.icon(
                                  onPressed: () =>
                                      context.push(AppRoutes.pulseRecovery),
                                  icon: const Icon(Icons.key_rounded, size: 18),
                                  label: const Text('Unlock & re-encrypt'),
                                ),
                              ),
                            ] else if (showReencryptBanner) ...[
                              SizedBox(height: spacing.md),
                              SbInfoBanner(
                                neutral: true,
                                icon: Icons.sync_rounded,
                                title: 'Re-encryption paused',
                                message:
                                    'Re-encryption was paused partway through. '
                                    'Outgoing sync is held safely until it '
                                    'finishes.',
                                action: FilledButton.icon(
                                  onPressed: () =>
                                      context.push(AppRoutes.pulseRecovery),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Resume re-encryption'),
                                ),
                              ),
                            ] else if (showLockedBanner) ...[
                              SizedBox(height: spacing.md),
                              SbInfoBanner(
                                neutral: true,
                                icon: Icons.lock_outline_rounded,
                                title: 'Your writings are encrypted',
                                message:
                                    'Enter your recovery code or passphrase to '
                                    'unlock them on this device.',
                                action: FilledButton.icon(
                                  onPressed: () =>
                                      context.push(AppRoutes.pulseRecovery),
                                  icon: const Icon(Icons.key_rounded, size: 18),
                                  label: const Text('Unlock writings'),
                                ),
                              ),
                            ],
                            if (showSearch) ...[
                              SizedBox(height: spacing.md),
                              TextField(
                                controller: _searchController,
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  hintText: 'Search your writings…',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _searchQuery.isEmpty
                                      ? null
                                      : IconButton(
                                          onPressed: () =>
                                              _searchController.clear(),
                                          tooltip: 'Clear search',
                                          icon: const Icon(Icons.close_rounded),
                                        ),
                                ),
                              ),
                            ],
                            SizedBox(height: spacing.lg),
                            writingsAsync.when(
                              loading: () => const Center(
                                child: CircularProgressIndicator(),
                              ),
                              error: (_, _) => SbErrorBanner(
                                title: "Couldn't load writings",
                                message:
                                    'There was a problem reading your local '
                                    'encrypted writings. Please try again.',
                                onRetry: () =>
                                    ref.invalidate(pulseWritingsProvider),
                              ),
                              data: (writings) {
                                if (writings.isEmpty) {
                                  return _EmptyWritingsCard(
                                    canCreate: quota.canCreate,
                                    onBrowseQuestions: () =>
                                        context.push(AppRoutes.pulseQuestions),
                                    onFreeWrite: () =>
                                        context.push(AppRoutes.pulseWrite),
                                  );
                                }

                                final trimmedQuery = _searchQuery
                                    .trim()
                                    .toLowerCase();
                                final filtered =
                                    (!showSearch || trimmedQuery.isEmpty)
                                    ? writings
                                    : writings
                                          .where((w) {
                                            if (w.isLocked) return false;
                                            final body = (w.plaintext ?? '')
                                                .toLowerCase();
                                            final prompt =
                                                (w.metadata.questionId == null
                                                        ? ''
                                                        : (questionLabels[w
                                                                  .metadata
                                                                  .questionId!] ??
                                                              ''))
                                                    .toLowerCase();
                                            return body.contains(
                                                  trimmedQuery,
                                                ) ||
                                                prompt.contains(trimmedQuery);
                                          })
                                          .toList(growable: false);

                                if (filtered.isEmpty) {
                                  return SbSurfaceCard(
                                    padding: EdgeInsets.all(spacing.xl),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          "No writings match '${_searchQuery.trim()}'.",
                                          style: textTheme.titleMedium,
                                        ),
                                        SizedBox(height: spacing.md),
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: OutlinedButton(
                                            onPressed: () =>
                                                _searchController.clear(),
                                            child: const Text('Clear search'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                final grouped =
                                    <String, List<PulseDecryptedWriting>>{};
                                for (final writing in filtered) {
                                  grouped
                                      .putIfAbsent(
                                        writing.metadata.weekKey,
                                        () => <PulseDecryptedWriting>[],
                                      )
                                      .add(writing);
                                }
                                final weekKeys = grouped.keys.toList()
                                  ..sort((a, b) => b.compareTo(a));

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var wIndex = 0;
                                      wIndex < weekKeys.length;
                                      wIndex++
                                    ) ...[
                                      if (wIndex > 0)
                                        SizedBox(height: spacing.xl),
                                      Semantics(
                                        header: true,
                                        child: Text(
                                          formatPulseWeekHeading(
                                            weekKeys[wIndex],
                                            currentWeekKey,
                                          ),
                                          style: textTheme.labelLarge?.copyWith(
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: spacing.sm),
                                      for (
                                        var i = 0;
                                        i < grouped[weekKeys[wIndex]]!.length;
                                        i++
                                      ) ...[
                                        if (i > 0) SizedBox(height: spacing.md),
                                        Builder(
                                          builder: (context) {
                                            final item =
                                                grouped[weekKeys[wIndex]]![i];
                                            return SbPulseWritingCard(
                                              writing: item,
                                              questionLabel:
                                                  item.metadata.questionId ==
                                                      null
                                                  ? null
                                                  : questionLabels[item
                                                        .metadata
                                                        .questionId!],
                                              onTap: () {
                                                if (item.isLocked) {
                                                  context.push(
                                                    AppRoutes.pulseRecovery,
                                                  );
                                                } else {
                                                  context.push(
                                                    '/pulse/writings/${item.metadata.id}',
                                                  );
                                                }
                                              },
                                              onDelete: () =>
                                                  _confirmDelete(item),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ],
                                );
                              },
                            ),
                            SizedBox(height: spacing.xl),
                            Text(
                              'Automated crisis support detection runs only '
                              'when online classification is active. Local-only '
                              'writings are not scanned on-device.',
                              textAlign: TextAlign.center,
                              style: textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: colors.surfaceCanvas,
                        border: Border(
                          top: BorderSide(
                            color: colors.borderHairline,
                            width: 1,
                          ),
                        ),
                      ),
                      padding: EdgeInsets.all(spacing.lg),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: quota.canCreate
                              ? () => context.push(AppRoutes.pulseWrite)
                              : null,
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Free write'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EmptyWritingsCard extends StatelessWidget {
  final bool canCreate;
  final VoidCallback onBrowseQuestions;
  final VoidCallback onFreeWrite;

  const _EmptyWritingsCard({
    required this.canCreate,
    required this.onBrowseQuestions,
    required this.onFreeWrite,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 32,
            color: colors.statusActive.foreground,
          ),
          SizedBox(height: spacing.md),
          Text(
            'Your reflections stay private here.',
            style: textTheme.titleLarge,
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Write freely or explore a prompt. Everything is encrypted on your device.',
            style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.lg),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              FilledButton(
                onPressed: onBrowseQuestions,
                child: const Text('Browse questions'),
              ),
              OutlinedButton(
                onPressed: canCreate ? onFreeWrite : null,
                child: const Text('Free write'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
