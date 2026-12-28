import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../cloud_ui_helpers.dart';

/// Immutable display model for a bound device row on `/account/devices`.
final class BoundDeviceEntry {
  final String displayHandle;
  final String publicKeyFingerprint;
  final bool isPrimary;
  final bool isCurrentDevice;
  final bool isRevoked;
  final DateTime? linkedAt;
  final DateTime? revokedAt;

  const BoundDeviceEntry({
    required this.displayHandle,
    required this.publicKeyFingerprint,
    required this.isPrimary,
    required this.isCurrentDevice,
    this.isRevoked = false,
    this.linkedAt,
    this.revokedAt,
  });
}

/// Reusable card row displaying a bound `device_identities` entry with
/// `display_handle`, grouped monospace fingerprint, role pills, and a
/// conditional destructive `Remove` button (`>= 48dp`, hidden on current or
/// revoked devices, disabled offline).
class SbDeviceRow extends StatelessWidget {
  final BoundDeviceEntry device;
  final bool isOnline;
  final bool isRemoving;
  final bool removalAvailable;
  final VoidCallback? onRemove;

  const SbDeviceRow({
    super.key,
    required this.device,
    required this.isOnline,
    this.isRemoving = false,
    this.removalAvailable = true,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final roleLabel = device.isPrimary ? 'Primary' : 'Secondary';
    final statusLabel = device.isRevoked ? 'Revoked' : 'Active';
    final dateText = device.isRevoked && device.revokedAt != null
        ? 'Revoked ${formatShortCloudDate(device.revokedAt!.toLocal())}'
        : device.linkedAt != null
            ? 'Linked ${formatShortCloudDate(device.linkedAt!.toLocal())}'
            : null;

    final showRemoveButton = !device.isCurrentDevice && !device.isRevoked;

    return SbSurfaceCard(
      backgroundColor:
          device.isRevoked ? colors.surfaceSubtle : colors.surfaceCard,
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label:
                '${device.displayHandle}, $roleLabel'
                '${device.isCurrentDevice ? ', This device' : ''}'
                ', $statusLabel, fingerprint ${device.publicKeyFingerprint}',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.displayHandle,
                    style: textTheme.titleMedium?.copyWith(
                      color: device.isRevoked
                          ? colors.textSecondary
                          : colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.xs),
                  Text(
                    device.publicKeyFingerprint,
                    style: AppTheme.codeMono(
                      textTheme,
                      color: colors.textSecondary,
                    ).copyWith(fontFeatures: AppTheme.tabularFigures),
                  ),
                  SizedBox(height: spacing.sm),
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.xs,
                    children: [
                      CloudRolePill(
                        icon: device.isPrimary
                            ? Icons.verified_user_outlined
                            : Icons.devices_outlined,
                        label: roleLabel,
                        foreground: device.isPrimary
                            ? colors.statusProtected.foreground
                            : colors.textSecondary,
                        background: device.isPrimary
                            ? colors.statusProtected.container
                            : colors.surfaceSubtle,
                      ),
                      if (device.isCurrentDevice)
                        CloudRolePill(
                          icon: Icons.phone_android_rounded,
                          label: 'This device',
                          foreground: colors.statusActive.foreground,
                          background: colors.statusActive.container,
                        ),
                      if (device.isRevoked)
                        CloudRolePill(
                          icon: Icons.block_rounded,
                          label: 'Revoked',
                          foreground: colors.textSecondary,
                          background: colors.surfaceCard,
                          borderColor: colors.borderHairline,
                        ),
                    ],
                  ),
                  if (dateText != null) ...[
                    SizedBox(height: spacing.xs),
                    Text(
                      dateText,
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (device.isCurrentDevice) ...[
            SizedBox(height: spacing.sm),
            Text(
              'To disconnect this device, use Sign Out on This Device.',
              style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            ),
          ],
          if (showRemoveButton) ...[
            SizedBox(height: spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                label: 'Remove device ${device.displayHandle}',
                hint: !isOnline
                    ? 'Connect to the internet to remove a device'
                    : removalAvailable
                        ? null
                        : "Device removal isn't available yet in this build",
                child: OutlinedButton(
                  onPressed: isOnline && removalAvailable && !isRemoving
                      ? onRemove
                      : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(
                      color: isOnline && removalAvailable
                          ? colors.error.withValues(alpha: 0.5)
                          : colors.borderHairline,
                      width: 1,
                    ),
                  ),
                  child: isRemoving
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.error,
                          ),
                        )
                      : const Text('Remove'),
                ),
              ),
            ),
            if (!isOnline) ...[
              SizedBox(height: spacing.xs),
              Text(
                'Connect to the internet to remove a device.',
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ] else if (!removalAvailable) ...[
              SizedBox(height: spacing.xs),
              Text(
                "Device removal isn't available yet in this build.",
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
