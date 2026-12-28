import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Canonical display states for Slice 2 cloud synchronization status.
///
/// Every status pairs a distinct icon, concise text label, and semantic token
/// color so state is never conveyed by color alone.
enum SbSyncStatus {
  localOnly,
  syncing,
  synced,
  pendingUpload,
  offline,
  needsAttention,
}

/// Reusable status row displaying one of the 6 [SbSyncStatus] values with
/// icon + label + supporting copy + optional trailing action (`Retry`).
///
/// Enforces `Semantics(container: true, liveRegion: true)` so screen readers
/// announce sync status transitions without relying on color.
class SbSyncStatusRow extends StatelessWidget {
  final SbSyncStatus status;
  final String? detail;
  final VoidCallback? onRetry;
  final String retryLabel;

  const SbSyncStatusRow({
    super.key,
    required this.status,
    this.detail,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final reducedMotion = context.sbReducedMotion;

    final (
      String label,
      IconData icon,
      Color fg,
      Color bg,
      String defaultDetail,
    ) = switch (status) {
      SbSyncStatus.localOnly => (
        'Local only',
        Icons.cloud_off_outlined,
        colors.textSecondary,
        colors.surfaceSubtle,
        'Cloud Sync is off. Your data stays on this device.',
      ),
      SbSyncStatus.syncing => (
        'Syncing…',
        Icons.sync_rounded,
        colors.statusProtected.foreground,
        colors.statusProtected.container,
        'Updating your cloud backup…',
      ),
      SbSyncStatus.synced => (
        'Synced',
        Icons.cloud_done_rounded,
        colors.statusActive.foreground,
        colors.statusActive.container,
        'Up to date',
      ),
      SbSyncStatus.pendingUpload => (
        'Pending upload',
        Icons.cloud_upload_outlined,
        colors.statusProtected.foreground,
        colors.statusProtected.container,
        'Waiting to sync',
      ),
      SbSyncStatus.offline => (
        'Offline',
        Icons.cloud_off_rounded,
        colors.textSecondary,
        colors.surfaceSubtle,
        'Offline — changes will sync when you\'re back online.',
      ),
      SbSyncStatus.needsAttention => (
        'Needs attention',
        Icons.warning_amber_rounded,
        colors.warning,
        colors.warningContainer,
        'Some changes couldn\'t sync',
      ),
    };

    final resolvedDetail = detail ?? defaultDetail;

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Sync status: $label. $resolvedDetail',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.md),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radii.control),
          border: Border.all(
            color: status == SbSyncStatus.needsAttention
                ? colors.warning.withValues(alpha: 0.35)
                : colors.borderHairline,
            width: 1,
          ),
        ),
        child: Wrap(
          spacing: spacing.md,
          runSpacing: spacing.sm,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: spacing.xs / 2),
                  child: status == SbSyncStatus.syncing && !reducedMotion
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: fg,
                          ),
                        )
                      : Icon(icon, size: 18, color: fg),
                ),
                SizedBox(width: spacing.sm),
                Flexible(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: textTheme.labelLarge?.copyWith(color: fg),
                        ),
                        SizedBox(height: spacing.xs / 2),
                        Text(
                          resolvedDetail,
                          style: textTheme.bodySmall?.copyWith(
                            color: status == SbSyncStatus.needsAttention
                                ? colors.onWarningContainer
                                : fg,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (onRetry != null)
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fg.withValues(alpha: 0.5), width: 1),
                ),
                child: Text(retryLabel),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reusable confirmation sheet / dialog scaffold enforcing `radii.sheetTop`
/// (`24dp`), `SafeArea`, scrollable content for `2.0x` text scale, `>= 48dp`
/// targets, and `>= 12dp` separation between safe and destructive actions.
class SbConfirmationSheet extends StatelessWidget {
  final String title;
  final List<Widget> body;
  final List<Widget> actions;
  final IconData? icon;
  final bool destructive;

