import 'pulse_models.dart';

/// Selects the deterministic Weekly Reset suggestion from the cached question
/// pool (Spec 006 / ADR 014-aware rule).
///
/// Only active questions (`active == true`) are eligible. Questions are ordered
/// by `sortOrder ASC, id ASC`, and the first question with **no** local
/// `pulse_writings` row (including soft-deleted writings) is returned.
///
/// Drafts live in `pulse_drafts` and never count as answered, so callers pass
/// [answeredQuestionIds] derived exclusively from `pulse_writings` rows.
/// Returns `null` when the pool has no active question or every active question
/// has been answered (the all-caught-up state).
PulseQuestion? firstUnreadQuestion({
  required Iterable<PulseQuestion> questions,
  required Set<String> answeredQuestionIds,
}) {
  PulseQuestion? best;
  for (final question in questions) {
    if (!question.active) continue;
    if (answeredQuestionIds.contains(question.id)) continue;
    if (best == null) {
      best = question;
      continue;
    }
    final orderDiff = question.sortOrder.compareTo(best.sortOrder);
    if (orderDiff < 0 ||
        (orderDiff == 0 && question.id.compareTo(best.id) < 0)) {
      best = question;
    }
  }
  return best;
}
