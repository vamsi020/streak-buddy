import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_contracts.dart';
import '../../data/pulse_writing_repository.dart';
import 'pulse_formatters.dart';

/// Compact per-writing sync status badge pairing icon + label + semantic token
/// palette so status is never conveyed by color alone.
class SbPulseSyncBadge extends StatelessWidget {
  final PulseSyncState syncState;

  const SbPulseSyncBadge({super.key, required this.syncState});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final (String label, IconData icon, Color fg, Color bg) = switch (syncState) {
      PulseSyncState.localOnly => (
        'Local',
        Icons.cloud_off_outlined,
        colors.textSecondary,
        colors.surfaceSubtle,
      ),
      PulseSyncState.pending => (
        'Pending',
        Icons.cloud_upload_outlined,
        colors.statusProtected.foreground,
        colors.statusProtected.container,
      ),
      PulseSyncState.synced => (
        'Synced',
        Icons.cloud_done_rounded,
        colors.statusActive.foreground,
        colors.statusActive.container,
      ),
      PulseSyncState.error => (
        'Needs attention',
        Icons.warning_amber_rounded,
        colors.warning,
        colors.warningContainer,
      ),
    };

    return Semantics(
      label: 'Sync status: $label',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.sm,
            vertical: spacing.xs,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radii.pill),
            border: Border.all(
              color: syncState == PulseSyncState.error
                  ? colors.warning.withValues(alpha: 0.35)
                  : colors.borderHairline,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              SizedBox(width: spacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Author-only writing card supporting two safe display modes:
/// - **Unlocked:** optional question/topic hint, calm 2-line preview, date,
///   sync badge, and optional Delete action.
/// - **Locked:** lock icon + `"Encrypted writing"` placeholder + date + sync
///   badge — never exposes raw ciphertext or base64 strings.
class SbPulseWritingCard extends StatelessWidget {
  final PulseDecryptedWriting writing;
  final String? questionLabel;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const SbPulseWritingCard({
    super.key,
    required this.writing,
    this.questionLabel,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final dateLabel = formatPulseDate(writing.metadata.createdAt);
    final isLocked = writing.isLocked;
    final headerLabel = isLocked
        ? 'Encrypted writing'
        : (questionLabel ?? 'Free writing');
    final previewText = isLocked ? null : (writing.plaintext ?? '').trim();

    final semanticLabel = isLocked
        ? 'Encrypted writing from $dateLabel, locked. '
              'Unlock with your recovery code or passphrase to read.'
        : '$headerLabel, $dateLabel. $previewText';

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: SbSurfaceCard(
        backgroundColor: isLocked ? colors.surfaceSubtle : colors.surfaceCard,
        onTap: onTap,
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isLocked) ...[
                  Padding(
                    padding: EdgeInsets.only(top: spacing.xs / 2),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Text(
                          headerLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: isLocked
                                ? colors.textSecondary
                                : colors.textPrimary,
                          ),
                        ),
                      ),
                      if (previewText != null && previewText.isNotEmpty) ...[
                        SizedBox(height: spacing.xs),
                        ExcludeSemantics(
                          child: Text(
                            previewText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ] else if (isLocked) ...[
                        SizedBox(height: spacing.xs),
                        ExcludeSemantics(
                          child: Text(
                            'Unlock with your recovery code or passphrase to read.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onDelete != null) ...[
                  SizedBox(width: spacing.xs),
                  IconButton(
                    onPressed: onDelete,
                    tooltip: 'Delete writing',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: spacing.md),
            Wrap(
              spacing: spacing.sm,
              runSpacing: spacing.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Text(
                    dateLabel,
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ),
                SbPulseSyncBadge(syncState: writing.metadata.syncState),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
