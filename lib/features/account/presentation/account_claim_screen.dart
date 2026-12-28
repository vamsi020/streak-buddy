import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_cloud_widgets.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../onboarding/application/identity_providers.dart';
import '../../sync/data/sync_transport.dart';
import '../application/account_providers.dart';
import 'cloud_ui_helpers.dart';

enum _ClaimStep { intro, email, otp, success }

/// **Claim Account** flow (`/account/claim`):
/// 1. Explanation (handle adoption rule, privacy list, anonymous merge note)
/// 2. Email input + validation + `Send code` (transient memory only)
/// 3. 6-digit OTP (`SbOtpCodeField`) + paste + `60s` resend cooldown
/// 4. Non-cancellable atomic progress dialog during verify + `claim-account`
/// 5. Success summary with primary handle & merged counts (no email!)
class AccountClaimScreen extends ConsumerStatefulWidget {
  const AccountClaimScreen({super.key});

  @override
  ConsumerState<AccountClaimScreen> createState() => _AccountClaimScreenState();
}

class _AccountClaimScreenState extends ConsumerState<AccountClaimScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _otpFocus = FocusNode();

  _ClaimStep _step = _ClaimStep.intro;
  bool _isSending = false;
  String? _emailError;
  String? _otpError;
  String? _flowErrorCode;
  String? _flowErrorMessage;
  ClaimAccountResponse? _result;

  Timer? _resendTimer;
  int _resendSeconds = 0;
  bool _resendReadyAnnouncement = false;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.clear();
    _otpController.clear();
    _emailController.dispose();
    _otpController.dispose();
    _emailFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _startResendCooldown([int seconds = 60]) {
    _resendTimer?.cancel();
    setState(() {
      _resendSeconds = seconds;
      _resendReadyAnnouncement = false;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() {
          _resendSeconds = 0;
          _resendReadyAnnouncement = true;
        });
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  void _handleBack() {
    if (_step == _ClaimStep.otp) {
      setState(() {
        _step = _ClaimStep.email;
        _otpError = null;
        _flowErrorCode = null;
        _flowErrorMessage = null;
        _otpController.clear();
      });
      return;
    }
    if (_step == _ClaimStep.email) {
      setState(() {
        _step = _ClaimStep.intro;
        _emailError = null;
        _flowErrorCode = null;
        _flowErrorMessage = null;
      });
      return;
    }
    _emailController.clear();
    _otpController.clear();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.profile);
    }
  }

  Future<void> _sendCode({required bool isResend}) async {
    final account = ref.read(cloudAccountStateProvider).asData?.value;
    if (account?.isOnline == false) {
      setState(() {
        _flowErrorCode = SyncErrorCode.networkUnavailable;
        _flowErrorMessage = 'Connect to the internet to claim your account.';
      });
      return;
    }

    final email = _emailController.text.trim();
    if (!isValidEmailAddress(email)) {
      setState(() => _emailError = 'Enter a valid email address.');
      _emailFocus.requestFocus();
      return;
    }

    setState(() {
      _isSending = true;
      _emailError = null;
      _otpError = null;
      _flowErrorCode = null;
      _flowErrorMessage = null;
    });

    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .requestEmailOtp(email);
      if (!mounted) return;
      setState(() {
        _step = _ClaimStep.otp;
        if (!isResend) _otpController.clear();
      });
      _startResendCooldown(60);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpFocus.requestFocus();
      });
    } on SyncException catch (error) {
      if (!mounted) return;
      setState(() {
        _flowErrorCode = error.code;
        _flowErrorMessage = error.code == SyncErrorCode.networkUnavailable
            ? 'Connect to the internet to claim your account.'
            : describeCloudError(error.code);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _flowErrorCode = SyncErrorCode.internalError;
        _flowErrorMessage =
            'Something went wrong on our end. Your data is safe on this '
            'device.';
      });
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _verifyAndClaim() async {
    final account = ref.read(cloudAccountStateProvider).asData?.value;
    if (account?.isOnline == false) {
      setState(() {
        _flowErrorCode = SyncErrorCode.networkUnavailable;
        _flowErrorMessage = 'Connect to the internet to claim your account.';
      });
      return;
    }

    final code = _otpController.text.trim();
    if (code.length != 6) {
      setState(
        () => _otpError =
            "That code didn't work or expired. Check the 6 digits or request "
            'a new code.',
      );
      return;
    }

    final email = _emailController.text.trim();
    final stepLabel = ValueNotifier<String>('Verifying this device…');

    setState(() {
      _otpError = null;
      _flowErrorCode = null;
      _flowErrorMessage = null;
    });

    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => _AtomicProgressDialog(
          statusNotifier: stepLabel,
          caption:
              'Keep the app open for a moment. If interrupted, you can safely '
              'retry without duplicating data.',
        ),
      ),
    );

    Timer? mergeTimer;
    Timer? finishTimer;
    try {
      final controller = ref.read(cloudAccountControllerProvider.notifier);
      // Advance visible stepped progress labels smoothly without delaying the
      // actual request.
      mergeTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted) stepLabel.value = 'Merging your history…';
      });
      finishTimer = Timer(const Duration(milliseconds: 700), () {
        if (mounted) stepLabel.value = 'Finishing up…';
      });

      final response = await controller.claimAccount(
        email: email,
        otpCode: code,
      );

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      _resendTimer?.cancel();
      _emailController.clear();
      _otpController.clear();
      setState(() {
        _result = response;
        _step = _ClaimStep.success;
      });
    } on SyncException catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      setState(() {
        _flowErrorCode = error.code;
        if (error.code == SyncErrorCode.invalidToken ||
            error.code == SyncErrorCode.sessionExpired ||
            error.code == SyncErrorCode.authRequired) {
          _otpError =
              "That code didn't work or expired. Check the 6 digits or "
              'request a new code.';
        } else if (error.code == SyncErrorCode.networkUnavailable) {
          _flowErrorMessage = 'Connect to the internet to claim your account.';
        } else {
          _flowErrorMessage = describeCloudError(error.code);
        }
      });
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      setState(() {
        _flowErrorCode = SyncErrorCode.internalError;
        _flowErrorMessage =
            'Something went wrong on our end. Your data is safe on this '
            'device.';
      });
    } finally {
      mergeTimer?.cancel();
      finishTimer?.cancel();
      stepLabel.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(supabaseConfigProvider);
    final spacing = context.sbSpacing;

    if (config.cloudMode == CloudMode.unavailable) {
      return Scaffold(
        appBar: AppBar(title: const Text('Claim Account')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(spacing.xl),
                child: const CloudUnavailableCard(showBackToProfile: true),
              ),
            ),
          ),
        ),
      );
    }

    final account = ref.watch(cloudAccountStateProvider).asData?.value;
    final identity = ref.watch(identityControllerProvider).asData?.value;
    final isOffline = account?.isOnline == false;
    final isAnonymousCloud =
        account?.accountState == AccountState.anonymousCloud;

    final appBarTitle = _step == _ClaimStep.otp
        ? 'Verify Email'
        : 'Claim Account';

    return PopScope(
      canPop: _step == _ClaimStep.intro || _step == _ClaimStep.success,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        } else {
          _emailController.clear();
          _otpController.clear();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _step == _ClaimStep.success
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
                  onPressed: _handleBack,
                ),
          title: Text(appBarTitle),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  spacing.xl,
                  spacing.lg,
                  spacing.xl,
                  spacing.xxl,
                ),
                child: switch (_step) {
                  _ClaimStep.intro => _buildIntro(
                    context,
                    displayHandle: identity?.displayHandle ?? 'this device',
                    isAnonymousCloud: isAnonymousCloud,
                  ),
                  _ClaimStep.email => _buildEmailStep(
                    context,
                    isOffline: isOffline,
                  ),
                  _ClaimStep.otp => _buildOtpStep(
                    context,
                    isOffline: isOffline,
                  ),
                  _ClaimStep.success => _buildSuccessStep(
                    context,
                    result: _result!,
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIntro(
    BuildContext context, {
    required String displayHandle,
    required bool isAnonymousCloud,
  }) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Make your streaks recoverable',
            style: textTheme.headlineMedium,
          ),
        ),
        SizedBox(height: spacing.sm),
        Text(
          'Keep all your local habits, check-ins, shields, and badges. Verify '
          'with a 6-digit email code — no password required.',
          style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
        ),
        if (isAnonymousCloud) ...[
          SizedBox(height: spacing.md),
          const SbInfoBanner(
            neutral: true,
            icon: Icons.merge_type_rounded,
            title: 'Automatic merge',
            message:
                'Both this device and your anonymous cloud backup will merge '
                'automatically without duplicates.',
          ),
        ],
        SizedBox(height: spacing.lg),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pseudonym handle rule', style: textTheme.titleMedium),
              SizedBox(height: spacing.xs),
              Text(
                'Claiming into a fresh account keeps this device\'s current '
                'handle ($displayHandle). Signing into an existing account '
                'keeps that account\'s handle and adds this device as a '
                'secondary device.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.md),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("What is & isn't stored", style: textTheme.titleMedium),
              SizedBox(height: spacing.sm),
              Text(
                '• Stored for recovery: your habits, check-ins, pause periods, '
                'shield usages, badges, and pseudonym handle.',
                style: textTheme.bodySmall,
              ),
              SizedBox(height: spacing.xs),
              Text(
                '• Email privacy: Used only to send your sign-in code. Never '
                'shown publicly, never stored in app history, and never shared '
                'with other users.',
                style: textTheme.bodySmall,
              ),
              SizedBox(height: spacing.xs),
              Text(
                '• Never stored or transferred: no password, no recovery '
                'phrase, and your Ed25519 private key stays on this device.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: () {
            setState(() => _step = _ClaimStep.email);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _emailFocus.requestFocus();
            });
          },
          child: const Text('Continue with Email'),
        ),
        SizedBox(height: spacing.sm),
        TextButton(
          onPressed: () => context.push(AppRoutes.accountSignIn),
          child: const Text('I already have an account'),
        ),
      ],
    );
  }

  Widget _buildEmailStep(BuildContext context, {required bool isOffline}) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Enter your email', style: textTheme.headlineMedium),
        ),
        SizedBox(height: spacing.sm),
        Text(
          'Enter your email to receive a 6-digit verification code. No '
          'password needed.',
          style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.lg),
        TextField(
          controller: _emailController,
          focusNode: _emailFocus,
          enabled: !_isSending,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          onChanged: (_) {
            if (_emailError != null) setState(() => _emailError = null);
          },
          onSubmitted: (_) {
            if (!isOffline && !_isSending) _sendCode(isResend: false);
          },
          decoration: InputDecoration(
            labelText: 'Email address',
            errorText: _emailError,
          ),
        ),
        if (isOffline) ...[
          SizedBox(height: spacing.md),
          const SbInfoBanner(
            neutral: true,
            icon: Icons.cloud_off_rounded,
            title: 'Offline',
            message: 'Connect to the internet to claim your account.',
          ),
        ] else if (_flowErrorMessage != null) ...[
          SizedBox(height: spacing.md),
          SbErrorBanner(
            title: "Couldn't send code",
            message: _flowErrorMessage!,
            onRetry: () => _sendCode(isResend: false),
          ),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: _isSending || isOffline
              ? null
              : () => _sendCode(isResend: false),
          child: _isSending
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.brandOnPrimary,
                  ),
                )
              : const Text('Send code'),
        ),
      ],
    );
  }

  Widget _buildOtpStep(BuildContext context, {required bool isOffline}) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final hasSixDigits = _otpController.text.trim().length == 6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Enter 6-digit code', style: textTheme.headlineMedium),
        ),
        SizedBox(height: spacing.sm),
        Text(
          'We sent a 6-digit code to ${_emailController.text.trim()}.',
          style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.lg),
        SbOtpCodeField(
          controller: _otpController,
          focusNode: _otpFocus,
          errorText: _otpError,
          enabled: !_isSending,
          onChanged: (_) => setState(() => _otpError = null),
          onSubmitted: (_) {
            if (hasSixDigits && !isOffline && !_isSending) _verifyAndClaim();
          },
        ),
        if (_flowErrorMessage != null) ...[
          SizedBox(height: spacing.md),
          _buildClaimErrorBanner(context),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: !hasSixDigits || isOffline || _isSending
              ? null
              : _verifyAndClaim,
          child: const Text('Verify & Claim'),
        ),
        SizedBox(height: spacing.md),
        Semantics(
          liveRegion: _resendReadyAnnouncement,
          label: _resendReadyAnnouncement
              ? 'Resend code is now available'
              : null,
          child: TextButton(
            onPressed: _resendSeconds > 0 || _isSending || isOffline
                ? null
                : () => _sendCode(isResend: true),
            child: Text(
              _resendSeconds > 0
                  ? 'Resend in ${_resendSeconds}s'
                  : 'Resend code',
              style: textTheme.labelLarge?.copyWith(
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: _isSending ? null : _handleBack,
          child: const Text('Use a different email'),
        ),
      ],
    );
  }

  Widget _buildClaimErrorBanner(BuildContext context) {
    final code = _flowErrorCode;
    final spacing = context.sbSpacing;

    if (code == SyncErrorCode.deviceKeyAlreadyBound) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbErrorBanner(
            title: 'Device key already linked',
            message: _flowErrorMessage!,
          ),
          SizedBox(height: spacing.sm),
          OutlinedButton(
            onPressed: () => context.push(AppRoutes.accountSignIn),
            child: const Text('Sign In Instead'),
          ),
          SizedBox(height: spacing.xs),
          TextButton(
            onPressed: () => context.go(AppRoutes.profile),
            child: const Text('Keep Using Locally'),
          ),
        ],
      );
    }

    if (code == SyncErrorCode.accountMerged) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbWarningBanner(
            title: 'Already claimed',
            message: _flowErrorMessage!,
            action: FilledButton(
              onPressed: () => context.push(AppRoutes.accountSignIn),
              child: const Text('Sign In to Finish'),
            ),
          ),
        ],
      );
    }

    return SbErrorBanner(
      title: "Couldn't claim account",
      message: _flowErrorMessage!,
      onRetry: _verifyAndClaim,
    );
  }

  Widget _buildSuccessStep(
    BuildContext context, {
    required ClaimAccountResponse result,
  }) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final counts = result.mergedCounts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbHeroCard(
          padding: EdgeInsets.all(spacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 36,
                color: colors.statusActive.foreground,
              ),
              SizedBox(height: spacing.md),
              Semantics(
                header: true,
                child: Text('Account claimed', style: textTheme.headlineMedium),
              ),
              SizedBox(height: spacing.sm),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(result.primaryHandle, style: textTheme.titleLarge),
                  CloudRolePill(
                    icon: Icons.verified_user_outlined,
                    label: 'Recoverable account',
                    foreground: colors.statusActive.foreground,
                    background: colors.statusActive.container,
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.lg),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Merged history', style: textTheme.titleMedium),
              SizedBox(height: spacing.md),
              _CountRow(label: 'Habits', count: counts['habits'] ?? 0),
              SizedBox(height: spacing.sm),
              _CountRow(label: 'Check-ins', count: counts['check_ins'] ?? 0),
              SizedBox(height: spacing.sm),
              _CountRow(label: 'Badges', count: counts['badge_unlocks'] ?? 0),
              SizedBox(height: spacing.sm),
              _CountRow(
                label: 'Pause periods',
                count: counts['habit_pause_periods'] ?? 0,
              ),
              SizedBox(height: spacing.sm),
              _CountRow(
                label: 'Shield usages',
                count: counts['shield_usages'] ?? 0,
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: () => context.go(AppRoutes.profile),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  final String label;
  final int count;

  const _CountRow({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
        ),
        Text(
          '$count',
          style: textTheme.titleMedium?.copyWith(
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    );
  }
}

class _AtomicProgressDialog extends StatelessWidget {
  final ValueNotifier<String> statusNotifier;
  final String caption;

  const _AtomicProgressDialog({
    required this.statusNotifier,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final reducedMotion = context.sbReducedMotion;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reducedMotion)
              Icon(Icons.sync_rounded, size: 32, color: colors.brandPrimary)
            else
              const CircularProgressIndicator(),
            SizedBox(height: spacing.lg),
            ValueListenableBuilder<String>(
              valueListenable: statusNotifier,
              builder: (_, value, _) => Semantics(
                liveRegion: true,
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
              ),
            ),
            SizedBox(height: spacing.sm),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
