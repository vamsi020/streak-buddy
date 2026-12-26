import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/habit_validation.dart';

/// Result returned when the user saves from [showCheckInNoteBottomSheet].
///
/// A `null` return value from the sheet indicates dismissal/cancel; a non-null
/// [CheckInNoteSheetResult] with `note == null` indicates the user cleared the
/// note.
@immutable
final class CheckInNoteSheetResult {
  final String? note;

  const CheckInNoteSheetResult(this.note);
}

/// Opens a keyboard-safe modal bottom sheet for adding or editing today's
/// optional check-in note (max 280 characters).
Future<CheckInNoteSheetResult?> showCheckInNoteBottomSheet(
  BuildContext context, {
  required String habitTitle,
  String? initialNote,
}) {
  return showModalBottomSheet<CheckInNoteSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _CheckInNoteBottomSheet(
      habitTitle: habitTitle,
      initialNote: initialNote,
    ),
  );
}

class _CheckInNoteBottomSheet extends StatefulWidget {
  final String habitTitle;
  final String? initialNote;

  const _CheckInNoteBottomSheet({
    required this.habitTitle,
    this.initialNote,
  });

  @override
  State<_CheckInNoteBottomSheet> createState() =>
      _CheckInNoteBottomSheetState();
}

class _CheckInNoteBottomSheetState extends State<_CheckInNoteBottomSheet> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleSave() {
    try {
      final normalized = HabitValidation.validateNote(_controller.text);
      Navigator.of(context).pop(CheckInNoteSheetResult(normalized));
    } on DomainValidationException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final length = _controller.text.length;
    final isOverLimit = length > HabitValidation.maxNoteLength;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.xl,
        spacing.xl,
        spacing.xl,
        spacing.xl + viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Today\'s note',
              style: textTheme.titleLarge,
            ),
            SizedBox(height: spacing.xs),
            Text(
              widget.habitTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
            SizedBox(height: spacing.lg),
            TextFormField(
              controller: _controller,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                setState(() {
                  if (_errorText != null &&
                      _controller.text.trim().length <=
                          HabitValidation.maxNoteLength) {
                    _errorText = null;
                  }
                });
              },
              decoration: InputDecoration(
                labelText: 'Optional note',
                hintText: 'How did it go today?',
                errorText: _errorText,
                counterText: '',
              ),
            ),
            SizedBox(height: spacing.xs),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '$length/${HabitValidation.maxNoteLength}',
                style: textTheme.labelMedium?.copyWith(
                  color: isOverLimit ? colors.error : colors.textSecondary,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
            SizedBox(height: spacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                SizedBox(width: spacing.sm),
                FilledButton(
                  onPressed: _handleSave,
                  child: const Text('Save note'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
