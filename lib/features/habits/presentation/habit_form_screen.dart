import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/habit_validation.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../application/habit_providers.dart';
import '../data/habit_repository.dart';
import 'widgets/sb_habit_form_pickers.dart';
import 'widgets/sb_habit_type_selector.dart';

/// Create (`/habits/new`) and Edit (`/habits/:id/edit`) Habit screen.
///
/// Validates title, description, icon, semantic color, and frequency (`Daily`
/// or `Weekly` with derived rest-day allowance) via [HabitValidation] and
/// [HabitRepository]. In Edit mode, also reconciles streak/shield caches after
/// updates and provides Archive and confirmation-gated Delete actions.
class HabitFormScreen extends ConsumerStatefulWidget {
  /// When `null`, the screen operates in Create mode; otherwise Edit mode.
  final String? habitId;

  const HabitFormScreen({super.key, this.habitId});

  bool get isEditMode => habitId != null;

  @override
  ConsumerState<HabitFormScreen> createState() => _HabitFormScreenState();
}

class _HabitFormScreenState extends ConsumerState<HabitFormScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _titleFocusNode = FocusNode();
  final _descriptionFocusNode = FocusNode();

  String _iconKey = 'flame';
  String _colorKey = 'ember';
  HabitKind _habitKind = HabitKind.standard;
  FrequencyType _frequencyType = FrequencyType.daily;
  int _weeklyTargetDays = 4;

  // Snapshot of initial values for unsaved-changes detection.
  String _initialTitle = '';
  String _initialDescription = '';
  String _initialIconKey = 'flame';
  String _initialColorKey = 'ember';
  HabitKind _initialHabitKind = HabitKind.standard;
  FrequencyType _initialFrequencyType = FrequencyType.daily;
  int _initialWeeklyTargetDays = 4;
  bool _hydratedEditHabit = false;

  String? _titleError;
  String? _descriptionError;
  String? _generalError;
  bool _isSubmitting = false;
  bool _allowPopWithoutPrompt = false;

  @override
  void initState() {
    super.initState();
    _titleFocusNode.addListener(_onTitleFocusChanged);
    _descriptionFocusNode.addListener(_onDescriptionFocusChanged);
  }

  @override
  void dispose() {
    _titleFocusNode.removeListener(_onTitleFocusChanged);
    _descriptionFocusNode.removeListener(_onDescriptionFocusChanged);
    _titleController.dispose();
    _descriptionController.dispose();
    _titleFocusNode.dispose();
    _descriptionFocusNode.dispose();
    super.dispose();
  }

  bool get _isDirty {
    return _titleController.text != _initialTitle ||
        _descriptionController.text != _initialDescription ||
        _iconKey != _initialIconKey ||
        _colorKey != _initialColorKey ||
        _habitKind != _initialHabitKind ||
        _frequencyType != _initialFrequencyType ||
        (_frequencyType == FrequencyType.weekly &&
            _weeklyTargetDays != _initialWeeklyTargetDays);
  }

  void _hydrateFromHabit(Habit habit) {
    if (_hydratedEditHabit) return;
    _hydratedEditHabit = true;
    _titleController.text = habit.title;
    _descriptionController.text = habit.description ?? '';
    _iconKey = habit.iconKey;
    _colorKey = habit.colorKey;
    _habitKind = habit.habitKind;
    _frequencyType = habit.frequencyType;
    _weeklyTargetDays = habit.frequencyType == FrequencyType.weekly
        ? habit.targetDaysPerWeek
        : 4;

    _initialTitle = _titleController.text;
    _initialDescription = _descriptionController.text;
    _initialIconKey = _iconKey;
    _initialColorKey = _colorKey;
    _initialHabitKind = _habitKind;
    _initialFrequencyType = _frequencyType;
    _initialWeeklyTargetDays = _weeklyTargetDays;
  }

  void _onTitleFocusChanged() {
    if (!_titleFocusNode.hasFocus) {
      _validateTitleField();
    }
  }

  void _onDescriptionFocusChanged() {
    if (!_descriptionFocusNode.hasFocus) {
      _validateDescriptionField();
    }
  }

  bool _validateTitleField() {
    try {
      HabitValidation.validateTitle(_titleController.text);
      if (_titleError != null) {
        setState(() => _titleError = null);
      }
      return true;
    } on DomainValidationException catch (e) {
      setState(() => _titleError = e.message);
      return false;
    }
  }

  bool _validateDescriptionField() {
    try {
      HabitValidation.validateDescription(_descriptionController.text);
      if (_descriptionError != null) {
        setState(() => _descriptionError = null);
      }
      return true;
    } on DomainValidationException catch (e) {
      setState(() => _descriptionError = e.message);
      return false;
    }
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    final isTitleValid = _validateTitleField();
    final isDescriptionValid = _validateDescriptionField();
    if (!isTitleValid) {
      _titleFocusNode.requestFocus();
      return;
    }
    if (!isDescriptionValid) {
      _descriptionFocusNode.requestFocus();
      return;
    }

    setState(() {
      _isSubmitting = true;
      _generalError = null;
    });

    final targetDays = _frequencyType == FrequencyType.daily
        ? 7
        : _weeklyTargetDays;
    final repo = ref.read(habitRepositoryProvider);

    try {
      if (widget.isEditMode) {
        await repo.updateHabit(
          widget.habitId!,
          UpdateHabitInput(
            title: _titleController.text,
            description: _descriptionController.text,
            iconKey: _iconKey,
            colorKey: _colorKey,
            frequencyType: _frequencyType,
            targetDaysPerWeek: targetDays,
          ),
        );
        try {
          await ref.read(checkInControllerProvider).reconcileAllHabits();
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _generalError = 'Habit saved, but streak refresh failed. Tap Save Changes to retry.';
          });
          return;
        }
        if (!mounted) return;
        _exitWithMessage('Changes saved');
      } else {
        await repo.createHabit(
          CreateHabitInput(
            title: _titleController.text,
            description: _descriptionController.text,
            iconKey: _iconKey,
            colorKey: _colorKey,
            habitKind: _habitKind,
            frequencyType: _frequencyType,
            targetDaysPerWeek: targetDays,
          ),
        );
        if (!mounted) return;
        _exitWithMessage('Habit created');
      }
    } on DomainValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        if (e.field == 'title') {
          _titleError = e.message;
          _titleFocusNode.requestFocus();
        } else if (e.field == 'description') {
          _descriptionError = e.message;
          _descriptionFocusNode.requestFocus();
        } else {
          _generalError = e.message;
        }
      });
    } on HabitStateException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _generalError = e.message.isNotEmpty
            ? e.message
            : 'This habit is no longer available.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _generalError = 'Could not save habit. Please try again.';
      });
    }
  }

  Future<void> _handleArchive(Habit habit) async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _generalError = null;
    });

    // Capture the controller and root messenger before popping so the snackbar
    // Undo action survives disposal of this form screen's State.
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await controller.archiveHabit(habitId: habit.id);
      if (!mounted) return;
      _allowPopWithoutPrompt = true;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Habit archived'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                _undoArchive(
                  habit: habit,
                  controller: controller,
                  messenger: messenger,
                );
              },
            ),
          ),
        );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.today);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _generalError = 'Could not archive habit. Please try again.';
      });
    }
  }

  Future<void> _undoArchive({
    required Habit habit,
    required CheckInController controller,
    required ScaffoldMessengerState messenger,
  }) async {
    try {
      await controller.unarchiveHabit(habitId: habit.id);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text("Restored '${habit.title}'")));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not undo archive')));
    }
  }

  Future<void> _handleDelete(Habit habit) async {
    if (_isSubmitting) return;
    final colors = context.sbColors;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text("Delete '${habit.title}'?"),
        content: const Text(
          'This removes the habit from your active and archived lists. '
          'Past data is soft-deleted locally.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isSubmitting = true;
      _generalError = null;
    });

    try {
      await ref.read(habitRepositoryProvider).softDeleteHabit(habit.id);
      if (!mounted) return;
      _allowPopWithoutPrompt = true;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Habit deleted')));
      context.go(AppRoutes.today);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _generalError = 'Could not delete habit. Please try again.';
      });
    }
  }

  void _exitWithMessage(String message) {
    _allowPopWithoutPrompt = true;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.today);
    }
  }

  Future<void> _handlePopInvoked(bool didPop) async {
    if (didPop || _allowPopWithoutPrompt || !_isDirty || _isSubmitting) return;

    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text(
          'You have unsaved edits. Are you sure you want to leave?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    if (discard == true && mounted) {
      setState(() => _allowPopWithoutPrompt = true);
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.today);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditMode) {
      final habitAsync = ref.watch(habitByIdProvider(widget.habitId!));
      return habitAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Edit Habit')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Habit')),
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(context.sbSpacing.xl),
              child: SbErrorBanner(
                title: "Couldn't load habit",
                message: 'Please try again or return to Today.',
                onRetry: () =>
                    ref.invalidate(habitByIdProvider(widget.habitId!)),
              ),
            ),
          ),
        ),
        data: (habit) {
          if (habit == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Edit Habit')),
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(context.sbSpacing.xl),
                  child: SbErrorBanner(
                    title: 'Habit not found',
                    message: 'This habit may have been deleted.',
                    retryLabel: 'Back to Today',
                    onRetry: () => context.go(AppRoutes.today),
                  ),
                ),
              ),
            );
          }
          _hydrateFromHabit(habit);
          return _buildFormScaffold(context, editingHabit: habit);
        },
      );
    }

    return _buildFormScaffold(context, editingHabit: null);
  }

  Widget _buildFormScaffold(BuildContext context, {Habit? editingHabit}) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final titleLength = _titleController.text.length;
    final descriptionLength = _descriptionController.text.length;
    final canPopDirectly = _allowPopWithoutPrompt || !_isDirty || _isSubmitting;
    final persistedKind = editingHabit?.habitKind ?? _habitKind;
    final showPrivacyCard =
        !widget.isEditMode && _habitKind == HabitKind.reflection;
    final showGuidanceCard =
        widget.isEditMode && persistedKind == HabitKind.reflection;

    return PopScope(
      canPop: canPopDirectly,
      onPopInvokedWithResult: (didPop, _) {
        _handlePopInvoked(didPop);
      },
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            title: Text(widget.isEditMode ? 'Edit Habit' : 'New Habit'),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: spacing.xl,
                          vertical: spacing.lg,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_generalError != null) ...[
                              SbErrorBanner(
                                title: 'Unable to save habit',
                                message: _generalError!,
                              ),
                              SizedBox(height: spacing.lg),
                            ],
                            const _FormSectionLabel(label: 'HABIT TYPE'),
                            SizedBox(height: spacing.sm),
                            if (widget.isEditMode)
                              SbHabitTypeSelector.locked(
                                selectedKind: persistedKind,
                                habitIconKey: editingHabit?.iconKey,
                                habitColorKey: editingHabit?.colorKey,
                              )
                            else
                              SbHabitTypeSelector.create(
                                selectedKind: _habitKind,
                                onSelected: _isSubmitting
                                    ? null
                                    : (kind) =>
                                          setState(() => _habitKind = kind),
                              ),
                            if (showPrivacyCard) ...[
                              SizedBox(height: spacing.md),
                              const SbInfoBanner(
                                icon: Icons.lock_outline_rounded,
                                title: 'Private by design',
                                message:
                                    'Reflection writings are encrypted '
                                    'on-device. Only you can ever read them.',
                              ),
                            ],
                            if (showGuidanceCard) ...[
                              SizedBox(height: spacing.md),
                              const SbInfoBanner(
                                neutral: true,
                                icon: Icons.edit_rounded,
                                title: 'Check-ins happen when you write',
                                message:
                                    'Creating or extending a writing checks '
                                    'in today. Deleting a writing keeps the '
                                    'check-in.',
                              ),
                            ],
                            SizedBox(height: spacing.xl),
                            _FormSectionLabel(
                              label: 'HABIT TITLE',
                              counter:
                                  '$titleLength/${HabitValidation.maxTitleLength}',
                              isOverLimit:
                                  titleLength > HabitValidation.maxTitleLength,
                            ),
                            SizedBox(height: spacing.sm),
                            TextFormField(
                              controller: _titleController,
                              focusNode: _titleFocusNode,
                              autofocus: !widget.isEditMode,
                              enabled: !_isSubmitting,
                              textInputAction: TextInputAction.next,
                              textCapitalization: TextCapitalization.sentences,
                              onFieldSubmitted: (_) =>
                                  _descriptionFocusNode.requestFocus(),
                              onChanged: (_) {
                                setState(() {
                                  if (_titleError != null) {
                                    try {
                                      HabitValidation.validateTitle(
                                        _titleController.text,
                                      );
                                      _titleError = null;
                                    } on DomainValidationException {
                                      // Keep error visible until valid.
                                    }
                                  }
                                });
                              },
                              decoration: InputDecoration(
                                labelText: 'Title',
                                hintText: 'e.g. Morning Run',
                                errorText: _titleError,
                                counterText: '',
                              ),
                            ),
                            SizedBox(height: spacing.xl),
                            _FormSectionLabel(
                              label: 'DESCRIPTION (OPTIONAL)',
                              counter:
                                  '$descriptionLength/${HabitValidation.maxDescriptionLength}',
                              isOverLimit:
                                  descriptionLength >
                                  HabitValidation.maxDescriptionLength,
                            ),
                            SizedBox(height: spacing.sm),
                            TextFormField(
                              controller: _descriptionController,
                              focusNode: _descriptionFocusNode,
                              enabled: !_isSubmitting,
                              minLines: 2,
                              maxLines: 4,
                              textCapitalization: TextCapitalization.sentences,
                              onChanged: (_) {
                                setState(() {
                                  if (_descriptionError != null) {
                                    try {
                                      HabitValidation.validateDescription(
                                        _descriptionController.text,
                                      );
                                      _descriptionError = null;
                                    } on DomainValidationException {
                                      // Keep error visible until valid.
                                    }
                                  }
                                });
                              },
                              decoration: InputDecoration(
                                hintText: 'Add a short reminder or goal',
                                errorText: _descriptionError,
                                counterText: '',
                              ),
                            ),
                            SizedBox(height: spacing.xl),
                            const _FormSectionLabel(label: 'ICON'),
                            SizedBox(height: spacing.sm),
                            SbIconPickerGrid(
                              selectedIconKey: _iconKey,
                              accentColorKey: _colorKey,
                              onSelected: _isSubmitting
                                  ? null
                                  : (key) => setState(() => _iconKey = key),
                            ),
                            SizedBox(height: spacing.xl),
                            const _FormSectionLabel(label: 'ACCENT COLOR'),
                            SizedBox(height: spacing.sm),
                            SbColorPickerRow(
                              selectedColorKey: _colorKey,
                              onSelected: _isSubmitting
                                  ? null
                                  : (key) => setState(() => _colorKey = key),
                            ),
                            SizedBox(height: spacing.xl),
                            SbSurfaceCard(
                              padding: EdgeInsets.all(spacing.lg),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FormSectionLabel(label: 'FREQUENCY'),
                                  SizedBox(height: spacing.md),
                                  SizedBox(
                                    width: double.infinity,
                                    child: SegmentedButton<FrequencyType>(
                                      showSelectedIcon: false,
                                      segments: const [
                                        ButtonSegment<FrequencyType>(
                                          value: FrequencyType.daily,
                                          label: Text('Daily'),
                                        ),
                                        ButtonSegment<FrequencyType>(
                                          value: FrequencyType.weekly,
                                          label: Text('Weekly'),
                                        ),
                                      ],
                                      selected: <FrequencyType>{_frequencyType},
                                      onSelectionChanged: _isSubmitting
                                          ? null
                                          : (selection) {
                                              setState(() {
                                                _frequencyType =
                                                    selection.first;
                                              });
                                            },
                                    ),
                                  ),
                                  SizedBox(height: spacing.md),
                                  if (_frequencyType == FrequencyType.daily)
                                    const _DailyShieldHelperPill()
                                  else
                                    SbWeeklyTargetSelector(
                                      targetDaysPerWeek: _weeklyTargetDays,
                                      accentColorKey: _colorKey,
                                      onChanged: _isSubmitting
                                          ? null
                                          : (days) => setState(
                                              () => _weeklyTargetDays = days,
                                            ),
                                    ),
                                ],
                              ),
                            ),
                            if (editingHabit != null) ...[
                              SizedBox(height: spacing.xxl),
                              const Divider(height: 1),
                              SizedBox(height: spacing.xl),
                              Text(
                                'Manage Habit',
                                style: textTheme.titleMedium,
                              ),
                              SizedBox(height: spacing.sm),
                              Text(
                                'Hides from Today without deleting history.',
                                style: textTheme.bodySmall,
                              ),
                              SizedBox(height: spacing.md),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => _handleArchive(editingHabit),
                                  icon: const Icon(Icons.archive_outlined),
                                  label: const Text('Archive Habit'),
                                ),
                              ),
                              SizedBox(height: spacing.md),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => _handleDelete(editingHabit),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: colors.error,
                                  ),
                                  label: Text(
                                    'Delete Habit',
                                    style: TextStyle(color: colors.error),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: colors.error),
                                  ),
                                ),
                              ),
                            ],
                            SizedBox(height: spacing.xl),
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
                      child: SizedBox(
                        width: double.infinity,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 52),
                          child: FilledButton(
                            onPressed: _isSubmitting ? null : _handleSubmit,
                            child: _isSubmitting
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: colors.brandOnPrimary,
                                    ),
                                  )
                                : Text(
                                    widget.isEditMode
                                        ? 'Save Changes'
                                        : 'Create Habit',
                                  ),
                          ),
                        ),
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

class _FormSectionLabel extends StatelessWidget {
  final String label;
  final String? counter;
  final bool isOverLimit;

  const _FormSectionLabel({
    required this.label,
    this.counter,
    this.isOverLimit = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final labelStyle = AppTheme.codeMono(textTheme, color: colors.textSecondary)
        .copyWith(
          fontSize: textTheme.labelSmall?.fontSize,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        );

    if (counter == null) {
      return Text(label, style: labelStyle);
    }

    return Row(
      children: [
        Expanded(child: Text(label, style: labelStyle)),
        SizedBox(width: context.sbSpacing.sm),
        Text(
          counter!,
          style: labelStyle.copyWith(
            color: isOverLimit ? colors.error : colors.textSecondary,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    );
  }
}

class _DailyShieldHelperPill extends StatelessWidget {
  const _DailyShieldHelperPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final protected = colors.statusProtected;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        color: protected.container,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(
          color: protected.foreground.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield_rounded, size: 14, color: protected.foreground),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              'Every day (7 days/week) — starts with 1 streak shield.',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: protected.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
