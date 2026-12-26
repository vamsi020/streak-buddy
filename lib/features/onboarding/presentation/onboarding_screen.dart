import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/crypto/identity_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../application/identity_providers.dart';

/// Mandatory Onboarding & Device-Loss Disclosure Gate (`/onboarding`).
///
/// Displays the locally generated zero-PII anonymous handle, warns the user
/// that cryptographic keys and streak history are stored only on this device
/// with no cloud recovery in Slice 1, and keeps the primary CTA disabled until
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
                              Container(
                                width: spacing.touchMin,
                                height: spacing.touchMin,
                                decoration: BoxDecoration(
                                  color: colors.brandPrimaryContainer,
                                  borderRadius: BorderRadius.circular(
                                    radii.control,
                                  ),
                                ),
                                child: Icon(
                                  Icons.local_fire_department_rounded,
                                  color: colors.brandOnPrimaryContainer,
                                  size: 28,
                                ),
                              ),
                              SizedBox(height: spacing.lg),
                              Semantics(
                                header: true,
                                child: Text(
                                  'Track streaks privately, completely offline',
                                  style: textTheme.headlineMedium,
                                ),
                              ),
                              SizedBox(height: spacing.sm),
                              Text(
                                'No account, email, or cloud required to start.',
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
                              const SbWarningBanner(
                                title: 'Important: No cloud recovery',
                                message:
                                    'Anonymous local mode stores your '
                                    'cryptographic key and streak history only '
                                    'on this device. Uninstalling the app, '
                                    'clearing app storage, or losing your '
                                    'device permanently destroys your data '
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
                            CheckboxListTile(
                              value: _disclosureAccepted,
                              onChanged: hasIdentity && !_isSubmitting
                                  ? (value) {
                                      setState(() {
                                        _disclosureAccepted = value ?? false;
                                      });
                                    }
                                  : null,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                'I understand my anonymous data is stored only '
                                'on this device and cannot be recovered if lost',
                                style: textTheme.bodyMedium,
                              ),
                            ),
                            SizedBox(height: spacing.md),
                            Semantics(
                              hint: canSubmit ? null : 'Confirm the device-loss notice above to continue',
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
      data: (identity) => SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radii.control),
              ),
              child: Icon(
                Icons.verified_user_outlined,
                color: colors.brandPrimary,
              ),
            ),
            SizedBox(width: spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your device-bound anonymous handle',
                    style: textTheme.labelMedium,
                  ),
                  SizedBox(height: spacing.xs),
                  Text(identity.displayHandle, style: textTheme.titleLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
