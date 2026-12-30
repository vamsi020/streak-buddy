import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../application/pulse_providers.dart';
import '../data/pulse_encryption_service.dart';
import '../data/pulse_recovery_service.dart';

enum _RecoveryMethod { recoveryCode, passphrase }

/// Recovery setup, new-device unlock, account key-conflict resolution, and
/// interrupted re-encryption resume screen for Social Pulse (`/pulse/recovery`).
///
/// Security invariants:
/// - Raw DEK, recovery codes, and passphrases are never logged or stored in
///   SQLite.
/// - Wrong recovery secret surfaces a calm inline error without wiping data.
class PulseRecoveryScreen extends ConsumerStatefulWidget {
  const PulseRecoveryScreen({super.key});

  @override
  ConsumerState<PulseRecoveryScreen> createState() =>
      _PulseRecoveryScreenState();
}

class _PulseRecoveryScreenState extends ConsumerState<PulseRecoveryScreen> {
  static const int _minPassphraseLength = 8;

  _RecoveryMethod _method = _RecoveryMethod.recoveryCode;
  String? _generatedRecoveryCode;
  bool _savedCodeConfirmed = false;
  bool _obscurePassphrase = true;
  bool _obscureConfirm = true;
  bool _obscureUnlockSecret = true;
  bool _lostSecretExpanded = false;

  final TextEditingController _passphraseController = TextEditingController();
  final TextEditingController _confirmPassphraseController =
      TextEditingController();
  final TextEditingController _unlockSecretController = TextEditingController();

  bool _isBusy = false;
  bool _setupSucceeded = false;
  bool _setupSyncedToAccount = false;
  bool _unlockSucceeded = false;
  String? _statusFeedback;
  String? _errorTitle;
  String? _errorMessage;
  int _progressCompleted = 0;
  int _progressTotal = 0;

  String _ensureGeneratedRecoveryCode() {
    return _generatedRecoveryCode ??= ref
        .read(pulseEncryptionServiceProvider)
        .generateRecoveryCode();
  }

