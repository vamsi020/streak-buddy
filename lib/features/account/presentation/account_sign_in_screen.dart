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
import '../../sync/data/sync_transport.dart';
import '../application/account_providers.dart';
import 'cloud_ui_helpers.dart';

enum _SignInStep { intro, email, otp, success }

/// **Sign In / New-Device Recovery** flow (`/account/sign-in`).
///
/// Preserves the account's existing primary handle, merges local history with
/// union-of-dates rules (never deletes local data), and binds this device's
/// Ed25519 key (secondary if the account already has a primary).
class AccountSignInScreen extends ConsumerStatefulWidget {
  const AccountSignInScreen({super.key});

  @override
  ConsumerState<AccountSignInScreen> createState() =>
      _AccountSignInScreenState();
}

class _AccountSignInScreenState extends ConsumerState<AccountSignInScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _otpFocus = FocusNode();

  _SignInStep _step = _SignInStep.intro;
  bool _isSending = false;
  String? _emailError;
  String? _otpError;
  String? _flowErrorCode;
  String? _flowErrorMessage;
  BindDeviceResponse? _bindResponse;
  bool _syncPaused = false;

  Timer? _resendTimer;
  int _resendSeconds = 0;
  bool _resendReady = false;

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
      _resendReady = false;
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
          _resendReady = true;
        });
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  void _handleBack() {
    if (_step == _SignInStep.otp) {
      setState(() {
        _step = _SignInStep.email;
        _otpError = null;
        _flowErrorCode = null;
        _flowErrorMessage = null;
        _otpController.clear();
      });
      return;
    }
    if (_step == _SignInStep.email) {
      setState(() {
        _step = _SignInStep.intro;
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
        _flowErrorMessage = 'Connect to the internet to sign in.';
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
        _step = _SignInStep.otp;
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
            ? 'Connect to the internet to sign in.'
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

  Future<void> _verifyAndSignIn() async {
    final account = ref.read(cloudAccountStateProvider).asData?.value;
    if (account?.isOnline == false) {
      setState(() {
        _flowErrorCode = SyncErrorCode.networkUnavailable;
        _flowErrorMessage = 'Connect to the internet to sign in.';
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
    final stepLabel = ValueNotifier<String>('Verifying your account…');

    setState(() {
      _otpError = null;
      _flowErrorCode = null;
      _flowErrorMessage = null;
    });

    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogContext.sbReducedMotion)
                  Icon(
                    Icons.sync_rounded,
                    size: 32,
                    color: dialogContext.sbColors.brandPrimary,
                  )
                else
                  const CircularProgressIndicator(),
                SizedBox(height: dialogContext.sbSpacing.lg),
                ValueListenableBuilder<String>(
                  valueListenable: stepLabel,
                  builder: (_, value, _) => Semantics(
                    liveRegion: true,
                    child: Text(
                      value,
                      textAlign: TextAlign.center,
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                  ),
                ),
                SizedBox(height: dialogContext.sbSpacing.sm),
                Text(
                  'Your local habits are safe and will merge automatically.',
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: dialogContext.sbColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Timer? linkTimer;
    Timer? restoreTimer;
    try {
      linkTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted) stepLabel.value = 'Linking this device…';
      });
      restoreTimer = Timer(const Duration(milliseconds: 700), () {
        if (mounted) stepLabel.value = 'Restoring your history…';
      });

      final response = await ref
          .read(cloudAccountControllerProvider.notifier)
          .signInToExistingAccount(email: email, otpCode: code);

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final controllerState = ref.read(cloudAccountControllerProvider);
      _resendTimer?.cancel();
      _emailController.clear();
      _otpController.clear();
      setState(() {
        _bindResponse = response;
        _syncPaused =
            controllerState.lastErrorCode == SyncErrorCode.syncPaused;
        _step = _SignInStep.success;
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
        } else if (error.code == SyncErrorCode.deviceKeyAlreadyBound) {
          _flowErrorMessage =
              'This device key is already linked to a different account. Sign '
              'in to that account, or keep using Streak Buddy locally.';
        } else if (error.code == SyncErrorCode.networkUnavailable) {
          _flowErrorMessage = 'Connect to the internet to sign in.';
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
      linkTimer?.cancel();
      restoreTimer?.cancel();
      stepLabel.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(supabaseConfigProvider);
    final spacing = context.sbSpacing;

    if (config.cloudMode == CloudMode.unavailable) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sign In')),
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
    final isOffline = account?.isOnline == false;

    return PopScope(
      canPop: _step == _SignInStep.intro || _step == _SignInStep.success,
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
          leading: _step == _SignInStep.success
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
                  onPressed: _handleBack,
                ),
          title: Text(_step == _SignInStep.otp ? 'Verify Email' : 'Sign In'),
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
                  _SignInStep.intro => _buildIntro(
                    context,
                    isOffline: isOffline,
                  ),
                  _SignInStep.email => _buildEmailStep(
                    context,
                    isOffline: isOffline,
                  ),
                  _SignInStep.otp => _buildOtpStep(
                    context,
                    isOffline: isOffline,
                  ),
                  _SignInStep.success => _buildSuccessStep(
                    context,
                    response: _bindResponse!,
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIntro(BuildContext context, {required bool isOffline}) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Restore your account on this device',
            style: textTheme.headlineMedium,
          ),
        ),
        SizedBox(height: spacing.lg),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Local history kept & merged',
                style: textTheme.titleMedium,
              ),
              SizedBox(height: spacing.xs),
              Text(
                'Any habits and check-ins already on this device will be kept '
                'and merged with your cloud history — nothing is deleted.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              SizedBox(height: spacing.md),
              Text('Handle preservation rule', style: textTheme.titleMedium),
              SizedBox(height: spacing.xs),
              Text(
                'If this account already has a primary device, this account\'s '
                'handle will be kept and this device will be added as a '
                'secondary device.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              SizedBox(height: spacing.md),
              Text('Key security', style: textTheme.titleMedium),
              SizedBox(height: spacing.xs),
              Text(
                "Your device's encryption key is linked to your account. "
                'Private keys are never copied or transferred between devices.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (isOffline) ...[
          SizedBox(height: spacing.md),
          const SbInfoBanner(
            neutral: true,
            icon: Icons.cloud_off_rounded,
            title: 'Offline',
            message: 'Connect to the internet to sign in.',
          ),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: isOffline
              ? null
              : () {
                  setState(() => _step = _SignInStep.email);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _emailFocus.requestFocus();
                  });
                },
          child: const Text('Continue with Email'),
        ),
        SizedBox(height: spacing.sm),
        TextButton(
          onPressed: () => context.push(AppRoutes.accountClaim),
          child: const Text("New here? Claim this device's history instead"),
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
          'Enter the email linked to your account to receive a 6-digit code.',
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
            message: 'Connect to the internet to sign in.',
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
            if (hasSixDigits && !isOffline && !_isSending) _verifyAndSignIn();
          },
        ),
        if (_flowErrorMessage != null) ...[
          SizedBox(height: spacing.md),
          SbErrorBanner(
            title: "Couldn't sign in",
            message: _flowErrorMessage!,
            onRetry: _flowErrorCode == SyncErrorCode.deviceKeyAlreadyBound
                ? null
                : _verifyAndSignIn,
          ),
          if (_flowErrorCode == SyncErrorCode.deviceKeyAlreadyBound) ...[
            SizedBox(height: spacing.sm),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _step = _SignInStep.email;
                  _flowErrorCode = null;
                  _flowErrorMessage = null;
                  _otpController.clear();
                });
              },
              child: const Text('Try Another Email'),
            ),
            SizedBox(height: spacing.xs),
            TextButton(
              onPressed: () => context.go(AppRoutes.profile),
              child: const Text('Keep Using Locally'),
            ),
          ],
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: !hasSixDigits || isOffline || _isSending
              ? null
              : _verifyAndSignIn,
          child: const Text('Verify & Sign In'),
        ),
        SizedBox(height: spacing.md),
        Semantics(
          liveRegion: _resendReady,
          label: _resendReady ? 'Resend code is now available' : null,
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

  Widget _buildSuccessStep(
    BuildContext context, {
    required BindDeviceResponse response,
  }) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final rawHandle = response.profile['display_handle'];
    final displayHandle = rawHandle is String && rawHandle.isNotEmpty
        ? rawHandle
        : 'Streak Buddy Account';
    final isPrimary = response.device['is_primary'] == true;
    final roleLabel = isPrimary ? 'Primary device' : 'Secondary device';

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
                child: Text('Welcome back', style: textTheme.headlineMedium),
              ),
              SizedBox(height: spacing.sm),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(displayHandle, style: textTheme.titleLarge),
                  Semantics(
                    label: 'This device role: $roleLabel',
                    child: ExcludeSemantics(
                      child: CloudRolePill(
                        icon: isPrimary
                            ? Icons.verified_user_outlined
                            : Icons.devices_outlined,
                        label: roleLabel,
                        foreground: isPrimary
                            ? colors.statusProtected.foreground
                            : colors.textSecondary,
                        background: isPrimary
                            ? colors.statusProtected.container
                            : colors.surfaceSubtle,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.sm),
              Text(
                'This device is now linked and your history has been merged '
                'without deleting any local data.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (_syncPaused) ...[
          SizedBox(height: spacing.lg),
          SbWarningBanner(
            title: 'Sync paused',
            message:
                'Your account is signed in and your local data is safe. '
                'Initial pull exceeded the 20 MB staging limit.',
            action: TextButton(
              onPressed: () =>
                  ref.read(cloudAccountControllerProvider.notifier).syncNow(),
              child: const Text('Retry Sync'),
            ),
          ),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: () => context.go(AppRoutes.profile),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
