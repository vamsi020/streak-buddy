import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../application/identity_providers.dart';

/// Mandatory Onboarding & Device-Loss Disclosure Gate (`/onboarding`).
///
/// Displays the locally generated zero-PII anonymous handle, adapts the
/// disclosure warning by [CloudMode], and keeps the primary CTA disabled until
/// the user explicitly checks the acknowledgment control.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _disclosureAccepted = false;
  bool _isSubmitting = false;
  final FocusNode _retryFocusNode = FocusNode();

  @override
  void dispose() {
    _retryFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleStartTracking() async {
    if (!_disclosureAccepted || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    await ref.read(identityControllerProvider.notifier).acknowledgeDisclosure();
    if (!mounted) return;
    // If acknowledgment succeeded, GoRouter's redirect guard immediately
    // navigates to `/`. Reset submitting state in case an error occurred.
    final currentState = ref.read(identityControllerProvider);
    if (currentState.hasError ||
        !(currentState.asData?.value.isDisclosureAcknowledged ?? false)) {
      setState(() => _isSubmitting = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _retryFocusNode.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final identityState = ref.watch(identityControllerProvider);
    final isCloudAvailable =
        ref.watch(supabaseConfigProvider).cloudMode == CloudMode.available;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final identity = identityState.asData?.value;
    final hasIdentity = identity != null && !identityState.hasError;
    final canSubmit = hasIdentity && _disclosureAccepted && !_isSubmitting;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth >= 840
                  ? 560.0
                  : constraints.maxWidth >= 600
                  ? 520.0
                  : double.infinity;

              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.xl,
                            vertical: spacing.xxl,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: spacing.sm,
                                  runSpacing: spacing.xs,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: spacing.md,
                                      vertical: spacing.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.brandPrimaryContainer,
                                      borderRadius: BorderRadius.circular(
                                        radii.pill,
                                      ),
                                    ),
                                    child: Text(
                                      'ZERO-PII IDENTITY',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.brandOnPrimaryContainer,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    isCloudAvailable
                                        ? 'PRIVACY-FIRST'
                                        : 'OFFLINE CORE',
                                    style: AppTheme.codeMono(
                                      textTheme,
                                      color: colors.textSecondary,
                                    ).copyWith(fontSize: 11),
                                  ),
                                ],
                              ),
                              ),
                              SizedBox(height: spacing.xl),
                              Semantics(
                                header: true,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'No account.',
                                      style: textTheme.displaySmall?.copyWith(
                                        letterSpacing: -0.8,
                                      ),
                                    ),
                                    Text(
                                      'Just momentum.',
                                      style: textTheme.displaySmall?.copyWith(
                                        color: colors.brandPrimary,
                                        letterSpacing: -0.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: spacing.sm),
                              Text(
                                'Track streaks privately, completely offline',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                              SizedBox(height: spacing.xxl),
                              _buildIdentitySection(
                                context,
                                identityState: identityState,
                              ),
                              SizedBox(height: spacing.lg),
                              isCloudAvailable
                                  ? const SbWarningBanner(
                                      title:
                                          'How your data is stored & recovered',
                                      message:
                                          '1. Local by default: By default, '
                                          'your cryptographic key and streak '
                                          'history stay only on this device.\n'
                                          '2. Optional Anonymous Cloud Sync: '
                                          'If you turn it on later, it still '
                                          'cannot be recovered if you lose '
                                          'this device or uninstall the app '
                                          'unless you claim an account.\n'
                                          '3. Claim Account (optional): '
                                          'Claiming an account with an email '
                                          'one-time code makes your history '
                                          'recoverable on a new device.',
                                    )
                                  : const SbWarningBanner(
                                      title: 'Important: No cloud recovery',
                                      message:
                                          'Anonymous local mode stores your '
                                          'cryptographic key and streak '
                                          'history only on this device. '
                                          'Uninstalling the app, clearing app '
                                          'storage, or losing your device '
                                          'permanently destroys your data '
                                          'with no recovery in this version.',
                                    ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          spacing.xl,
                          spacing.md,
                          spacing.xl,
                          spacing.lg,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SbSurfaceCard(
                              padding: EdgeInsets.symmetric(
                                horizontal: spacing.sm,
                                vertical: spacing.xs,
                              ),
                              child: CheckboxListTile(
                                value: _disclosureAccepted,
                                onChanged: hasIdentity && !_isSubmitting
                                    ? (value) {
                                        setState(() {
                                          _disclosureAccepted = value ?? false;
                                        });
                                      }
                                    : null,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  isCloudAvailable
                                      ? 'I understand my data starts on this '
                                            'device only and won\'t be '
                                            'recoverable if lost unless I '
                                            'claim an account'
                                      : 'I understand my anonymous data is '
                                            'stored only on this device and '
                                            'cannot be recovered if lost',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: spacing.md),
                            Semantics(
                              hint: canSubmit
                                  ? null
                                  : 'Confirm the device-loss notice above to continue',
                              child: FilledButton(
                                onPressed: canSubmit
                                    ? _handleStartTracking
                                    : null,
                                child: _isSubmitting
                                    ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: colors.brandOnPrimary,
                                        ),
                                      )
                                    : const Text('Start Tracking Offline'),
                              ),
                            ),
                            SizedBox(height: spacing.sm),
                            Text(
                              'Key stored in OS Keychain / Keystore',
                              textAlign: TextAlign.center,
                              style: textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildIdentitySection(
    BuildContext context, {
    required AsyncValue<AnonymousIdentity> identityState,
  }) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final reducedMotion = context.sbReducedMotion;

    return identityState.when(
      loading: () => SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Setting up your device-bound anonymous handle…',
              style: textTheme.bodySmall,
            ),
            SizedBox(height: spacing.md),
            Container(
              height: 24,
              width: 200,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radii.control),
              ),
            ),
            if (!reducedMotion) ...[
              SizedBox(height: spacing.md),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      error: (_, _) => SbErrorBanner(
        title: "Couldn't set up secure storage on this device",
        message:
            'Streak Buddy needs access to your device secure storage to '
            'create your private anonymous key. Please try again.',
        onRetry: () {
          ref.read(identityControllerProvider.notifier).retry();
        },
        retryFocusNode: _retryFocusNode,
      ),
      data: (identity) {
        final initials = _handleInitials(identity.displayHandle);
        return SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.brandPrimaryContainer,
                      borderRadius: BorderRadius.circular(radii.iconBox),
                    ),
                    child: Text(
                      initials,
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.brandOnPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          identity.displayHandle,
                          style: textTheme.titleLarge,
                        ),
                        SizedBox(height: spacing.xs / 2),
                        Text(
                          'Anonymous device handle',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(spacing.md),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radii.control),
                  border: Border.all(color: colors.borderHairline, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KEY FINGERPRINT (ED25519)',
                                style: textTheme.labelSmall?.copyWith(
                                  color: colors.textSecondary,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              SizedBox(height: spacing.xs),
                              Text(
                                identity.publicKeyFingerprint,
                                style: AppTheme.codeMono(
                                  textTheme,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: spacing.sm),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.sm,
                            vertical: spacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: colors.statusActive.container,
                            borderRadius: BorderRadius.circular(radii.pill),
                          ),
                          child: Text(
                            'READY',
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.statusActive.foreground,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _handleInitials(String handle) {
    final parts = handle
        .split('-')
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (handle.length >= 2) {
      return handle.substring(0, 2).toUpperCase();
    }
    return handle.toUpperCase();
  }
}
