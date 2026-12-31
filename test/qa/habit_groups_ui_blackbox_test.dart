import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_streak_engine.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/groups/application/group_controller.dart';
import 'package:streak_buddy/features/groups/application/group_providers.dart';
import 'package:streak_buddy/features/groups/presentation/group_forms.dart';
import 'package:streak_buddy/features/groups/presentation/group_overview_screen.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';

void main() {
  final habit = Habit(
    id: 'habit-private', title: 'Private morning walk', description: 'never share',
    iconKey: 'walk', colorKey: 'ocean', habitKind: HabitKind.standard,
    frequencyType: FrequencyType.daily, targetDaysPerWeek: 7,
    restDaysPerWeek: 0, initialShields: 2, shieldsRemaining: 2,
    createdAt: DateTime.utc(2026, 1, 1), updatedAt: DateTime.utc(2026, 1, 1),
    archivedAt: null, deletedAt: null,
  );
  final reflection = Habit(
    id: 'reflection-private', title: 'Private reflection', description: 'never share',
    iconKey: 'book', colorKey: 'ocean', habitKind: HabitKind.reflection,
    frequencyType: FrequencyType.weekly, targetDaysPerWeek: 1,
    restDaysPerWeek: 6, initialShields: 1, shieldsRemaining: 1,
    createdAt: DateTime.utc(2026, 1, 1), updatedAt: DateTime.utc(2026, 1, 1),
    archivedAt: null, deletedAt: null,
  );
  final group = HabitGroup(
    id: 'group-1', name: 'A calm crew', sharedHabitTitle: 'Move together',
    frequency: GroupFrequency.daily, weeklyTarget: 7,
    createdAtUtc: DateTime.utc(2026, 1, 1), updatedAtUtc: DateTime.utc(2026, 1, 1),
  );
  final members = [
    GroupMember(id: 'm2', groupId: group.id, userId: 'u2', displayHandle: 'Zebra',
      role: GroupRole.member, joinedAtUtc: DateTime.utc(2026, 1, 1),
      joinedDate: LocalDate(2026, 1, 1)),
    GroupMember(id: 'm1', groupId: group.id, userId: 'u1', displayHandle: 'Alpha',
      role: GroupRole.owner, joinedAtUtc: DateTime.utc(2026, 1, 1),
      joinedDate: LocalDate(2026, 1, 1)),
  ];
  final snapshot = GroupSnapshot(
    group: group, members: members,
    checkIns: const [],
    links: [GroupLink(groupId: group.id, userId: 'u1', habitId: habit.id,
      createdAtUtc: DateTime.utc(2026, 1, 1), updatedAtUtc: DateTime.utc(2026, 1, 1))],
    invites: [GroupInvite(code: 'ABCD2345', groupId: group.id, createdBy: 'u1',
      expiresAtUtc: DateTime.utc(2099, 1, 1), createdAtUtc: DateTime.utc(2026, 1, 1))],
  );
  final overview = GroupOverviewState(
    snapshot: snapshot,
    streak: GroupStreakEngine.evaluate(GroupStreakInput(
      group: group, members: members, checkIns: const [],
      todayLocalDate: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 11),
    )),
    activeMembers: members.map((member) => GroupMemberProgress(
      member: member, completedToday: false, completedThisWeek: 0,
    )).toList(),
    ownLink: snapshot.links.single, needsRelink: false,
    ownCompletedToday: false, ownCompletedThisWeek: 0, isOwner: true,
    activeInvite: snapshot.invites.single,
  );

  Widget app(Widget child, {Brightness theme = Brightness.light, double scale = 1, List overrides = const []}) =>
    ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        theme: theme == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 900),
            textScaler: TextScaler.linear(scale),
          ),
          child: child,
        ),
      ),
    );

  testWidgets('overview exposes no group check-in, rankings, chat or private habit data', (tester) async {
    await tester.pumpWidget(app(const GroupOverviewScreen(groupId: 'group-1'), overrides: [
      groupOverviewStateProvider.overrideWith((ref, id) => Stream.value(GroupControllerState(
        status: GroupControllerStatus.ready, groups: [overview], linkableHabitIds: {habit.id},
      ))),
      activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
    ]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(habit.title), findsOneWidget); // viewer's own link only
    expect(find.text(habit.description!), findsNothing);
    expect(find.textContaining('Check in group'), findsNothing);
    expect(find.textContaining('rank'), findsNothing);
    expect(find.textContaining('chat'), findsNothing);
    expect(find.textContaining('Pulse'), findsNothing);
    expect(find.textContaining('writing'), findsNothing);
    final handles = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList();
    expect(handles.indexOf('Alpha'), lessThan(handles.indexOf('Zebra')));
  });

  testWidgets('reflection habits are excluded from linkable picker', (tester) async {
    final selectable = linkableGroupHabits([habit, reflection], {habit.id, reflection.id});
    expect(selectable.map((item) => item.id), isNot(contains(reflection.id)));
    expect(selectable.map((item) => item.id), contains(habit.id));
  });

  testWidgets('join is one final form and no pre-join preview step exists', (tester) async {
    await tester.pumpWidget(app(const JoinGroupScreen(), overrides: [
      activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
      groupsStateProvider.overrideWith((ref) => Stream.value(GroupControllerState(
        status: GroupControllerStatus.ready, linkableHabitIds: {habit.id},
      ))),
    ]));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
    expect(find.text('Join group'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    expect(find.textContaining('group preview'), findsNothing);
  });

  testWidgets('2x scaling and 48dp controls stay unclipped in light and dark', (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(app(const GroupOverviewScreen(groupId: 'group-1'),
        theme: brightness, scale: 2,
        overrides: [
          groupOverviewStateProvider.overrideWith((ref, id) => Stream.value(GroupControllerState(
            status: GroupControllerStatus.ready, groups: [overview], linkableHabitIds: {habit.id},
          ))),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final screen = tester.getSize(find.byType(MaterialApp));
      for (final renderable in find.byWidgetPredicate(
        (widget) => widget is Text || widget is IconButton,
      ).evaluate()) {
        final box = tester.getRect(find.byWidget(renderable.widget));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(screen.width));
      }
      for (final button in find.byType(IconButton).evaluate().map((e) => e.widget as IconButton)) {
        final box = tester.getSize(find.byWidget(button));
        expect(box.width, greaterThanOrEqualTo(48));
        expect(box.height, greaterThanOrEqualTo(48));
      }
    }
  });
}