  @override
  void dispose() {
    _passphraseController.dispose();
    _confirmPassphraseController.dispose();
    _unlockSecretController.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_errorTitle != null || _errorMessage != null) {
      setState(() {
        _errorTitle = null;
        _errorMessage = null;
      });
    }
  }

  void _returnToWritings() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.pulseWritings);
    }
  }

  Future<void> _copyGeneratedCode() async {
    await Clipboard.setData(
      ClipboardData(text: _ensureGeneratedRecoveryCode()),
    );
    if (!mounted) return;
    setState(() => _statusFeedback = 'Recovery code copied');
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('Recovery code copied'),
        ),
      );
  }

  Future<void> _submitSetup() async {
    _clearError();
    final isRecoveryCode = _method == _RecoveryMethod.recoveryCode;
    final String secret;

    if (isRecoveryCode) {
      if (!_savedCodeConfirmed) {
        return;
      }
      secret = _ensureGeneratedRecoveryCode();
    } else {
      final pass = _passphraseController.text.trim();
      final confirm = _confirmPassphraseController.text.trim();
      if (pass.length < _minPassphraseLength) {
        setState(() {
          _errorTitle = 'Passphrase is too short';
          _errorMessage =
              'Choose a passphrase with at least $_minPassphraseLength '
              'characters.';
        });
        return;
      }
      if (pass != confirm) {
        setState(() {
          _errorTitle = 'Passphrases do not match';
          _errorMessage =
              'Please make sure both passphrase fields match before saving.';
        });
        return;
      }
      secret = pass;
    }

    setState(() {
      _isBusy = true;
      _statusFeedback = null;
    });

    try {
      final recoveryService = ref.read(pulseRecoveryServiceProvider);
      await recoveryService.setupRecovery(
        secret: secret,
        isRecoveryCode: isRecoveryCode,
      );
      final meta = await recoveryService.readEnvelopeMeta();
      final isSynced = meta?.syncedAt != null;
      if (!mounted) return;
      _passphraseController.clear();
      _confirmPassphraseController.clear();
      setState(() {
        _isBusy = false;
        _setupSucceeded = true;
        _setupSyncedToAccount = isSynced;
        _statusFeedback = isSynced
            ? 'Recovery setup complete'
            : 'Recovery envelope saved locally';
      });
    } on PulseCryptoException {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't save recovery key";
        _errorMessage =
            'Check your recovery secret and try again. Your local writings '
            'remain safe.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't finish recovery setup";
        _errorMessage =
            'Make sure you are connected and try again. Your local writings '
            'were not changed.';
      });
    }
  }

  Future<void> _submitUnlock({required bool isKeyConflict}) async {
    _clearError();
    final isRecoveryCode = _method == _RecoveryMethod.recoveryCode;
    final rawSecret = _unlockSecretController.text;
    if (rawSecret.trim().isEmpty) {
      setState(() {
        _errorTitle = 'Recovery secret required';
        _errorMessage = isRecoveryCode
            ? 'Enter your recovery code to continue.'
            : 'Enter your passphrase to continue.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _progressCompleted = 0;
      _progressTotal = 0;
      _statusFeedback = null;
    });

    try {
      await ref
          .read(pulseRecoveryServiceProvider)
          .unlockWithSecret(
            secret: rawSecret,
            isRecoveryCode: isRecoveryCode,
            onProgress: (completed, total) {
              if (!mounted) return;
              setState(() {
                _progressCompleted = completed;
                _progressTotal = total;
              });
            },
          );
      if (!mounted) return;
      _unlockSecretController.clear();
      setState(() {
        _isBusy = false;
        _unlockSucceeded = true;
        _statusFeedback = isKeyConflict
            ? 'Writings re-encrypted and unlocked'
            : 'Writings unlocked';
      });
    } on PulseWrongRecoverySecretException {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "That didn't match";
        _errorMessage =
            "That recovery code or passphrase didn't match. Nothing was "
            'erased — check for typos and try again.';
      });
    } on PulseCryptoException catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't unlock writings";
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't unlock right now";
        _errorMessage =
            'Check your connection and try again. Your local writings remain '
            'safe.';
      });
    }
  }

  Future<void> _resumeReencryption() async {
    _clearError();
    setState(() {
      _isBusy = true;
      _progressCompleted = 0;
      _progressTotal = 0;
      _statusFeedback = null;
    });

    try {
      await ref
          .read(pulseRecoveryServiceProvider)
          .resumeReencryptionIfNeeded(
            onProgress: (completed, total) {
              if (!mounted) return;
              setState(() {
                _progressCompleted = completed;
                _progressTotal = total;
              });
            },
          );
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _unlockSucceeded = true;
        _statusFeedback = 'Re-encryption complete';
      });
    } on PulseCryptoException catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't resume re-encryption";
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorTitle = "Couldn't resume re-encryption";
        _errorMessage =
            'Please try again. Your local writings stay safely paused from '
            'syncing.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final vaultStateAsync = ref.watch(pulseVaultStateProvider);
    final vaultState =
        vaultStateAsync.asData?.value ?? PulseVaultState.unlocked;

    final String appBarTitle;
    if (_unlockSucceeded && vaultState == PulseVaultState.unlocked) {
      appBarTitle = 'Writings unlocked';
    } else {
      appBarTitle = switch (vaultState) {
        PulseVaultState.unlocked => 'Recovery key',
        PulseVaultState.lockedNewDevice => 'Unlock writings',
        PulseVaultState.keyConflictHold => 'Unlock account key',
        PulseVaultState.reencrypting => 'Resume re-encryption',
      };
    }

    return Scaffold(
      appBar: AppBar(title: Semantics(header: true, child: Text(appBarTitle))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(spacing.lg),
              child: vaultStateAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => SbErrorBanner(
                  title: "Couldn't check vault state",
                  message:
                      'There was a problem reading your recovery status. '
                      'Please try again.',
                  onRetry: () => ref.invalidate(pulseVaultStateProvider),
                ),
                data: (state) {
                  if (_unlockSucceeded && state == PulseVaultState.unlocked) {
                    return _buildSuccessView(
                      title: 'Your writings are unlocked',
                      message:
                          'This device can now decrypt and sync your Social '
                          'Pulse writings safely.',
                    );
                  }
                  if (_setupSucceeded && state == PulseVaultState.unlocked) {
                    return _buildSuccessView(
                      title: _setupSyncedToAccount
                          ? 'Recovery is active'
                          : 'Recovery saved locally',
                      message: _setupSyncedToAccount
                          ? 'Your key envelope is safely backed up. Keep your '
                                'recovery code or passphrase somewhere safe.'
                          : 'Recovery envelope prepared locally. Connect to '
                                'back it up to your account.',
                    );
                  }
                  return switch (state) {
                    PulseVaultState.unlocked => _buildSetupView(context),
                    PulseVaultState.lockedNewDevice => _buildUnlockView(
                      context,
                      isKeyConflict: false,
                    ),
                    PulseVaultState.keyConflictHold => _buildUnlockView(
                      context,
                      isKeyConflict: true,
                    ),
                    PulseVaultState.reencrypting => _buildReencryptView(
                      context,
                    ),
                  };
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessView({required String title, required String message}) {
    final spacing = context.sbSpacing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SbInfoBanner(
          icon: Icons.verified_user_outlined,
          title: title,
          message: message,
        ),
        if (_statusFeedback != null) ...[
          SizedBox(height: spacing.sm),
          Semantics(liveRegion: true, child: Text(_statusFeedback!)),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: _returnToWritings,
          style: FilledButton.styleFrom(
            minimumSize: Size(spacing.touchMin, spacing.touchMin),
          ),
          child: const Text('Back to My writings'),
        ),
      ],
    );
  }

  Widget _buildSetupView(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final isCode = _method == _RecoveryMethod.recoveryCode;
    final recoveryCode = isCode ? _ensureGeneratedRecoveryCode() : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SbInfoBanner(
          neutral: true,
          icon: Icons.shield_outlined,
          title: 'Only you can decrypt your writings',
          message:
              'If you lose both this device and your recovery code or '
              'passphrase, old encrypted writings cannot be recovered — not '
              'even by Streak Buddy.',
        ),
        SizedBox(height: spacing.lg),
        SegmentedButton<_RecoveryMethod>(
          segments: const [
            ButtonSegment<_RecoveryMethod>(
              value: _RecoveryMethod.recoveryCode,
              label: Text('Recovery code'),
            ),
            ButtonSegment<_RecoveryMethod>(
              value: _RecoveryMethod.passphrase,
              label: Text('Passphrase'),
            ),
          ],
          selected: <_RecoveryMethod>{_method},
          onSelectionChanged: _isBusy
              ? null
              : (selection) {
                  setState(() {
                    _method = selection.first;
                    _statusFeedback = null;
                    _errorTitle = null;
                    _errorMessage = null;
                  });
                },
        ),
        SizedBox(height: spacing.lg),
        if (_errorTitle != null && _errorMessage != null) ...[
          SbErrorBanner(title: _errorTitle!, message: _errorMessage!),
          SizedBox(height: spacing.lg),
        ],
        if (isCode) ...[
          SbSurfaceCard(
            backgroundColor: colors.surfaceSubtle,
            padding: EdgeInsets.all(spacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Your recovery code',
                  style: textTheme.labelLarge?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                SizedBox(height: spacing.sm),
                SelectableText(
                  _formatRecoveryCodeForDisplay(recoveryCode!),
                  style: AppTheme.codeMono(
                    textTheme,
                    color: colors.textPrimary,
                  ),
                ),
                SizedBox(height: spacing.md),
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _copyGeneratedCode,
                      style: OutlinedButton.styleFrom(
                        minimumSize: Size(spacing.touchMin, spacing.touchMin),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy code'),
                    ),
                    if (_statusFeedback != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _statusFeedback!,
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.statusActive.foreground,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: spacing.md),
          CheckboxListTile(
            value: _savedCodeConfirmed,
            contentPadding: EdgeInsets.symmetric(horizontal: spacing.xs),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I saved this recovery code somewhere safe'),
            onChanged: _isBusy
                ? null
                : (value) {
                    setState(() => _savedCodeConfirmed = value ?? false);
                  },
          ),
          SizedBox(height: spacing.lg),
          FilledButton(
            onPressed: (_savedCodeConfirmed && !_isBusy) ? _submitSetup : null,
            style: FilledButton.styleFrom(
              minimumSize: Size(spacing.touchMin, spacing.touchMin),
            ),
            child: _isBusy
                ? const Text('Saving…')
                : const Text('Save recovery setup'),
          ),
        ] else ...[
          TextField(
            controller: _passphraseController,
            obscureText: _obscurePassphrase,
            enabled: !_isBusy,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => _clearError(),
            decoration: InputDecoration(
              labelText: 'Passphrase',
              helperText: 'At least $_minPassphraseLength characters',
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassphrase = !_obscurePassphrase),
                tooltip: _obscurePassphrase
                    ? 'Show passphrase'
                    : 'Hide passphrase',
                icon: Icon(
                  _obscurePassphrase
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.md),
          TextField(
            controller: _confirmPassphraseController,
            obscureText: _obscureConfirm,
            enabled: !_isBusy,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => _clearError(),
            decoration: InputDecoration(
              labelText: 'Confirm passphrase',
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
                tooltip: _obscureConfirm
                    ? 'Show confirmation'
                    : 'Hide confirmation',
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.lg),
          FilledButton(
            onPressed: _isBusy ? null : _submitSetup,
            style: FilledButton.styleFrom(
              minimumSize: Size(spacing.touchMin, spacing.touchMin),
            ),
            child: _isBusy
                ? const Text('Saving…')
                : const Text('Save passphrase'),
          ),
        ],
        if (_isBusy) ...[
          SizedBox(height: spacing.md),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }

  Widget _buildUnlockView(BuildContext context, {required bool isKeyConflict}) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final isCode = _method == _RecoveryMethod.recoveryCode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SbInfoBanner(
          neutral: true,
          icon: isKeyConflict
              ? Icons.sync_problem_rounded
              : Icons.lock_outline_rounded,
          title: isKeyConflict
              ? 'Account key conflict'
              : 'Unlock your encrypted writings',
          message: isKeyConflict
              ? 'This account uses a different encryption key than this '
                    'device. Your local writings stay safe and paused from '
                    "syncing until you unlock the account's recovery key and "
                    're-encrypt them.'
              : 'Enter your recovery code or passphrase to decrypt your '
                    'writings on this device.',
        ),
        SizedBox(height: spacing.lg),
        SegmentedButton<_RecoveryMethod>(
          segments: const [
            ButtonSegment<_RecoveryMethod>(
              value: _RecoveryMethod.recoveryCode,
              label: Text('Recovery code'),
            ),
            ButtonSegment<_RecoveryMethod>(
              value: _RecoveryMethod.passphrase,
              label: Text('Passphrase'),
            ),
          ],
          selected: <_RecoveryMethod>{_method},
          onSelectionChanged: _isBusy
              ? null
              : (selection) {
                  setState(() {
                    _method = selection.first;
                    _statusFeedback = null;
                    _errorTitle = null;
                    _errorMessage = null;
                  });
                },
        ),
        SizedBox(height: spacing.lg),
        if (_errorTitle != null && _errorMessage != null) ...[
          SbErrorBanner(title: _errorTitle!, message: _errorMessage!),
          SizedBox(height: spacing.lg),
        ],
        TextField(
          controller: _unlockSecretController,
          obscureText: !isCode && _obscureUnlockSecret,
          enabled: !_isBusy,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onChanged: (_) => _clearError(),
          onSubmitted: (_) {
            if (!_isBusy) {
              _submitUnlock(isKeyConflict: isKeyConflict);
            }
          },
          style: isCode
              ? AppTheme.codeMono(textTheme, color: colors.textPrimary)
              : null,
          decoration: InputDecoration(
            labelText: isCode ? 'Recovery code' : 'Passphrase',
            hintText: isCode ? 'XXXX-XXXX-…' : 'Enter your passphrase',
            suffixIcon: isCode
                ? null
                : IconButton(
                    onPressed: () => setState(
                      () => _obscureUnlockSecret = !_obscureUnlockSecret,
                    ),
                    tooltip: _obscureUnlockSecret
                        ? 'Show passphrase'
                        : 'Hide passphrase',
                    icon: Icon(
                      _obscureUnlockSecret
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
          ),
        ),
        SizedBox(height: spacing.lg),
        FilledButton(
          onPressed: _isBusy
              ? null
              : () => _submitUnlock(isKeyConflict: isKeyConflict),
          style: FilledButton.styleFrom(
            minimumSize: Size(spacing.touchMin, spacing.touchMin),
          ),
          child: Text(
            _isBusy
                ? (isKeyConflict ? 'Re-encrypting…' : 'Unlocking…')
                : (isKeyConflict ? 'Unlock & re-encrypt' : 'Unlock writings'),
          ),
        ),
        if (_isBusy) ...[
          SizedBox(height: spacing.md),
          const LinearProgressIndicator(),
          if (isKeyConflict && _progressTotal > 0) ...[
            SizedBox(height: spacing.xs),
            Text(
              'Re-encrypting your writings locally… '
              '$_progressCompleted / $_progressTotal',
              style: textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ],
        ],
        SizedBox(height: spacing.lg),
        TextButton.icon(
          onPressed: () =>
              setState(() => _lostSecretExpanded = !_lostSecretExpanded),
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            minimumSize: Size(spacing.touchMin, spacing.touchMin),
          ),
          icon: Icon(
            _lostSecretExpanded
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
          ),
          label: const Text('What if I lost my recovery code or passphrase?'),
        ),
        if (_lostSecretExpanded) ...[
          SizedBox(height: spacing.xs),
          SbSurfaceCard(
            backgroundColor: colors.surfaceSubtle,
            padding: EdgeInsets.all(spacing.lg),
            child: Text(
              'Streak Buddy cannot reset or bypass your encryption key. If '
              'both your previous device and recovery secret are permanently '
              'lost, older encrypted writings cannot be decrypted.',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReencryptView(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SbInfoBanner(
          neutral: true,
          icon: Icons.sync_rounded,
          title: 'Re-encryption paused',
          message:
              'Re-encryption was paused partway through. Your local writings '
              'are safe and paused from syncing until this finishes.',
        ),
        if (_errorTitle != null && _errorMessage != null) ...[
          SizedBox(height: spacing.lg),
          SbErrorBanner(title: _errorTitle!, message: _errorMessage!),
        ],
        SizedBox(height: spacing.xl),
        FilledButton(
          onPressed: _isBusy ? null : _resumeReencryption,
          style: FilledButton.styleFrom(
            minimumSize: Size(spacing.touchMin, spacing.touchMin),
          ),
          child: Text(_isBusy ? 'Resuming…' : 'Resume re-encryption'),
        ),
        if (_isBusy) ...[
          SizedBox(height: spacing.md),
          const LinearProgressIndicator(),
          if (_progressTotal > 0) ...[
            SizedBox(height: spacing.xs),
            Text(
              'Re-encrypting your writings locally… '
              '$_progressCompleted / $_progressTotal',
              style: textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// Formats an 8-group recovery code into two 4-group lines so groups never
/// split across wrapped lines on narrow mobile widths.
String _formatRecoveryCodeForDisplay(String code) {
  final groups = code.split('-');
  if (groups.length <= 4) {
    return code;
  }
  return '${groups.sublist(0, 4).join('-')}\n${groups.sublist(4).join('-')}';
}