  const SbConfirmationSheet({
    super.key,
    required this.title,
    required this.body,
    required this.actions,
    this.icon,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            spacing.xl,
            spacing.lg,
            spacing.xl,
            spacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.borderHairline,
                    borderRadius: BorderRadius.circular(radii.pill),
                  ),
                ),
              ),
              SizedBox(height: spacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 24,
                      color: destructive ? colors.error : colors.brandPrimary,
                    ),
                    SizedBox(width: spacing.md),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: textTheme.titleLarge),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              for (var i = 0; i < body.length; i++) ...[
                if (i > 0) SizedBox(height: spacing.sm),
                body[i],
              ],
              SizedBox(height: spacing.xl),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) SizedBox(height: spacing.md),
                actions[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Presents a [SbConfirmationSheet] modal bottom sheet with rounded top corners
/// (`radii.sheetTop: 24dp`).
Future<T?> showSbConfirmationSheet<T>({
  required BuildContext context,
  required String title,
  required List<Widget> body,
  required List<Widget> actions,
  IconData? icon,
  bool destructive = false,
  bool isDismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    backgroundColor: context.sbColors.surfaceCard,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(context.sbRadii.sheetTop),
      ),
    ),
    builder: (sheetContext) => SbConfirmationSheet(
      title: title,
      body: body,
      actions: actions,
      icon: icon,
      destructive: destructive,
    ),
  );
}

/// Presents a centered confirmation [AlertDialog] with `>= 12dp` separation
/// between safe and destructive buttons and scrollable body for `2.0x` scale.
Future<bool> showSbConfirmDialog({
  required BuildContext context,
  required String title,
  required List<String> paragraphs,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
  String? confirmSemanticLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colors = dialogContext.sbColors;
      final spacing = dialogContext.sbSpacing;
      final textTheme = Theme.of(dialogContext).textTheme;

      return AlertDialog(
        title: Semantics(header: true, child: Text(title)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < paragraphs.length; i++) ...[
                  if (i > 0) SizedBox(height: spacing.sm),
                  Text(paragraphs[i], style: textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ),
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton(
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(cancelLabel),
              ),
              SizedBox(height: spacing.md),
              Semantics(
                button: true,
                label: confirmSemanticLabel ?? confirmLabel,
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: colors.error,
                          foregroundColor: Theme.of(dialogContext)
                              .colorScheme
                              .onError,
                        )
                      : null,
                  child: Text(confirmLabel),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Sanitizes pasted or typed OTP input to at most [length] ASCII digits.
class OtpCodeInputFormatter extends TextInputFormatter {
  final int length;

  const OtpCodeInputFormatter({this.length = 6});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > length ? digits.substring(0, length) : digits;
    return TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: clipped.length),
    );
  }
}

/// Accessible 6-digit numeric OTP input supporting OS autofill, clipboard paste
/// sanitization (strips whitespace/dashes), tabular monospace display, and
/// live-region error announcements.
class SbOtpCodeField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int length;

  const SbOtpCodeField({
    super.key,
    required this.controller,
    this.focusNode,
    this.errorText,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.length = 6,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '6-digit verification code',
          hint: 'Enter or paste the 6-digit code sent to your email',
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            autocorrect: false,
            enableSuggestions: false,
            textAlign: TextAlign.center,
            inputFormatters: [OtpCodeInputFormatter(length: length)],
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: AppTheme.codeMono(
              textTheme,
              color: colors.textPrimary,
            ).copyWith(
              fontSize: textTheme.headlineMedium?.fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: 6,
              fontFeatures: AppTheme.tabularFigures,
            ),
            decoration: InputDecoration(
              hintText: '000000',
              hintStyle: AppTheme.codeMono(
                textTheme,
                color: colors.textSecondary.withValues(alpha: 0.45),
              ).copyWith(
                fontSize: textTheme.headlineMedium?.fontSize,
                letterSpacing: 6,
              ),
              constraints: BoxConstraints(minHeight: spacing.touchMin),
              contentPadding: EdgeInsets.symmetric(
                horizontal: spacing.lg,
                vertical: spacing.md,
              ),
            ),
          ),
        ),
        if (errorText != null && errorText!.isNotEmpty) ...[
          SizedBox(height: spacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              errorText!,
              style: textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        ],
      ],
    );
  }
}
