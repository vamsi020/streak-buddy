import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../onboarding/application/identity_providers.dart';
import '../application/account_providers.dart';
import '../data/cloud_account_repository.dart';
import 'cloud_confirmations.dart';
import 'cloud_ui_helpers.dart';
import 'widgets/cloud_sync_card.dart';

/// Dedicated **Cloud Sync & Account** hub (`/account`), separating everyday
/// safe controls from destructive remote-deletion actions.
class AccountHubScreen extends ConsumerStatefulWidget {
  const AccountHubScreen({super.key});

  @override
  ConsumerState<AccountHubScreen> createState() => _AccountHubScreenState();
}

class _AccountHubScreenState extends ConsumerState<AccountHubScreen> {
  bool _isBusy = false;
  String? _actionError;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleTurnOffCloudSync() async {
    final confirmed = await showTurnOffCloudSyncDialog(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _isBusy = true;
      _actionError = null;
    });
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .disableCloudSync(deleteRemote: false);
      if (!mounted) return;
      _showMessage('Cloud Sync turned off. Your local data is still on this device.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = "Couldn't turn off Cloud Sync right now.");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showSignOutDialog(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _isBusy = true;
      _actionError = null;
    });
    try {
      await ref.read(cloudAccountControllerProvider.notifier).signOut();
      if (!mounted) return;
      _showMessage('Signed out on this device.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = "Couldn't sign out right now.");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleDeleteCloudCopy(CloudAccountState account) async {
    if (account.isOnline == false) {
      _showMessage('Connect to the internet to delete cloud data.');
      return;
    }
    final confirmed = await showDeleteCloudCopyDialog(
      context,
      accountState: account.accountState,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _isBusy = true;
      _actionError = null;
    });
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .deleteCloudCopy(confirm: true);
      if (!mounted) return;
      _showMessage(
        'Cloud copy deleted. Your local data is still on this device.',
      );
    } on SyncException catch (error) {
      if (!mounted) return;
      setState(() => _actionError = describeCloudError(error.code));
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _actionError =
            "Couldn't delete your cloud copy right now. Your local data is safe.",
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleDeleteAccount(CloudAccountState account) async {
    if (account.isOnline == false) {
      _showMessage('Connect to the internet to delete your account.');
      return;
    }
    final confirmed = await showDeleteAccountDialog(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _isBusy = true;
      _actionError = null;
    });
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .deleteAccountAndCloudData(confirm: true);
      if (!mounted) return;
      _showMessage(
        'Account and cloud data deleted. Your local data is still on this device.',
      );
    } on SyncException catch (error) {
      if (!mounted) return;
      setState(() => _actionError = describeCloudError(error.code));
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _actionError =
            "Couldn't delete your account right now. Your local data is safe.",
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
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
    final spacing = context.sbSpacing;

    if (config.cloudMode == CloudMode.unavailable) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cloud Sync & Account')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(spacing.lg),
                child: const CloudUnavailableCard(showBackToProfile: true),
              ),
            ),
          ),
        ),
      );
    }

    final accountAsync = ref.watch(cloudAccountStateProvider);
    final identityAsync = ref.watch(identityControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Cloud Sync & Account')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 840;

            return accountAsync.when(
              loading: () => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(spacing.lg),
                    child: Container(
                      height: 220,
                      decoration: BoxDecoration(
                        color: context.sbColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(
                          context.sbRadii.card,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              error: (_, _) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(spacing.lg),
                    child: SbErrorBanner(
                      title: "Couldn't load cloud account",
                      message:
                          'Your local habits and check-ins are safe on this '
                          'device.',
                      onRetry: () => ref.invalidate(cloudAccountStateProvider),
                    ),
                  ),
                ),
              ),
              data: (account) {
                final summarySection = const CloudSyncCard(
                  showManageHeaderLink: false,
                  showVisibilitySection: false,
                );

                final visibilitySection = CloudVisibilitySection(
                  account: account,
                  wrapInCard: true,
                  onChanged: _handleVisibilityChanged,
                );

                final identity = identityAsync.asData?.value;
                final reminderSection = identity == null
                    ? const SizedBox.shrink()
                    : CloudStorageReminderCard(
                        identity: identity,
                        accountState: account.accountState,
                        cloudMode: config.cloudMode,
                      );

                final disconnectSection =
                    account.accountState == AccountState.localOnly
                    ? const SizedBox.shrink()
                    : _DisconnectSection(
                        account: account,
                        isBusy: _isBusy,
                        actionError: _actionError,
                        onTurnOff: _handleTurnOffCloudSync,
                        onSignOut: _handleSignOut,
                        onDeleteCloudCopy: () =>
                            _handleDeleteCloudCopy(account),
                        onDeleteAccount: () => _handleDeleteAccount(account),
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
                                  summarySection,
                                  SizedBox(height: spacing.lg),
                                  visibilitySection,
                                ],
                              ),
                            ),
                            SizedBox(width: spacing.xxl),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (identity != null) ...[
                                    reminderSection,
                                    SizedBox(height: spacing.xxl),
                                  ],
                                  disconnectSection,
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
                          summarySection,
                          SizedBox(height: spacing.lg),
                          visibilitySection,
                          if (identity != null) ...[
                            SizedBox(height: spacing.lg),
                            reminderSection,
                          ],
                          if (account.accountState !=
                              AccountState.localOnly) ...[
                            SizedBox(height: spacing.xxl),
                            disconnectSection,
                          ],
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

class _DisconnectSection extends StatelessWidget {
  final CloudAccountState account;
  final bool isBusy;
  final String? actionError;
  final VoidCallback onTurnOff;
  final VoidCallback onSignOut;
  final VoidCallback onDeleteCloudCopy;
  final VoidCallback onDeleteAccount;

  const _DisconnectSection({
    required this.account,
    required this.isBusy,
    required this.actionError,
    required this.onTurnOff,
    required this.onSignOut,
    required this.onDeleteCloudCopy,
    required this.onDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final isOffline = account.isOnline == false;
    final isAnonymousCloud = account.accountState == AccountState.anonymousCloud;
    final isClaimed = account.accountState == AccountState.claimed;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          buildCloudSectionEyebrow(context, 'DISCONNECT & DATA'),
          SizedBox(height: spacing.sm),
          Text(
            'None of these actions delete the habits or check-ins stored on '
            'this device.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          if (actionError != null) ...[
            SizedBox(height: spacing.md),
            SbErrorBanner(
              title: 'Action could not be completed',
              message: actionError!,
            ),
          ],
          SizedBox(height: spacing.lg),
          if (isAnonymousCloud) ...[
            OutlinedButton(
              onPressed: isBusy ? null : onTurnOff,
              child: const Text('Turn Off Cloud Sync'),
            ),
            SizedBox(height: spacing.md),
            OutlinedButton(
              onPressed: isBusy || isOffline ? null : onDeleteCloudCopy,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.error,
                side: BorderSide(
                  color: isOffline
                      ? colors.borderHairline
                      : colors.error.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: const Text('Delete Cloud Copy'),
            ),
          ],
          if (isClaimed) ...[
            OutlinedButton(
              onPressed: isBusy ? null : onSignOut,
              child: const Text('Sign Out on This Device'),
            ),
            SizedBox(height: spacing.md),
            OutlinedButton(
              onPressed: isBusy || isOffline ? null : onDeleteCloudCopy,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.error,
                side: BorderSide(
                  color: isOffline
                      ? colors.borderHairline
                      : colors.error.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: const Text('Delete Cloud Copy'),
            ),
            SizedBox(height: spacing.md),
            FilledButton(
              onPressed: isBusy || isOffline ? null : onDeleteAccount,
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              child: const Text('Delete Account & Cloud Data'),
            ),
          ],
          if (isOffline) ...[
            SizedBox(height: spacing.sm),
            Text(
              'Connect to the internet to delete cloud data.',
              style: textTheme.labelSmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
