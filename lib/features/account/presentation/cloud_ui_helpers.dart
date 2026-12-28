import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_cloud_widgets.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../data/cloud_account_repository.dart';

/// Whether cloud sync should present as offline: either an explicit runtime
/// connectivity signal (`isOnline == false`) or the most recent sync attempt
/// failed with `network_unavailable` (no connectivity plugin is required).
bool isKnownOffline(CloudAccountState account) {
  return account.isOnline == false ||
      account.lastSyncError == SyncErrorCode.networkUnavailable;
}

/// Maps a [CloudAccountState] snapshot into one of the 6 canonical
/// [SbSyncStatus] display states plus supporting detail copy.
(SbSyncStatus status, String detail) resolveSyncStatus(
  CloudAccountState account, {
  DateTime? nowUtc,
}) {
  if (account.accountState == AccountState.localOnly) {
    return (
      SbSyncStatus.localOnly,
      'Cloud Sync is off. Your data stays on this device.',
    );
  }

  if (account.deadOutboxCount > 0) {
    final n = account.deadOutboxCount;
    final word = n == 1 ? 'change' : 'changes';
    return (
      SbSyncStatus.needsAttention,
      "Some changes couldn't sync · $n $word",
    );
  }

  if (account.isSyncing) {
    return (SbSyncStatus.syncing, 'Updating your cloud backup…');
  }

  if (isKnownOffline(account)) {
    if (account.pendingOutboxCount > 0) {
      final n = account.pendingOutboxCount;
      final word = n == 1 ? 'change' : 'changes';
      return (
        SbSyncStatus.offline,
        "Offline · $n $word will sync when you're back online.",
      );
    }
    return (
      SbSyncStatus.offline,
      "Offline · changes will sync when you're back online.",
    );
  }

  if (account.pendingOutboxCount > 0) {
    final n = account.pendingOutboxCount;
    final word = n == 1 ? 'change' : 'changes';
    return (SbSyncStatus.pendingUpload, 'Waiting to sync · $n $word');
  }

  final lastSyncedAt = account.lastSyncedAt;
  if (lastSyncedAt != null) {
    return (
      SbSyncStatus.synced,
      'Synced ${formatRelativeSyncTime(lastSyncedAt, nowUtc: nowUtc)}',
    );
  }

  return (SbSyncStatus.synced, 'Synced');
}

/// Formats a relative timestamp label for the `Synced` status row.
String formatRelativeSyncTime(DateTime syncedAtUtc, {DateTime? nowUtc}) {
  final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
  final diff = now.difference(syncedAtUtc.toUtc());
  if (diff.isNegative || diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) {
    final m = diff.inMinutes <= 1 ? 1 : diff.inMinutes;
    return '$m min ago';
  }
  if (diff.inHours < 24) {
    final h = diff.inHours;
    return '$h ${h == 1 ? 'hr' : 'hrs'} ago';
  }
  return formatShortCloudDate(syncedAtUtc.toLocal());
}

