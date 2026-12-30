import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';

PulseQuestion _question({
  required String id,
  required int sortOrder,
  bool active = true,
}) {
  return PulseQuestion(
    id: id,
    prompt: 'Prompt $id',
    family: PulseQuestionFamily.selfReflection,
    defaultTopicId: 'habits-growth',
    active: active,
    sortOrder: sortOrder,
    version: 1,
    syncedAt: DateTime.utc(2026, 12, 30),
  );
}

void main() {
  group('firstUnreadQuestion (Weekly Reset selector)', () {
    test('chooses first active question by sortOrder ASC then id ASC', () {
      final questions = [
        _question(id: 'inactive-first', sortOrder: 0, active: false),
        _question(id: 'z-sort-2', sortOrder: 2),
        _question(id: 'b-sort-1', sortOrder: 1),
        _question(id: 'a-sort-1', sortOrder: 1),
      ];

      expect(
        firstUnreadQuestion(
          questions: questions,
          answeredQuestionIds: const <String>{},
        )?.id,
        'a-sort-1',
      );

      expect(
        firstUnreadQuestion(
          questions: questions,
          answeredQuestionIds: const <String>{'a-sort-1'},
        )?.id,
        'b-sort-1',
      );

      expect(
        firstUnreadQuestion(
          questions: questions,
          answeredQuestionIds: const <String>{'a-sort-1', 'b-sort-1'},
        )?.id,
        'z-sort-2',
      );
    });

    test(
      'returns null when all active questions are answered or none active',
      () {
        final questions = [
          _question(id: 'q-1', sortOrder: 1),
          _question(id: 'q-2', sortOrder: 2),
          _question(id: 'q-inactive', sortOrder: 0, active: false),
        ];

        expect(
          firstUnreadQuestion(
            questions: questions,
            answeredQuestionIds: const <String>{'q-1', 'q-2'},
          ),
          isNull,
        );
        expect(
          firstUnreadQuestion(
            questions: [
              _question(id: 'q-inactive', sortOrder: 1, active: false),
            ],
            answeredQuestionIds: const <String>{},
          ),
          isNull,
        );
        expect(
          firstUnreadQuestion(
            questions: const <PulseQuestion>[],
            answeredQuestionIds: const <String>{},
          ),
          isNull,
        );
      },
    );

    test('does not mutate the input question ordering', () {
      final questions = [
        _question(id: 'q-2', sortOrder: 2),
        _question(id: 'q-1', sortOrder: 1),
      ];
      final snapshotIds = questions.map((q) => q.id).toList();

      firstUnreadQuestion(
        questions: questions,
        answeredQuestionIds: const <String>{},
      );

      expect(questions.map((q) => q.id).toList(), snapshotIds);
    });
  });
}
