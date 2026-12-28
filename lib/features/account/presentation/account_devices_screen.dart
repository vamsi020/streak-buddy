import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../onboarding/application/identity_providers.dart';
import '../application/account_providers.dart';
import 'cloud_ui_helpers.dart';
import 'widgets/sb_device_row.dart';

/// Bound devices management screen (`/account/devices`).
///
/// Displays the active local device identity cleanly from `identity_profile`
/// (and any additional remote devices passed or loaded when a server list
/// endpoint is wired). Device revocation stays disabled with truthful copy
/// until the server revocation RPC is wired in the client gateway.
class AccountDevicesScreen extends ConsumerStatefulWidget {
  /// Optional override list for tests or future remote `device_identities`
  /// fetch wiring. When `null`, shows the current bound device from local
  /// `identity_profile`.
  final List<BoundDeviceEntry>? devicesOverride;

  const AccountDevicesScreen({super.key, this.devicesOverride});

  @override
  ConsumerState<AccountDevicesScreen> createState() =>
      _AccountDevicesScreenState();
}

class _AccountDevicesScreenState extends ConsumerState<AccountDevicesScreen> {
  @override
  Widget build(BuildContext context) {
    final config = ref.watch(supabaseConfigProvider);
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;

    if (config.cloudMode == CloudMode.unavailable) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage Devices')),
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
    final controllerState = ref.watch(cloudAccountControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Manage Devices')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(spacing.lg),
              child: accountAsync.when(
                loading: () => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 112,
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(
                          context.sbRadii.card,
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.md),
                    Container(
                      height: 112,
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(
                          context.sbRadii.card,
                        ),
                      ),
                    ),
                  ],
                ),
                error: (_, _) => SbErrorBanner(
                  title: "Couldn't load linked devices",
                  message: 'Your local data is safe on this device.',
                  onRetry: () => ref.invalidate(cloudAccountStateProvider),
                ),
                data: (account) {
                  if (account.accountState != AccountState.claimed) {
                    return SbInfoBanner(
                      neutral: true,
                      icon: Icons.devices_outlined,
                      title: 'Claim an account first',
                      message:
                          'Manage Devices is available after you claim an '
                          'account.',
                      action: Wrap(
                        spacing: spacing.sm,
                        runSpacing: spacing.xs,
                        children: [
                          TextButton(
                            onPressed: () => context.go(AppRoutes.profile),
                            child: const Text('Back to Profile'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                context.push(AppRoutes.accountClaim),
                            child: const Text('Claim Account'),
                          ),
                        ],
                      ),
                    );
                  }

                  final isOnline = account.isOnline != false;
                  final identity = identityAsync.asData?.value;
                  final accountPrimaryHandle =
                      account.primaryHandle ?? controllerState.primaryHandle;
                  final isCurrentDevicePrimary =
                      accountPrimaryHandle == null ||
                      (identity != null &&
                          accountPrimaryHandle == identity.displayHandle);

                  final devices = widget.devicesOverride ??
                      [
                        if (identity != null)
                          BoundDeviceEntry(
                            displayHandle: identity.displayHandle,
                            publicKeyFingerprint:
                                identity.publicKeyFingerprint,
                            isPrimary: isCurrentDevicePrimary,
                            isCurrentDevice: true,
                            linkedAt: identity.createdAt,
                          ),
                      ];

                  final sorted = [...devices]
                    ..sort((a, b) {
                      if (a.isCurrentDevice != b.isCurrentDevice) {
                        return a.isCurrentDevice ? -1 : 1;
                      }
                      if (a.isRevoked != b.isRevoked) {
                        return a.isRevoked ? 1 : -1;
                      }
                      return 0;
                    });

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'These devices are linked to your recoverable account. '
                        'Private encryption keys never leave each device.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      if (accountPrimaryHandle != null &&
                          !isCurrentDevicePrimary) ...[
                        SizedBox(height: spacing.xs),
                        Text(
                          'Account primary handle: $accountPrimaryHandle',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      if (!isOnline) ...[
                        SizedBox(height: spacing.md),
                        const SbInfoBanner(
                          neutral: true,
                          icon: Icons.cloud_off_rounded,
                          title: 'Offline',
                          message:
                              'Offline — connect to the internet to remove a '
                              'device.',
                        ),
                      ],
                      SizedBox(height: spacing.lg),
                      for (var i = 0; i < sorted.length; i++) ...[
                        if (i > 0) SizedBox(height: spacing.md),
                        SbDeviceRow(
                          device: sorted[i],
                          isOnline: isOnline,
                          removalAvailable: false,
                        ),
                      ],
                      if (sorted.length <= 1) ...[
                        SizedBox(height: spacing.md),
                        Text(
                          'Only this device is linked to your account. Sign in '
                          'on another device to add it here.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      if (widget.devicesOverride == null) ...[
                        SizedBox(height: spacing.sm),
                        Text(
                          'Other bound devices will appear here once device '
                          'directory sync is enabled.',
                          style: textTheme.labelSmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      SizedBox(height: spacing.xl),
                      Text(
                        'Removing a device stops it from syncing to your '
                        'account (existing sessions expire within 1 hour). Its '
                        'synced history stays intact, and local data on that '
                        "device isn't deleted remotely.",
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