/// Formats a short readable date (e.g. `Dec 27, 2026`).
String formatShortCloudDate(DateTime dt) {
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

/// Formats an uppercase monospace section eyebrow matching `/profile`.
Widget buildCloudSectionEyebrow(BuildContext context, String label) {
  final colors = context.sbColors;
  final textTheme = Theme.of(context).textTheme;
  return Semantics(
    header: true,
    child: Text(
      label,
      style: AppTheme.codeMono(
        textTheme,
        color: colors.textSecondary,
      ).copyWith(
        fontSize: textTheme.labelSmall?.fontSize,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// Static, strictly non-interactive card displayed whenever
/// [CloudMode.unavailable] is active (Supabase build defines missing).
class CloudUnavailableCard extends StatelessWidget {
  final bool showBackToProfile;

  const CloudUnavailableCard({super.key, this.showBackToProfile = false});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          button: false,
          label:
              "Cloud Sync. Not configured. Cloud Sync isn't configured in this "
              'build — your data stays on this device.',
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
                        Icons.cloud_off_outlined,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                      Text('Cloud Sync', style: textTheme.titleMedium),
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
                          'Not configured',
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
                    "Cloud Sync isn't configured in this build — your data "
                    'stays on this device.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showBackToProfile) ...[
          SizedBox(height: spacing.lg),
          FilledButton(
            onPressed: () => context.go(AppRoutes.profile),
            child: const Text('Back to Profile'),
          ),
        ],
      ],
    );
  }
}

/// State-aware Storage Reminder card replacing Slice 1's static
/// `_DeviceLossReminderCard` on `/profile` and `/account`.
class CloudStorageReminderCard extends StatelessWidget {
  final AnonymousIdentity identity;
  final AccountState accountState;
  final CloudMode cloudMode;

  const CloudStorageReminderCard({
    super.key,
    required this.identity,
    required this.accountState,
    required this.cloudMode,
  });

  @override
  Widget build(BuildContext context) {
    final acknowledgedAt = identity.disclosureAcknowledgedAt;
    final timestampLine = acknowledgedAt == null
        ? 'Device-loss notice has not been acknowledged yet.'
        : 'Device-loss notice acknowledged on '
              '${formatShortCloudDate(acknowledgedAt.toLocal())}.';

    if (cloudMode == CloudMode.available &&
        accountState == AccountState.claimed) {
      return const SbInfoBanner(
        title: 'Recoverable Account',
        message:
            'Recoverable account: sign in on a new device with your email code '
            'to restore history. Your local anonymous key stays on this device '
            "and isn't transferred.",
        icon: Icons.verified_user_outlined,
      );
    }

    if (cloudMode == CloudMode.available &&
        accountState == AccountState.anonymousCloud) {
      return SbWarningBanner(
        title: 'Device-Bound Cloud Backup',
        message:
            'Device-bound cloud backup — not recoverable if you lose this '
            'device or uninstall the app unless you claim an account. '
            '$timestampLine',
        icon: Icons.warning_amber_rounded,
        action: TextButton(
          onPressed: () => context.push(AppRoutes.accountClaim),
          child: const Text('Claim Account'),
        ),
      );
    }

    final extraHint = cloudMode == CloudMode.available
        ? ' Enable Cloud Sync or Claim Account below to back up.'
        : '';

    return SbWarningBanner(
      title: 'Local-Only Storage',
      message:
          'Your cryptographic key and streak history are stored only on this '
          'device. Clearing app storage or losing your device cannot be undone. '
          '$timestampLine$extraHint',
      icon: Icons.security_rounded,
    );
  }
}

/// Reusable `CLOUD VISIBILITY` `SegmentedButton` matching `/profile`
/// Appearance styling.
class CloudVisibilitySection extends StatelessWidget {
  final CloudAccountState account;
  final ValueChanged<VisibilityTier> onChanged;
  final bool wrapInCard;

  const CloudVisibilitySection({
    super.key,
    required this.account,
    required this.onChanged,
    this.wrapInCard = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final isLocalOnly = account.accountState == AccountState.localOnly;
    final isOfflineCloud = !isLocalOnly && isKnownOffline(account);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buildCloudSectionEyebrow(context, 'CLOUD VISIBILITY'),
        SizedBox(height: spacing.sm),
        Semantics(
          hint: isLocalOnly ? 'Available when Cloud Sync is on' : null,
          child: SegmentedButton<VisibilityTier>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment<VisibilityTier>(
                value: VisibilityTier.anonymous,
                label: Text('Anonymous'),
              ),
              ButtonSegment<VisibilityTier>(
                value: VisibilityTier.public,
                label: Text('Public (pseudonym)'),
              ),
            ],
            selected: {account.visibilityTier},
            onSelectionChanged: isLocalOnly
                ? null
                : (selection) {
                    if (selection.isNotEmpty) {
                      onChanged(selection.first);
                    }
                  },
          ),
        ),
        SizedBox(height: spacing.sm),
        Text(
          isLocalOnly
              ? 'Available when Cloud Sync is on.'
              : 'Anonymous: only you can see your cloud data. Public '
                    '(pseudonym): signed-in users can see your pseudonym '
                    'handle and habit names — never your email, notes, '
                    'check-in timestamps, shields, or other private data.',
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        if (isOfflineCloud) ...[
          SizedBox(height: spacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              'Will apply when synced',
              style: textTheme.labelMedium?.copyWith(
                color: colors.statusProtected.foreground,
              ),
            ),
          ),
        ],
      ],
    );

    if (!wrapInCard) return content;

    return SbSurfaceCard(padding: EdgeInsets.all(spacing.lg), child: content);
  }
}

/// Validates basic email shape without logging or persisting the input.
bool isValidEmailAddress(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.contains(' ')) return false;
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
}

/// Small neutral or status pill used for account role/state badges.
class CloudRolePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;

  const CloudRolePill({
    super.key,
    required this.icon,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radii.pill),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Translates [SyncErrorCode] values into calm, plain-language messages.
String describeCloudError(String? code, {String fallback = ''}) {
  return switch (code) {
    SyncErrorCode.networkUnavailable =>
      'Connect to the internet and try again.',
    SyncErrorCode.signatureInvalid ||
    SyncErrorCode.signatureExpired => "Couldn't verify this device. Try again.",
    SyncErrorCode.deviceKeyAlreadyBound =>
      'This device key is already linked to another account.',
    SyncErrorCode.accountMerged =>
      'This history was already claimed — sign in to finish.',
    SyncErrorCode.idempotencyKeyConflict =>
      "Couldn't complete this claim safely. Please try again from your "
          'account screen.',
    SyncErrorCode.sessionExpired ||
    SyncErrorCode.invalidToken ||
    SyncErrorCode.authRequired =>
      'Your session expired. Sign in again to resume sync.',
    _ =>
      fallback.isNotEmpty
          ? fallback
          : 'Something went wrong on our end. Your data is safe on this device.',
  };
}
