import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/config/supabase_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../account/application/account_providers.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../onboarding/application/identity_providers.dart';
import '../application/pulse_providers.dart';
import '../data/pulse_writing_repository.dart';
import 'widgets/pulse_delete_sheet.dart';
import 'widgets/pulse_formatters.dart';
import 'widgets/sb_privacy_badge.dart';

enum _DraftSaveStatus { idle, saving, saved, error }

/// Distraction-free encrypted writing editor supporting both:
/// - **Create mode** (`/pulse/write`, optional `?questionId=<id>`)
/// - **Extend / edit mode** (`/pulse/writings/:id`)
class PulseWritingEditorScreen extends ConsumerStatefulWidget {
  final String? questionId;
  final String? writingId;

  const PulseWritingEditorScreen({super.key, this.questionId, this.writingId});

  bool get isEditMode => writingId != null && writingId!.isNotEmpty;

  @override
  ConsumerState<PulseWritingEditorScreen> createState() =>
      _PulseWritingEditorScreenState();
}

class _PulseWritingEditorScreenState
    extends ConsumerState<PulseWritingEditorScreen> {
  final TextEditingController _bodyController = TextEditingController();
  final FocusNode _bodyFocusNode = FocusNode();

  Timer? _draftDebounce;
  bool _isInitializing = true;
  bool _isSaving = false;
  bool _isDeleting = false;
  bool _isLocked = false;
  bool _isNotFound = false;
  String? _loadErrorMessage;
  String? _saveErrorMessage;
  _DraftSaveStatus _draftStatus = _DraftSaveStatus.idle;
  String _lastPersistedDraft = '';

  PulseDecryptedWriting? _existingWriting;
  PulseQuestion? _question;
  String? _topicLabel;

  String get _draftKey => widget.isEditMode
      ? pulseEditDraftKey(widget.writingId!)
      : pulseCreateDraftKey(questionId: widget.questionId);

  @override
  void initState() {
    super.initState();
    _bodyController.addListener(_onTextChanged);
    unawaited(_loadInitialState());
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _bodyController.removeListener(_onTextChanged);
    _bodyController.dispose();
    _bodyFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadInitialState() async {
    setState(() {
      _isInitializing = true;
      _loadErrorMessage = null;
      _isLocked = false;
      _isNotFound = false;
    });

    try {
      final writingRepo = ref.read(pulseWritingRepositoryProvider);
      final catalogRepo = ref.read(pulseCatalogRepositoryProvider);
      await catalogRepo.ensureBundledCatalogSeeded();

      String? resolvedQuestionId = widget.questionId;

      if (widget.isEditMode) {
        final existing = await writingRepo.getDecryptedWriting(
          widget.writingId!,
        );
        if (!mounted) return;
        if (existing == null || existing.metadata.isDeleted) {
          setState(() {
            _isNotFound = true;
            _isInitializing = false;
          });
          return;
        }
        _existingWriting = existing;
        resolvedQuestionId = existing.metadata.questionId;
        if (existing.isLocked) {
          setState(() {
            _isLocked = true;
            _isInitializing = false;
          });
          return;
        }
        final draft = await writingRepo.readDraft(_draftKey);
        if (!mounted) return;
        final initialBody =
            (draft != null && !draft.isLocked && draft.plaintext != null)
            ? draft.plaintext!
            : (existing.plaintext ?? '');
        _lastPersistedDraft =
            (draft != null && !draft.isLocked && draft.plaintext != null)
            ? draft.plaintext!
            : '';
        _setControllerTextSilently(initialBody);
        if (draft != null && !draft.isLocked && draft.plaintext != null) {
          _draftStatus = _DraftSaveStatus.saved;
        }
      } else {
        final draft = await writingRepo.readDraft(_draftKey);
        if (!mounted) return;
        if (draft != null && !draft.isLocked && draft.plaintext != null) {
          _lastPersistedDraft = draft.plaintext!;
          _setControllerTextSilently(draft.plaintext!);
          _draftStatus = _DraftSaveStatus.saved;
        }
      }

      if (resolvedQuestionId != null && resolvedQuestionId.isNotEmpty) {
        final question = await catalogRepo.getQuestionById(resolvedQuestionId);
        String? topicLabel;
        final defaultTopicId = question?.defaultTopicId;
        if (defaultTopicId != null) {
          final topics = await catalogRepo.getAllTopics();
          final canonicalId =
              resolveCanonicalTopicId(defaultTopicId, topics) ?? defaultTopicId;
          for (final topic in topics) {
            if (topic.id == canonicalId) {
              topicLabel = topic.label;
              break;
            }
          }
        }
        if (!mounted) return;
        _question = question;
        _topicLabel = topicLabel;
      }

      if (!mounted) return;
      setState(() {
        _isInitializing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadErrorMessage =
            "Couldn't load this writing right now. Please try again.";
        _isInitializing = false;
      });
    }
  }

  void _setControllerTextSilently(String value) {
    _bodyController.removeListener(_onTextChanged);
    _bodyController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _bodyController.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (_isInitializing || _isLocked || _isNotFound) return;
    setState(() {
      if (_saveErrorMessage != null) _saveErrorMessage = null;
    });

    _draftDebounce?.cancel();
    _draftDebounce = Timer(
      const Duration(milliseconds: 450),
      () => unawaited(_persistDraft()),
    );
  }

  Future<void> _persistDraft() async {
    if (!mounted || _isSaving || _isDeleting || _isLocked || _isNotFound) {
      return;
    }
    final text = _bodyController.text;
    if (text == _lastPersistedDraft) return;

    final writingRepo = ref.read(pulseWritingRepositoryProvider);
    if (text.trim().isEmpty) {
      try {
        await writingRepo.deleteDraft(_draftKey);
        _lastPersistedDraft = '';
        if (mounted) {
          setState(() => _draftStatus = _DraftSaveStatus.idle);
        }
      } catch (_) {
        // Non-fatal draft clear failure; keep editor calm.
      }
      return;
    }

    if (text.length > kPulseMaxBodyChars) {
      return;
    }

    if (mounted) {
      setState(() => _draftStatus = _DraftSaveStatus.saving);
    }
    try {
      await writingRepo.saveDraft(draftKey: _draftKey, bodyText: text);
      _lastPersistedDraft = text;
      if (mounted) {
        setState(() => _draftStatus = _DraftSaveStatus.saved);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _draftStatus = _DraftSaveStatus.error);
      }
    }
  }

  PulseSyncState _resolveTargetSyncState() {
    final config = ref.read(supabaseConfigProvider);
    if (config.cloudMode != CloudMode.available) {
      return PulseSyncState.localOnly;
    }
    final accountState = ref.read(cloudAccountStateProvider).asData?.value;
    if (accountState == null ||
        accountState.accountState == AccountState.localOnly) {
      return PulseSyncState.localOnly;
    }
    return PulseSyncState.pending;
  }

  String _resolveAuthorId() {
    final accountState = ref.read(cloudAccountStateProvider).asData?.value;
    if (accountState?.userId != null && accountState!.userId!.isNotEmpty) {
      return accountState.userId!;
    }
    final identity = ref.read(identityControllerProvider).asData?.value;
    if (identity != null && identity.anonymousId.isNotEmpty) {
      return identity.anonymousId;
    }
    return 'local';
  }

  Future<void> _handleBack() async {
    _draftDebounce?.cancel();
    await _persistDraft();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.pulseWritings);
    }
  }

  Future<void> _handleSave() async {
    final body = _bodyController.text;
    if (body.trim().isEmpty || body.length > kPulseMaxBodyChars) return;
    if (_isSaving || _isDeleting || _isLocked) return;

    _draftDebounce?.cancel();
    setState(() {
      _isSaving = true;
      _saveErrorMessage = null;
    });

    final writingRepo = ref.read(pulseWritingRepositoryProvider);
    final checkInController = ref.read(checkInControllerProvider);
    final syncState = _resolveTargetSyncState();
    final messenger = ScaffoldMessenger.of(context);
    final inversePrimary = Theme.of(context).colorScheme.inversePrimary;

    try {
      if (widget.isEditMode) {
        await writingRepo.extendWriting(
          writingId: widget.writingId!,
          bodyText: body,
          syncState: syncState,
          draftKey: _draftKey,
        );
      } else {
        await writingRepo.createWriting(
          authorId: _resolveAuthorId(),
          questionId: widget.questionId,
          bodyText: body,
          syncState: syncState,
          draftKey: _draftKey,
        );
      }

      _lastPersistedDraft = '';
      if (!mounted) return;

      // R3 records today's activity date and attempts the idempotent reflection
      // habit check-in hook after the save commits. Read back which active
      // reflection habits are checked in today so the confirmation only claims
      // a check-in when one actually exists (check-in failure keeps
      // `Saved privately`).
      List<String> checkedInReflectionHabitIds;
      try {
        checkedInReflectionHabitIds = await writingRepo
            .getActiveReflectionHabitIdsCheckedInToday();
      } catch (_) {
        checkedInReflectionHabitIds = const <String>[];
      }
      if (!mounted) return;

      messenger.hideCurrentSnackBar();
      if (checkedInReflectionHabitIds.isNotEmpty) {
        final habitIdsToUndo = List<String>.unmodifiable(
          checkedInReflectionHabitIds,
        );
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            content: Row(
              children: [
                const Expanded(child: Text('Reflection saved · Checked in')),
                TextButton(
                  onPressed: () {
                    messenger.hideCurrentSnackBar();
                    unawaited(
                      _undoReflectionCheckIns(
                        controller: checkInController,
                        messenger: messenger,
                        habitIds: habitIdsToUndo,
                      ),
                    );
                  },
                  style: TextButton.styleFrom(foregroundColor: inversePrimary),
                  child: const Text('Undo'),
                ),
              ],
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text('Saved privately'),
          ),
        );
      }
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.pulseWritings);
      }
    } on PulseException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveErrorMessage = e.code == PulseErrorCode.weeklyQuotaExceeded
            ? "You've used all 3 new writings this week. Extend an existing writing instead."
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveErrorMessage =
            'Your writing is still right here. Please try saving again.';
      });
    }
  }

  Future<void> _handleDelete() async {
    final existing = _existingWriting;
    if (!widget.isEditMode || existing == null || _isDeleting) return;

    final currentWeekKey = weekKeyStringForLocalDate(
      ref.read(localDateClockProvider).todayLocalDate(),
    );
    final isCurrentWeek = existing.metadata.weekKey == currentWeekKey;

    final confirmed = await showPulseDeleteConfirmationSheet(
      context: context,
      isCurrentWeek: isCurrentWeek,
    );
    if (!confirmed || !mounted) return;

    _draftDebounce?.cancel();
    setState(() {
      _isDeleting = true;
      _saveErrorMessage = null;
    });

    final writingRepo = ref.read(pulseWritingRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await writingRepo.deleteWriting(
        writingId: existing.metadata.id,
        syncState: _resolveTargetSyncState(),
        draftKey: _draftKey,
      );
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(
              isCurrentWeek
                  ? 'Writing deleted — slot refilled'
                  : 'Writing deleted',
            ),
          ),
        );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.pulseWritings);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _saveErrorMessage =
            "Couldn't delete this writing right now. Please try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final quotaAsync = ref.watch(pulseQuotaProvider);
    final quotaCanCreate = quotaAsync.asData?.value.canCreate ?? true;
    final blockedByQuota = !widget.isEditMode && !quotaCanCreate;

    final charCount = _bodyController.text.length;
    final isOverLimit = charCount > kPulseMaxBodyChars;
    final isEmpty = _bodyController.text.trim().isEmpty;
    final canSave =
        !_isInitializing &&
        !_isLocked &&
        !_isNotFound &&
        !_isSaving &&
        !_isDeleting &&
        !isEmpty &&
        !isOverLimit &&
        !blockedByQuota;

    final modeLabel = widget.isEditMode ? 'Edit writing' : 'New writing';
    final slotIndicator = widget.isEditMode
        ? 'Extending — 0 slots used'
        : 'Uses 1 of $kPulseWeeklyQuotaLimit weekly slots';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: _handleBack,
        ),
        title: Semantics(header: true, child: Text(modeLabel)),
        actions: [
          if (widget.isEditMode && !_isInitializing && !_isNotFound)
            TextButton.icon(
              onPressed: _isDeleting ? null : _handleDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.error,
              ),
              label: Text('Delete', style: TextStyle(color: colors.error)),
            ),
          SizedBox(width: spacing.xs),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _isInitializing
                ? const Center(child: CircularProgressIndicator())
                : _isNotFound
                ? Padding(
                    padding: EdgeInsets.all(spacing.lg),
                    child: SbInfoBanner(
                      neutral: true,
                      icon: Icons.search_off_rounded,
                      title: 'Writing not found',
                      message: 'This writing may have been deleted from this device.',
                      action: TextButton(
                        onPressed: () => context.go(AppRoutes.pulseWritings),
                        child: const Text('Back to My writings'),
                      ),
                    ),
                  )
                : _loadErrorMessage != null
                ? Padding(
                    padding: EdgeInsets.all(spacing.lg),
                    child: SbErrorBanner(
                      title: "Couldn't open writing",
                      message: _loadErrorMessage!,
                      onRetry: _loadInitialState,
                    ),
                  )
                : _isLocked
                ? Padding(
                    padding: EdgeInsets.all(spacing.lg),
                    child: SbInfoBanner(
                      neutral: true,
                      icon: Icons.lock_outline_rounded,
                      title: 'This writing is locked',
                      message:
                          'Your writings are encrypted. Enter your recovery code '
                          'or passphrase to unlock them on this device.',
                      action: FilledButton.icon(
                        onPressed: () => context.push(AppRoutes.pulseRecovery),
                        icon: const Icon(Icons.key_rounded, size: 18),
                        label: const Text('Unlock writings'),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            spacing.lg,
                            spacing.md,
                            spacing.lg,
                            spacing.lg,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const SbPrivacyBadge(),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: spacing.md,
                                      vertical: spacing.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(
                                        radii.pill,
                                      ),
                                      border: Border.all(
                                        color: colors.borderHairline,
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      slotIndicator,
                                      style: textTheme.labelMedium?.copyWith(
                                        color: colors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: AppTheme.tabularFigures,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (blockedByQuota) ...[
                                SizedBox(height: spacing.md),
                                SbInfoBanner(
                                  neutral: true,
                                  icon: Icons.info_outline_rounded,
                                  title: 'Weekly limit reached',
                                  message:
                                      "You've used all $kPulseWeeklyQuotaLimit new writings this week. "
                                      'Extend an existing writing instead — edits never use a slot.',
                                  action: TextButton(
                                    onPressed: () =>
                                        context.push(AppRoutes.pulseWritings),
                                    child: const Text(
                                      'Extend an existing writing',
                                    ),
                                  ),
                                ),
                              ],
                              if (_question != null) ...[
                                SizedBox(height: spacing.md),
                                SbSurfaceCard(
                                  backgroundColor: colors.surfaceSubtle,
                                  padding: EdgeInsets.all(spacing.lg),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _question!.prompt,
                                        style: textTheme.titleMedium,
                                      ),
                                      SizedBox(height: spacing.xs),
                                      Text(
                                        _topicLabel == null
                                            ? pulseFamilyLabel(
                                                _question!.family,
                                              )
                                            : '${pulseFamilyLabel(_question!.family)} · $_topicLabel',
                                        style: textTheme.labelMedium?.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (_saveErrorMessage != null) ...[
                                SizedBox(height: spacing.md),
                                SbErrorBanner(
                                  title: "Couldn't save right now",
                                  message: _saveErrorMessage!,
                                  onRetry: canSave ? _handleSave : null,
                                  retryLabel: 'Retry save',
                                ),
                              ],
                              SizedBox(height: spacing.md),
                              TextField(
                                controller: _bodyController,
                                focusNode: _bodyFocusNode,
                                maxLines: null,
                                minLines: 10,
                                keyboardType: TextInputType.multiline,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                style: textTheme.bodyMedium?.copyWith(
                                  height: 1.6,
                                  color: colors.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Write freely — take your time…',
                                  hintStyle: textTheme.bodyMedium?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  filled: true,
                                  fillColor: colors.surfaceCard,
                                  contentPadding: EdgeInsets.all(spacing.lg),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      radii.card,
                                    ),
                                    borderSide: BorderSide(
                                      color: colors.borderHairline,
                                      width: 1,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      radii.card,
                                    ),
                                    borderSide: BorderSide(
                                      color: colors.borderHairline,
                                      width: 1,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      radii.card,
                                    ),
                                    borderSide: BorderSide(
                                      color: colors.brandPrimary,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _EditorBottomUtilityBar(
                        charCount: charCount,
                        isOverLimit: isOverLimit,
                        draftStatus: _draftStatus,
                        isEditMode: widget.isEditMode,
                        isSaving: _isSaving,
                        canSave: canSave,
                        onSave: _handleSave,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Undoes today's reflection check-in(s) from the post-save snackbar without
/// touching the saved writing or its recorded activity date.
Future<void> _undoReflectionCheckIns({
  required CheckInController controller,
  required ScaffoldMessengerState messenger,
  required List<String> habitIds,
}) async {
  var failed = false;
  for (final habitId in habitIds) {
    try {
      await controller.undoCheckInToday(habitId: habitId);
    } catch (_) {
      failed = true;
    }
  }
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(
          failed ? 'Could not undo this check-in' : "Undid today's check-in",
        ),
      ),
    );
}

class _EditorBottomUtilityBar extends StatelessWidget {
  final int charCount;
  final bool isOverLimit;
  final _DraftSaveStatus draftStatus;
  final bool isEditMode;
  final bool isSaving;
  final bool canSave;
  final VoidCallback onSave;

  const _EditorBottomUtilityBar({
    required this.charCount,
    required this.isOverLimit,
    required this.draftStatus,
    required this.isEditMode,
    required this.isSaving,
    required this.canSave,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final draftText = switch (draftStatus) {
      _DraftSaveStatus.idle => '',
      _DraftSaveStatus.saving => 'Saving draft…',
      _DraftSaveStatus.saved => 'Draft autosaved',
      _DraftSaveStatus.error => 'Draft not saved',
    };

    final counterColor = isOverLimit
        ? colors.error
        : charCount >= kPulseMaxBodyChars - 500
        ? colors.warning
        : colors.textSecondary;

    final overflowCount = charCount - kPulseMaxBodyChars;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceCanvas,
        border: Border(top: BorderSide(color: colors.borderHairline, width: 1)),
      ),
      padding: EdgeInsets.fromLTRB(
        spacing.lg,
        spacing.md,
        spacing.lg,
        spacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isOverLimit) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                'Maximum ${formatPulseCount(kPulseMaxBodyChars)} characters — '
                'shorten by ${formatPulseCount(overflowCount)} to save.',
                style: textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ),
            SizedBox(height: spacing.xs),
          ],
          Wrap(
            spacing: spacing.md,
            runSpacing: spacing.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    label:
                        '${formatPulseCount(charCount)} of '
                        '${formatPulseCount(kPulseMaxBodyChars)} characters',
                    child: ExcludeSemantics(
                      child: Text(
                        '${formatPulseCount(charCount)} / '
                        '${formatPulseCount(kPulseMaxBodyChars)}',
                        style: textTheme.labelMedium?.copyWith(
                          color: counterColor,
                          fontFeatures: AppTheme.tabularFigures,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (draftText.isNotEmpty)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        draftText,
                        style: textTheme.labelSmall?.copyWith(
                          color: draftStatus == _DraftSaveStatus.error
                              ? colors.warning
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              FilledButton(
                onPressed: canSave ? onSave : null,
                child: Text(
                  isSaving
                      ? 'Saving…'
                      : isEditMode
                      ? 'Save changes'
                      : 'Save',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
