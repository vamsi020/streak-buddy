import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../application/pulse_providers.dart';
import 'widgets/pulse_formatters.dart';
import 'widgets/sb_heat_state_widgets.dart';
import 'widgets/sb_pulse_quota_card.dart';

/// Social Pulse Question Browser (`/pulse` and `/pulse/questions`).
///
/// Displays the bundled/cached question pool offline with family filter pills
/// (`All`, `Self-reflection`, `Societal`), active topic chips, the calm weekly
/// quota indicator (`0 / 3` .. `3 / 3 used this week`), a persistent
/// **`Free write`** CTA, and a clean disabled state at `3 / 3` pointing to
/// **"Extend an existing writing"** (`/pulse/writings`).
class PulseQuestionsScreen extends ConsumerStatefulWidget {
  const PulseQuestionsScreen({super.key});

  @override
  ConsumerState<PulseQuestionsScreen> createState() =>
      _PulseQuestionsScreenState();
}

class _PulseQuestionsScreenState extends ConsumerState<PulseQuestionsScreen> {
  PulseQuestionFamily? _selectedFamily;
  String? _selectedTopicId;

  @override
  void initState() {
    super.initState();
    // Kick off idempotent bundled catalog seeding immediately on mount so the
    // screen populates offline without waiting for network sync.
    Future.microtask(() async {
      if (!mounted) return;
      try {
        await ref.read(pulseCatalogRepositoryProvider).ensureBundledCatalogSeeded();
      } catch (_) {
        // Provider watch surfaces any persistent local DB/asset failure calmly.
      }
    });
  }

  void _clearFilters() {
    setState(() {
      _selectedFamily = null;
      _selectedTopicId = null;
    });
  }

  void _openFreeWrite() {
    context.push(AppRoutes.pulseWrite);
  }

  void _openQuestionWrite(String questionId) {
    final uri = Uri(
      path: AppRoutes.pulseWrite,
      queryParameters: {'questionId': questionId},
    );
    context.push(uri.toString());
  }

  void _openMyWritings() {
    context.push(AppRoutes.pulseWritings);
  }

  void _openHeatmap() {
    context.push(AppRoutes.pulseHeatmap);
  }

