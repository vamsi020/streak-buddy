import 'package:material_ui/material_ui.dart';

import '../../../core/theme/widgets/sb_cloud_widgets.dart';
import '../../../domain/sync/sync_contracts.dart';

/// User choice returned by [showEnableAnonymousSyncSheet].
enum EnableSyncSheetResult { enableAnonymous, claimInstead, dismissed }

/// Presents the mandatory non-recoverability confirmation sheet before
/// enabling device-bound Anonymous Cloud Sync.
Future<EnableSyncSheetResult> showEnableAnonymousSyncSheet(
  BuildContext context,
) async {
  final result = await showSbConfirmationSheet<EnableSyncSheetResult>(
    context: context,
    title: 'Enable Anonymous Cloud Sync?',
    icon: Icons.cloud_upload_outlined,
    body: [
      Text(
        'Anonymous Cloud Sync backs up your data from this device only. It '
        'cannot be recovered if you lose this device or uninstall the app. '
        'Claim an Account to make it recoverable.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(
          context,
        ).pop(EnableSyncSheetResult.enableAnonymous),
        child: const Text('Enable Anonymous Sync'),
      ),
      OutlinedButton(
        onPressed: () =>
            Navigator.of(context).pop(EnableSyncSheetResult.claimInstead),
        child: const Text('Claim Account Instead'),
      ),
      TextButton(
        onPressed: () =>
            Navigator.of(context).pop(EnableSyncSheetResult.dismissed),
        child: const Text('Not Now'),
      ),
    ],
  );
  return result ?? EnableSyncSheetResult.dismissed;
}

/// Confirmation dialog for **Turn Off Cloud Sync** (`anonymous_cloud`).
Future<bool> showTurnOffCloudSyncDialog(BuildContext context) {
  return showSbConfirmDialog(
    context: context,
    title: 'Turn off Cloud Sync?',
    paragraphs: const [
      'Syncing will stop on this device and your app will return to Local '
          'only.',
      'Your existing anonymous cloud backup stays on the server until you '
          "delete it. Because this backup isn't claimed, it can't be "
          'recovered if you lose this device.',
      'Your habits, check-ins, and badges on this device stay untouched.',
    ],
    confirmLabel: 'Turn Off Cloud Sync',
    cancelLabel: 'Cancel',
    destructive: false,
  );
}

/// Confirmation dialog for **Sign Out on This Device** (`claimed`).
Future<bool> showSignOutDialog(BuildContext context) {
  return showSbConfirmDialog(
    context: context,
    title: 'Sign out on this device?',
    paragraphs: const [
      'This clears your session on this device and returns the app to Local '
          'only.',
      'Your account and synced cloud data stay safe. You can sign back in '
          'anytime with your email code.',
      'Your habits, check-ins, and badges on this device stay untouched.',
    ],
    confirmLabel: 'Sign Out',
    cancelLabel: 'Cancel',
    destructive: false,
  );
}

/// Confirmation dialog for **Delete Cloud Copy**, adapting exact scope copy
/// between [AccountState.anonymousCloud] and [AccountState.claimed].
Future<bool> showDeleteCloudCopyDialog(
  BuildContext context, {
  required AccountState accountState,
}) {
  final isAnonymous = accountState == AccountState.anonymousCloud;
  return showSbConfirmDialog(
    context: context,
    title: isAnonymous
        ? 'Delete your anonymous cloud copy?'
        : 'Delete your cloud copy?',
    paragraphs: isAnonymous
        ? const [
            'Deletes all synced habits, check-ins, pause periods, shield '
                'records, and badges from the cloud, revokes this device\'s '
                'cloud link, and deletes the anonymous cloud session (no '
                'recovery credential exists).',
            'Your data on this device stays untouched and you can keep using '
                'Streak Buddy offline.',
          ]
        : const [
            'Deletes all synced habits, check-ins, pause periods, shield '
                'records, and badges from the cloud, revokes linked devices, '
                'and resets visibility to Anonymous.',
            'Your recoverable email sign-in stays active so you can sign in '
                'to an empty account later.',
            'Your data on this device stays untouched.',
          ],
    confirmLabel: 'Delete Cloud Copy',
    cancelLabel: 'Cancel',
    destructive: true,
    confirmSemanticLabel: 'Delete cloud copy permanently',
  );
}

/// Confirmation dialog for **Delete Account & Cloud Data** (`claimed`).
Future<bool> showDeleteAccountDialog(BuildContext context) {
  return showSbConfirmDialog(
    context: context,
    title: 'Delete your account and cloud data?',
    paragraphs: const [
      'Permanently deletes your recoverable account, profile, linked devices, '
          'and all synced habits, check-ins, pause periods, shield records, '
          'and badges from the cloud. This cannot be undone.',
      'Your data on this device stays untouched and you can keep using Streak '
          'Buddy locally.',
    ],
    confirmLabel: 'Delete Account',
    cancelLabel: 'Cancel',
    destructive: true,
    confirmSemanticLabel: 'Delete account and cloud data permanently',
  );
}

/// Confirmation dialog for removing a non-current active secondary device on
/// `/account/devices`.
Future<bool> showRemoveDeviceDialog(
  BuildContext context, {
  required String displayHandle,
  required String publicKeyFingerprint,
}) {
  return showSbConfirmDialog(
    context: context,
    title: 'Remove this device?',
    paragraphs: [
      'Device: $displayHandle ($publicKeyFingerprint)',
      'Removing this device stops it from syncing to your account. Existing '
          'synced history stays intact, and local data on that device '
          "isn't deleted remotely.",
    ],
    confirmLabel: 'Remove Device',
    cancelLabel: 'Cancel',
    destructive: true,
    confirmSemanticLabel: 'Remove device $displayHandle',
  );
}
