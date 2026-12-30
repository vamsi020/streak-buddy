import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_cloud_widgets.dart';

/// Presents the approved Delete Confirmation Sheet for an active Social Pulse
/// writing using [showSbConfirmationSheet].
///
/// Clearly explains permanent removal after sync, immediate current-week slot
/// refill, and next-refresh aggregate exclusion. Returns `true` only when the
/// user explicitly confirms **Delete writing**.
Future<bool> showPulseDeleteConfirmationSheet({
  required BuildContext context,
  required bool isCurrentWeek,
}) async {
  final result = await showSbConfirmationSheet<bool>(
    context: context,
    title: 'Delete this writing?',
    icon: Icons.delete_outline_rounded,
    destructive: true,
    body: [
      _DeleteConsequenceRow(
        text: 'It will be permanently removed from this device and cloud after sync.',
      ),
      _DeleteConsequenceRow(
        text: isCurrentWeek
            ? 'Your weekly creation slot refills immediately.'
            : 'If a writing is from the current week, your weekly slot refills immediately.',
      ),
      _DeleteConsequenceRow(
        text:
            'Any prior anonymized aggregate contribution is excluded on the next server refresh.',
      ),
    ],
    actions: [
      Builder(
        builder: (sheetContext) => OutlinedButton(
          autofocus: true,
          onPressed: () => Navigator.of(sheetContext).pop(false),
          child: const Text('Keep writing'),
        ),
      ),
      Builder(
        builder: (sheetContext) => FilledButton(
          onPressed: () => Navigator.of(sheetContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: sheetContext.sbColors.error,
            foregroundColor: Theme.of(sheetContext).colorScheme.onError,
          ),
          child: const Text('Delete writing'),
        ),
      ),
    ],
  );
  return result ?? false;
}

class _DeleteConsequenceRow extends StatelessWidget {
  final String text;

  const _DeleteConsequenceRow({required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: spacing.xs),
          child: Icon(
            Icons.circle,
            size: 6,
            color: colors.textSecondary,
          ),
        ),
        SizedBox(width: spacing.sm),
        Expanded(
          child: Text(
            text,
            style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
        ),
      ],
    );
  }
}