  void _openMethodology() {
    context.push(AppRoutes.pulseMethodology);
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;

    final topicsAsync = ref.watch(pulseTopicsProvider);
    final filter = PulseQuestionsFilter(
      family: _selectedFamily,
      topicId: _selectedTopicId,
    );
    final questionsAsync = ref.watch(pulseQuestionsProvider(filter));
    final quotaAsync = ref.watch(pulseQuotaProvider);

    final fallbackWeekKey = weekKeyStringForLocalDate(
      ref.read(localDateClockProvider).todayLocalDate(),
    );
    final quota = quotaAsync.asData?.value ??
        PulseQuotaSnapshot(
          weekKey: fallbackWeekKey,
          used: 0,
          limit: kPulseWeeklyQuotaLimit,
          remaining: kPulseWeeklyQuotaLimit,
          canCreate: true,
          canExtend: true,
          activeWritingIds: const <String>[],
        );
    final canCreate = quota.canCreate;

    final topicLabels = <String, String>{
      for (final topic in topicsAsync.asData?.value ?? const <PulseTopic>[])
        topic.id: topic.label,
    };

    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: const Text('Questions')),
        actions: [
          TextButton.icon(
            onPressed: _openMyWritings,
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('My writings'),
          ),
          SizedBox(width: spacing.xs),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth >= 840 ? 1040.0 : 680.0;
            final useTwoColumns = constraints.maxWidth >= 840;

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          spacing.lg,
                          spacing.md,
                          spacing.lg,
                          spacing.fabClearance,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SbPulseQuotaCard(
                              quota: quota,
                              onExtendPressed: _openMyWritings,
                            ),
                            SizedBox(height: spacing.lg),
                            SbPulseCollectiveEntryCard(
                              onHeatmap: _openHeatmap,
                              onMethodology: _openMethodology,
                            ),
                            SizedBox(height: spacing.lg),
                            Wrap(
                              spacing: spacing.sm,
                              runSpacing: spacing.sm,
                              children: [
                                ChoiceChip(
                                  label: const Text('All'),
                                  selected: _selectedFamily == null,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  onSelected: (_) {
                                    setState(() => _selectedFamily = null);
                                  },
                                ),
                                ChoiceChip(
                                  label: Text(
                                    pulseFamilyLabel(
                                      PulseQuestionFamily.selfReflection,
                                    ),
                                  ),
                                  selected:
                                      _selectedFamily ==
                                      PulseQuestionFamily.selfReflection,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  onSelected: (_) {
                                    setState(
                                      () => _selectedFamily =
                                          PulseQuestionFamily.selfReflection,
                                    );
                                  },
                                ),
                                ChoiceChip(
                                  label: Text(
                                    pulseFamilyLabel(
                                      PulseQuestionFamily.societal,
                                    ),
                                  ),
                                  selected:
                                      _selectedFamily ==
                                      PulseQuestionFamily.societal,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  onSelected: (_) {
                                    setState(
                                      () => _selectedFamily =
                                          PulseQuestionFamily.societal,
                                    );
                                  },
                                ),
                              ],
                            ),
                            topicsAsync.when(
                              loading: () => const SizedBox.shrink(),
                              error: (_, _) => const SizedBox.shrink(),
                              data: (topics) {
                                if (topics.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: EdgeInsets.only(top: spacing.md),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        FilterChip(
                                          label: const Text('All topics'),
                                          selected: _selectedTopicId == null,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.padded,
                                          onSelected: (_) {
                                            setState(
                                              () => _selectedTopicId = null,
                                            );
                                          },
                                        ),
                                        for (final topic in topics) ...[
                                          SizedBox(width: spacing.sm),
                                          FilterChip(
                                            label: Text(topic.label),
                                            selected:
                                                _selectedTopicId == topic.id,
                                            materialTapTargetSize:
                                                MaterialTapTargetSize.padded,
                                            onSelected: (selected) {
                                              setState(() {
                                                _selectedTopicId = selected
                                                    ? topic.id
                                                    : null;
                                              });
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            SizedBox(height: spacing.lg),
                            questionsAsync.when(
                              loading: () => _QuestionsSkeleton(
                                count: 4,
                                spacing: spacing.md,
                              ),
                              error: (_, _) => SbErrorBanner(
                                title: "Couldn't load questions",
                                message:
                                    'There was a problem reading the local '
                                    'question catalog. Please try again.',
                                onRetry: () {
                                  ref.invalidate(pulseTopicsProvider);
                                  ref.invalidate(
                                    pulseQuestionsProvider(filter),
                                  );
                                },
                              ),
                              data: (questions) {
                                if (questions.isEmpty) {
                                  return SbSurfaceCard(
                                    padding: EdgeInsets.all(spacing.xl),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.search_off_rounded,
                                          size: 28,
                                          color: colors.textSecondary,
                                        ),
                                        SizedBox(height: spacing.sm),
                                        Text(
                                          'No questions match this filter right now.',
                                          style: textTheme.titleMedium,
                                        ),
                                        SizedBox(height: spacing.md),
                                        Wrap(
                                          spacing: spacing.sm,
                                          runSpacing: spacing.sm,
                                          children: [
                                            OutlinedButton(
                                              onPressed: _clearFilters,
                                              child: const Text(
                                                'Clear filters',
                                              ),
                                            ),
                                            if (canCreate)
                                              FilledButton.tonal(
                                                onPressed: _openFreeWrite,
                                                child: const Text(
                                                  'Free write instead',
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                if (useTwoColumns) {
                                  return Wrap(
                                    spacing: spacing.md,
                                    runSpacing: spacing.md,
                                    children: [
                                      for (final question in questions)
                                        SizedBox(
                                          width: (maxWidth -
                                                  (spacing.lg * 2) -
                                                  spacing.md) /
                                              2,
                                          child: _QuestionPromptCard(
                                            question: question,
                                            topicLabel:
                                                question.defaultTopicId == null
                                                ? null
                                                : topicLabels[question
                                                      .defaultTopicId!],
                                            canCreate: canCreate,
                                            onTap: canCreate
                                                ? () => _openQuestionWrite(
                                                    question.id,
                                                  )
                                                : _openMyWritings,
                                          ),
                                        ),
                                    ],
                                  );
                                }

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < questions.length;
                                      i++
                                    ) ...[
                                      if (i > 0) SizedBox(height: spacing.md),
                                      _QuestionPromptCard(
                                        question: questions[i],
                                        topicLabel:
                                            questions[i].defaultTopicId == null
                                            ? null
                                            : topicLabels[questions[i]
                                                  .defaultTopicId!],
                                        canCreate: canCreate,
                                        onTap: canCreate
                                            ? () => _openQuestionWrite(
                                                questions[i].id,
                                              )
                                            : _openMyWritings,
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    _BottomFreeWriteBar(
                      canCreate: canCreate,
                      onFreeWrite: _openFreeWrite,
                      onExtendPressed: _openMyWritings,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _QuestionPromptCard extends StatelessWidget {
  final PulseQuestion question;
  final String? topicLabel;
  final bool canCreate;
  final VoidCallback onTap;

  const _QuestionPromptCard({
    required this.question,
    required this.topicLabel,
    required this.canCreate,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final family = pulseFamilyLabel(question.family);
    final meta = topicLabel == null || topicLabel!.isEmpty
        ? family
        : '$family · $topicLabel';

    final semanticHint = canCreate
        ? 'Tap to answer this prompt'
        : 'Weekly limit reached. Tap to extend an existing writing.';

    return Semantics(
      button: true,
      enabled: true,
      label: '${question.prompt}. $meta. $semanticHint',
      child: SbSurfaceCard(
        backgroundColor: canCreate ? colors.surfaceCard : colors.surfaceSubtle,
        borderColor: colors.borderHairline,
        onTap: onTap,
        padding: EdgeInsets.all(spacing.lg),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                question.prompt,
                style: textTheme.titleMedium?.copyWith(
                  color: canCreate ? colors.textPrimary : colors.textSecondary,
                ),
              ),
              SizedBox(height: spacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      meta,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                  Icon(
                    canCreate
                        ? Icons.arrow_forward_rounded
                        : Icons.lock_clock_outlined,
                    size: 18,
                    color: canCreate
                        ? colors.brandPrimary
                        : colors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomFreeWriteBar extends StatelessWidget {
  final bool canCreate;
  final VoidCallback onFreeWrite;
  final VoidCallback onExtendPressed;

  const _BottomFreeWriteBar({
    required this.canCreate,
    required this.onFreeWrite,
    required this.onExtendPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;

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
      child: Wrap(
        spacing: spacing.md,
        runSpacing: spacing.sm,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: canCreate ? onFreeWrite : null,
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Free write'),
          ),
          if (!canCreate)
            TextButton.icon(
              onPressed: onExtendPressed,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Extend an existing writing'),
            ),
        ],
      ),
    );
  }
}

class _QuestionsSkeleton extends StatelessWidget {
  final int count;
  final double spacing;

  const _QuestionsSkeleton({required this.count, required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(height: spacing),
          Container(
            height: 88,
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.card),
            ),
          ),
        ],
      ],
    );
  }
}
