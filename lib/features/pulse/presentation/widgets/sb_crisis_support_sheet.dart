import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_contracts.dart';

/// Injectable launcher for `tel:` and `https:` actions inside
/// [SbCrisisSupportSheet].
///
/// Returns `true` when the platform handled [uri], or `false` to fall back
/// gracefully to copying the contact/link to the clipboard.
typedef PulseExternalLinkLauncher = Future<bool> Function(Uri uri);

/// Opens the calm, non-judgmental [SbCrisisSupportSheet] modal bottom sheet.
///
/// Designed to be triggered by `PulseSyncEngine.onCrisisSupport` when server
/// classification returns `safety_status: "crisis_support"`. Uses calm neutral
/// and `statusProtected` accents — never alarmist red error styling — and
/// respects reduced-motion preferences.
Future<void> showSbCrisisSupportSheet({
  required BuildContext context,
  required List<PulseHelplineResource> helplines,
  PulseExternalLinkLauncher? externalLinkLauncher,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: disableAnimations
        ? AnimationStyle.noAnimation
        : null,
    builder: (sheetContext) => SbCrisisSupportSheet(
      helplines: helplines,
      externalLinkLauncher: externalLinkLauncher,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Calm, private modal sheet displaying region-appropriate crisis support
/// resources without alarmist styling or implying anyone else read the user's
/// writing.
class SbCrisisSupportSheet extends StatefulWidget {
  final List<PulseHelplineResource> helplines;
  final PulseExternalLinkLauncher? externalLinkLauncher;
  final VoidCallback? onClose;

  const SbCrisisSupportSheet({
    super.key,
    required this.helplines,
    this.externalLinkLauncher,
    this.onClose,
  });

  @override
  State<SbCrisisSupportSheet> createState() => _SbCrisisSupportSheetState();
}

class _SbCrisisSupportSheetState extends State<SbCrisisSupportSheet> {
  String? _statusFeedback;

  Future<void> _copyValue(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() => _statusFeedback = label);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(label),
        ),
      );
  }

  Future<void> _launchOrCopy({
    required Uri uri,
    required String fallbackValue,
    required String fallbackLabel,
  }) async {
    final launcher = widget.externalLinkLauncher;
    if (launcher != null) {
      try {
        final handled = await launcher(uri);
        if (handled) return;
      } catch (_) {
        // Fall through cleanly to clipboard copy with calm feedback.
      }
    }
    await _copyValue(fallbackValue, fallbackLabel);
  }

  static Uri? _tryParsePhoneUri(String contact) {
    final trimmed = contact.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://')) {
      return null;
    }
    final sanitized = trimmed.replaceAll(RegExp(r'[\s\-().]'), '');
    if (!RegExp(r'^\+?[0-9]{3,}$').hasMatch(sanitized)) {
      return null;
    }
    return Uri(scheme: 'tel', path: sanitized);
  }

  static Uri? _tryParseWebUri(String? rawUrl) {
    final trimmed = rawUrl?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        (parsed.scheme != 'https' && parsed.scheme != 'http') ||
        parsed.host.isEmpty) {
      return null;
    }
    return parsed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final effectiveHelplines = widget.helplines.isNotEmpty
        ? widget.helplines
        : const <PulseHelplineResource>[
            PulseHelplineResource(
              country: 'GLOBAL',
              name: 'Find a Helpline',
              contact: 'https://findahelpline.com',
              url: 'https://findahelpline.com',
            ),
          ];

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Material(
            color: colors.surfaceCard,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(radii.sheetTop),
              ),
              side: BorderSide(color: colors.borderHairline, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  spacing.xl,
                  spacing.md,
                  spacing.xl,
                  spacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: spacing.xxxl,
                        height: spacing.xs,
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
                        Container(
                          width: spacing.touchMin,
                          height: spacing.touchMin,
                          decoration: BoxDecoration(
                            color: colors.statusProtected.container,
                            borderRadius: BorderRadius.circular(radii.control),
                          ),
                          child: Icon(
                            Icons.favorite_outline_rounded,
                            color: colors.statusProtected.foreground,
                          ),
                        ),
                        SizedBox(width: spacing.md),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              "You don't have to carry this alone",
                              style: textTheme.titleLarge?.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: spacing.md),
                    Container(
                      padding: EdgeInsets.all(spacing.lg),
                      decoration: BoxDecoration(
                        color: colors.statusProtected.container,
                        borderRadius: BorderRadius.circular(radii.card),
                        border: Border.all(
                          color: colors.statusProtected.foreground.withValues(
                            alpha: 0.2,
                          ),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: colors.statusProtected.foreground,
                          ),
                          SizedBox(width: spacing.md),
                          Expanded(
                            child: Text(
                              'No one else has read what you wrote. These free, '
                              'confidential resources are shown privately on '
                              'your device.',
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.statusProtected.foreground,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_statusFeedback != null) ...[
                      SizedBox(height: spacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _statusFeedback!,
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.statusProtected.foreground,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: spacing.lg),
                    for (var i = 0; i < effectiveHelplines.length; i++) ...[
                      if (i > 0) SizedBox(height: spacing.md),
                      Builder(
                        builder: (context) {
                          final item = effectiveHelplines[i];
                          final phoneUri = _tryParsePhoneUri(item.contact);
                          final webUri = _tryParseWebUri(item.url);
                          return _HelplineCard(
                            resource: item,
                            onCall: phoneUri == null
                                ? null
                                : () => _launchOrCopy(
                                    uri: phoneUri,
                                    fallbackValue: item.contact,
                                    fallbackLabel:
                                        '${item.name} contact copied',
                                  ),
                            onCopyContact: () => _copyValue(
                              item.contact,
                              '${item.name} contact copied',
                            ),
                            onVisit: webUri == null
                                ? null
                                : () => _launchOrCopy(
                                    uri: webUri,
                                    fallbackValue: item.url!.trim(),
                                    fallbackLabel: '${item.name} link copied',
                                  ),
                          );
                        },
                      ),
                    ],
                    SizedBox(height: spacing.lg),
                    Text(
                      'Automated crisis support runs only during online '
                      'classification. Local-only writings are not scanned '
                      'on-device.',
                      style: textTheme.labelSmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    SizedBox(height: spacing.lg),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed:
                            widget.onClose ??
                            () => Navigator.of(context).maybePop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(spacing.touchMin, spacing.touchMin),
                        ),
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HelplineCard extends StatelessWidget {
  final PulseHelplineResource resource;
  final VoidCallback? onCall;
  final VoidCallback onCopyContact;
  final VoidCallback? onVisit;

  const _HelplineCard({
    required this.resource,
    this.onCall,
    required this.onCopyContact,
    this.onVisit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final url = resource.url?.trim();
    final hasDistinctUrl =
        url != null && url.isNotEmpty && url != resource.contact.trim();

    return SbSurfaceCard(
      backgroundColor: colors.surfaceSubtle,
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                resource.name,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.sm,
                  vertical: spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.statusProtected.container,
                  borderRadius: BorderRadius.circular(radii.pill),
                ),
                child: Text(
                  resource.country,
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.statusProtected.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xs),
          SelectableText(
            resource.contact,
            style: AppTheme.codeMono(textTheme, color: colors.textPrimary),
          ),
          if (hasDistinctUrl) ...[
            SizedBox(height: spacing.xs),
            SelectableText(
              url,
              style: textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          SizedBox(height: spacing.md),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              if (onCall != null)
                FilledButton.tonalIcon(
                  onPressed: onCall,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.statusProtected.container,
                    foregroundColor: colors.statusProtected.foreground,
                    minimumSize: Size(spacing.touchMin, spacing.touchMin),
                  ),
                  icon: const Icon(Icons.call_outlined, size: 18),
                  label: const Text('Call'),
                ),
              OutlinedButton.icon(
                onPressed: onCopyContact,
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(spacing.touchMin, spacing.touchMin),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy'),
              ),
              if (onVisit != null)
                TextButton.icon(
                  onPressed: onVisit,
                  style: TextButton.styleFrom(
                    minimumSize: Size(spacing.touchMin, spacing.touchMin),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Visit'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
