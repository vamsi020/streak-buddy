import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../../core/config/supabase_providers.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_cloud_widgets.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/sync/sync_contracts.dart';
import '../../../onboarding/application/identity_providers.dart';
import '../../application/account_providers.dart';
import '../../data/cloud_account_repository.dart';
import '../cloud_confirmations.dart';
import '../cloud_ui_helpers.dart';

/// Live **Cloud Sync & Account** card rendered on `/profile` (replacing Slice 1
/// `SbUpcomingFeatureCard`) and reused in hub mode on `/account`.
class CloudSyncCard extends ConsumerStatefulWidget {
  final bool showManageHeaderLink;
  final bool showVisibilitySection;

  const CloudSyncCard({
    super.key,
    this.showManageHeaderLink = true,
    this.showVisibilitySection = true,
  });

  @override
  ConsumerState<CloudSyncCard> createState() => _CloudSyncCardState();
}

class _CloudSyncCardState extends ConsumerState<CloudSyncCard> {
  bool _isEnabling = false;
  String? _inlineError;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleEnableCloudSync(CloudAccountState account) async {
    if (account.isOnline == false) {
      _showMessage('Connect to the internet to enable Cloud Sync.');
      return;
    }

    final choice = await showEnableAnonymousSyncSheet(context);
    if (!mounted) return;

    if (choice == EnableSyncSheetResult.claimInstead) {
      await context.push(AppRoutes.accountClaim);
      return;
    }
    if (choice != EnableSyncSheetResult.enableAnonymous) return;

    setState(() {
      _isEnabling = true;
      _inlineError = null;
    });
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .enableAnonymousCloudSync();
      if (!mounted) return;
      _showMessage('Anonymous Cloud Sync turned on.');
    } on SyncException catch (error) {
      if (!mounted) return;
      setState(() {
        _inlineError = error.code == SyncErrorCode.networkUnavailable
            ? 'Connect to the internet to enable Cloud Sync.'
            : "Couldn't turn on Cloud Sync right now. Your data is safe on "
                  'this device.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError =
            "Couldn't turn on Cloud Sync right now. Your data is safe on this "
            'device.';
      });
    } finally {
      if (mounted) {
        setState(() => _isEnabling = false);
      }
    }
  }

  Future<void> _handleSyncNow() async {
    try {
      final result = await ref
          .read(cloudAccountControllerProvider.notifier)
          .syncNow();
      if (!mounted) return;
      if (result.errorCode == SyncErrorCode.networkUnavailable) {
        _showMessage('Connect to the internet to sync.');
      } else if (result.errorCode != null) {
        _showMessage(describeCloudError(result.errorCode));
      }
    } on SyncException catch (error) {
      _showMessage(describeCloudError(error.code));
    } catch (_) {
      _showMessage("Couldn't sync right now. Your data is safe on this device.");
    }
  }

  Future<void> _handleRetryDeadLetters() async {
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .retryDeadLetters();
      await ref.read(cloudAccountControllerProvider.notifier).syncNow();
    } catch (_) {
      _showMessage("Couldn't retry those changes right now.");
    }
  }

  Future<void> _handleVisibilityChanged(VisibilityTier tier) async {
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .setVisibilityTier(tier);
    } catch (_) {
      _showMessage("Couldn't update visibility right now.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(supabaseConfigProvider);
    if (config.cloudMode == CloudMode.unavailable) {
      return const CloudUnavailableCard();
    }

    final accountAsync = ref.watch(cloudAccountStateProvider);
    final controllerState = ref.watch(cloudAccountControllerProvider);
    final identityAsync = ref.watch(identityControllerProvider);
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return accountAsync.when(
      loading: () => Container(
        height: 180,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(context.sbRadii.card),
        ),
      ),
      error: (_, _) => SbErrorBanner(
        title: "Couldn't load cloud sync status",
        message: 'Your local habits and check-ins are safe on this device.',
        onRetry: () => ref.invalidate(cloudAccountStateProvider),
      ),
      data: (account) {
        final (status, detail) = resolveSyncStatus(account);
        final isOffline = account.isOnline == false;
        final isClaimed = account.accountState == AccountState.claimed;
        final isAnonymousCloud =
            account.accountState == AccountState.anonymousCloud;
        final isLocalOnly = account.accountState == AccountState.localOnly;

        final displayHandle =
            account.primaryHandle ??
            controllerState.primaryHandle ??
            identityAsync.asData?.value.displayHandle;
        final showAccountMergedBanner =
            account.lastSyncError == SyncErrorCode.accountMerged;
        final showSessionExpiredBanner =
            !showAccountMergedBanner &&
            (account.lastSyncError == SyncErrorCode.sessionExpired ||
                account.lastSyncError == SyncErrorCode.invalidToken ||
                account.lastSyncError == SyncErrorCode.authRequired);

        return SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: buildCloudSectionEyebrow(
                      context,
                      'CLOUD SYNC & ACCOUNT',
                    ),
                  ),
                  if (widget.showManageHeaderLink)
                    TextButton(
                      onPressed: () => context.push(AppRoutes.account),
                      child: const Text('Manage'),
                    ),
                ],
              ),
              if (isClaimed) ...[
                SizedBox(height: spacing.xs),
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CloudRolePill(
                      icon: Icons.verified_user_outlined,
                      label: 'Recoverable account',
                      foreground: colors.statusActive.foreground,
                      background: colors.statusActive.container,
                    ),
                    if (displayHandle != null)
                      Text(
                        displayHandle,
                        style: textTheme.labelLarge,
                      ),
                  ],
                ),
              ],
              if (isAnonymousCloud) ...[
                SizedBox(height: spacing.xs),
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  children: [
                    CloudRolePill(
                      icon: Icons.cloud_queue_rounded,
                      label: 'Anonymous cloud backup',
                      foreground: colors.statusProtected.foreground,
                      background: colors.statusProtected.container,
                    ),
                  ],
                ),
              ],
              if (showAccountMergedBanner) ...[
                SizedBox(height: spacing.md),
                SbWarningBanner(
                  title: 'Account claimed — sign in to finish',
                  message:
                      'Sign in with your email code to complete switching to '
                      'your recoverable account.',
                  action: TextButton(
                    onPressed: () => context.push(AppRoutes.accountSignIn),
                    child: const Text('Sign In'),
                  ),
                ),
              ],
              if (showSessionExpiredBanner) ...[
                SizedBox(height: spacing.md),
                SbWarningBanner(
                  title: 'Sign in again to resume sync',
                  message:
                      'Your local data is safe. Sign in with your email code '
                      'to resume cloud sync.',
                  action: TextButton(
                    onPressed: () => context.push(AppRoutes.accountSignIn),
                    child: const Text('Sign In'),
                  ),
                ),
              ],
              SizedBox(height: spacing.md),
              SbSyncStatusRow(
                status: status,
                detail: detail,
                onRetry: status == SbSyncStatus.needsAttention
                    ? _handleRetryDeadLetters
                    : null,
              ),
              if (status == SbSyncStatus.needsAttention) ...[
                SizedBox(height: spacing.sm),
                const SbWarningBanner(
                  title: 'Your data is safe on this device',
                  message:
                      "Some changes couldn't sync. You can retry the changes "
                      "that couldn't sync.",
                ),
              ],
              if (_inlineError != null) ...[
                SizedBox(height: spacing.md),
                SbErrorBanner(
                  title: "Couldn't turn on Cloud Sync",
                  message: _inlineError!,
                  onRetry: () => _handleEnableCloudSync(account),
                ),
              ],
              SizedBox(height: spacing.md),
              if (isLocalOnly) ...[
                Semantics(
                  button: true,
                  label: 'Enable optional anonymous cloud backup',
                  child: FilledButton(
                    onPressed: _isEnabling
                        ? null
                        : () => _handleEnableCloudSync(account),
                    child: _isEnabling
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: colors.brandOnPrimary,
                            ),
                          )
                        : const Text('Enable Cloud Sync'),
                  ),
                ),
                SizedBox(height: spacing.sm),
                OutlinedButton(
                  onPressed: () => context.push(AppRoutes.accountClaim),
                  child: const Text('Claim Account for Recovery'),
                ),
                SizedBox(height: spacing.xs),
                TextButton(
                  onPressed: () => context.push(AppRoutes.accountSignIn),
                  child: const Text('I already have an account'),
                ),
              ],
              if (isAnonymousCloud) ...[
                FilledButton(
                  onPressed: () => context.push(AppRoutes.accountClaim),
                  child: const Text('Claim Account'),
                ),
                SizedBox(height: spacing.sm),
                OutlinedButton(
                  onPressed: account.isSyncing || isOffline
                      ? null
                      : _handleSyncNow,
                  child: const Text('Sync Now'),
                ),
                if (widget.showManageHeaderLink) ...[
                  SizedBox(height: spacing.xs),
                  TextButton(
                    onPressed: () => context.push(AppRoutes.account),
                    child: const Text('Manage Cloud Sync'),
                  ),
                ],
              ],
              if (isClaimed) ...[
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.sm,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: account.isSyncing || isOffline
                          ? null
                          : _handleSyncNow,
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync Now'),
                    ),
                    OutlinedButton(
                      onPressed: () => context.push(AppRoutes.accountDevices),
                      child: const Text('Manage Devices'),
                    ),
                  ],
                ),
                if (widget.showManageHeaderLink) ...[
                  SizedBox(height: spacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => context.push(AppRoutes.account),
                      child: const Text('Account & Data'),
                    ),
                  ),
                ],
              ],
              if (widget.showVisibilitySection) ...[
                SizedBox(height: spacing.lg),
                CloudVisibilitySection(
                  account: account,
                  onChanged: _handleVisibilityChanged,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
