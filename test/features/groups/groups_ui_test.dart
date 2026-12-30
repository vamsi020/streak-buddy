import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/core/theme/widgets/sb_primitives.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_streak_engine.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/groups/application/group_controller.dart';
import 'package:streak_buddy/features/groups/application/group_providers.dart';
import 'package:streak_buddy/features/groups/presentation/group_forms.dart';
import 'package:streak_buddy/features/groups/presentation/group_overview_screen.dart';
import 'package:streak_buddy/features/groups/presentation/groups_screen.dart';
import 'package:streak_buddy/features/groups/presentation/widgets/sb_group_widgets.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';

void main() {
  final habit = Habit(
    id: 'habit-1',
    title: 'Morning walk',
    description: null,
    iconKey: 'walk',
    colorKey: 'ocean',
    habitKind: HabitKind.standard,
    frequencyType: FrequencyType.daily,
    targetDaysPerWeek: 7,
    restDaysPerWeek: 0,
    initialShields: 1,
    shieldsRemaining: 1,
    createdAt: DateTime.utc(2026, 12, 1),
    updatedAt: DateTime.utc(2026, 12, 1),
    archivedAt: null,
    deletedAt: null,
  );
  final group = HabitGroup(
    id: 'group-1',
    name: 'Morning crew',
    sharedHabitTitle: 'Move together',
    frequency: GroupFrequency.daily,
    weeklyTarget: 7,
    createdAtUtc: DateTime.utc(2026, 12, 1),
    updatedAtUtc: DateTime.utc(2026, 12, 1),
  );
  final member = GroupMember(
    id: 'member-1',
    groupId: group.id,
    userId: 'user-1',
    displayHandle: 'Alpha-Falcon',
    role: GroupRole.owner,
    joinedAtUtc: DateTime.utc(2026, 12, 1),
    joinedDate: LocalDate(2026, 12, 1),
  );
  final overview = GroupOverviewState(
    snapshot: GroupSnapshot(
      group: group,
      members: [member],
      checkIns: const [],
      links: [
        GroupLink(
          groupId: group.id,
          userId: 'user-1',
          habitId: habit.id,
          createdAtUtc: DateTime.utc(2026, 12, 1),
          updatedAtUtc: DateTime.utc(2026, 12, 1),
        ),
      ],
      invites: [
        GroupInvite(
          code: 'K7M2P9QX',
          groupId: group.id,
          createdBy: 'user-1',
          expiresAtUtc: DateTime.utc(2099, 1, 1),
          createdAtUtc: DateTime.utc(2026, 12, 1),
        ),
      ],
    ),
    streak: GroupStreakSnapshot(
      currentStreakPeriods: 4,
      shieldsRemaining: 2,
      earningRunPeriods: 4,
      periods: [
        GroupPeriodResult(
          periodStart: LocalDate(2026, 12, 30),
          periodEnd: LocalDate(2026, 12, 30),
          status: GroupPeriodStatus.open,
          requiredMemberIds: ['member-1'],
          completedMemberIds: [],
        ),
      ],
    ),
    activeMembers: [
      GroupMemberProgress(
        member: member,
        completedToday: true,
        completedThisWeek: 3,
      ),
    ],
    ownLink: GroupLink(
      groupId: group.id,
      userId: 'user-1',
      habitId: habit.id,
      createdAtUtc: DateTime.utc(2026, 12, 1),
      updatedAtUtc: DateTime.utc(2026, 12, 1),
    ),
    needsRelink: false,
    ownCompletedToday: true,
    ownCompletedThisWeek: 3,
    isOwner: true,
    activeInvite: GroupInvite(
      code: 'K7M2P9QX',
      groupId: group.id,
      createdBy: 'user-1',
      expiresAtUtc: DateTime.utc(2099, 1, 1),
      createdAtUtc: DateTime.utc(2026, 12, 1),
    ),
  );

  GroupOverviewState overviewWithRelink() => GroupOverviewState(
    snapshot: overview.snapshot,
    streak: overview.streak,
    activeMembers: overview.activeMembers,
    ownLink: null,
    needsRelink: true,
    ownCompletedToday: false,
    ownCompletedThisWeek: 0,
    isOwner: false,
    activeInvite: null,
  );

  Widget themed(
    Widget child, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    List overrides = const [],
  }) {
    return ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.dark()
            : AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: child,
        ),
      ),
    );
  }

  testWidgets(
    'list renders populated, empty, cloud-off, offline and error states',
    (tester) async {
      const loading = GroupControllerState();
      final states = [
        GroupControllerState(
          status: GroupControllerStatus.ready,
          groups: [overview],
        ),
        const GroupControllerState(status: GroupControllerStatus.empty),
        const GroupControllerState(status: GroupControllerStatus.cloudOff),
        GroupControllerState(
          status: GroupControllerStatus.offline,
          groups: [overview],
          lastUpdated: DateTime.utc(2026, 12, 30, 12),
        ),
        const GroupControllerState(status: GroupControllerStatus.error),
      ];
      for (final state in states) {
        await tester.pumpWidget(themed(_GroupsStateHarness(state)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (state.status == GroupControllerStatus.ready) {
          expect(find.text('Morning crew'), findsOneWidget);
        }
        if (state.status == GroupControllerStatus.empty) {
          expect(find.text('No groups yet'), findsOneWidget);
        }
        if (state.status == GroupControllerStatus.cloudOff) {
          expect(find.text('Cloud sync is off'), findsOneWidget);
        }
        if (state.status == GroupControllerStatus.offline) {
          expect(
            find.textContaining('Offline · showing cached details'),
            findsOneWidget,
          );
        }
        if (state.status == GroupControllerStatus.error) {
          expect(find.text("Couldn't load your groups"), findsOneWidget);
        }
      }
      await tester.pumpWidget(themed(_GroupsStateHarness(loading)));
      expect(find.text('Loading your groups…'), findsOneWidget);
    },
  );

  for (final entry in <(GroupControllerState, String)>[
    (const GroupControllerState(status: GroupControllerStatus.ready), 'ready'),
    (const GroupControllerState(status: GroupControllerStatus.empty), 'empty'),
    (
      const GroupControllerState(status: GroupControllerStatus.cloudOff),
      'cloudOff',
    ),
    (
      GroupControllerState(
        status: GroupControllerStatus.offline,
        groups: [overview],
        lastUpdated: DateTime.utc(2026, 12, 30, 12),
      ),
      'offline',
    ),
    (const GroupControllerState(status: GroupControllerStatus.error), 'error'),
  ]) {
    final state = entry.$1.status == GroupControllerStatus.ready
        ? GroupControllerState(
            status: GroupControllerStatus.ready,
            groups: [overview],
          )
        : entry.$1;
    testWidgets('actual GroupsScreen renders ${entry.$2} and 3-tab nav', (
      tester,
    ) async {
      final controller = _StateController(state);
      await tester.pumpWidget(
        themed(
          const GroupsScreen(),
          overrides: [
            groupsControllerProvider.overrideWithValue(controller),
            groupsStateProvider.overrideWith((ref) => Stream.value(state)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SbBottomNav), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SbBottomNav),
          matching: find.byType(InkWell),
        ),
        findsNWidgets(3),
      );
      if (state.status == GroupControllerStatus.ready) {
        expect(find.text('Morning crew'), findsOneWidget);
      }
      if (state.status == GroupControllerStatus.empty) {
        expect(find.text('No groups yet'), findsOneWidget);
      }
      if (state.status == GroupControllerStatus.cloudOff) {
        expect(find.text('Cloud sync is off'), findsOneWidget);
      }
      if (state.status == GroupControllerStatus.offline) {
        expect(
          find.textContaining('Offline · showing cached details'),
          findsOneWidget,
        );
      }
      if (state.status == GroupControllerStatus.error) {
        expect(find.text("Couldn't load your groups"), findsOneWidget);
      }
    });
  }

  testWidgets('join is one form and final action invokes join exactly once', (
    tester,
  ) async {
    var calls = 0;
    final controller = _JoinTestController(onJoin: () => calls++);
    await tester.pumpWidget(
      themed(
        const JoinGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith(
            (ref) => Stream.value(
              const GroupControllerState(
                status: GroupControllerStatus.ready,
                linkableHabitIds: {'habit-1'},
              ),
            ),
          ),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Continue'), findsNothing);
    expect(find.text('Join group'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(SbInviteCodeField),
        matching: find.byType(TextField),
      ),
      'k7m2p9qx',
    );
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.tap(find.text('Join group'));
    await tester.pump();
    expect(calls, 1);
    expect(controller.joinCodes, ['K7M2P9QX']);
    expect(controller.refreshCalls, 0);
  });

  testWidgets('frozen join error copy is calm and leaves form intact', (
    tester,
  ) async {
    final controller = _JoinTestController(
      joinError: GroupException(GroupErrorCode.inviteExpired, 'expired'),
    );
    await tester.pumpWidget(
      themed(
        const JoinGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith(
            (ref) => Stream.value(
              const GroupControllerState(
                status: GroupControllerStatus.ready,
                linkableHabitIds: {'habit-1'},
              ),
            ),
          ),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'K7M2P9QX');
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.tap(find.text('Join group'));
    await tester.pumpAndSettle();
    expect(controller.joinCodes, ['K7M2P9QX']);
    expect(
      find.text(
        'This invite code has expired or was revoked. Ask the group owner for a new one.',
      ),
      findsOneWidget,
    );
    expect(find.text('Morning walk'), findsOneWidget);
    expect(find.text('K7M2P9QX'), findsOneWidget);
  });

  testWidgets('owner overview shows controls; no group check-in control', (
    tester,
  ) async {
    final controller = _StateController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [overview],
      ),
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('Copy code'), findsOneWidget);
    expect(find.text('Leave group'), findsNothing);
    expect(find.text('Check in'), findsNothing);
    expect(find.byTooltip('Leave group'), findsOneWidget);
    expect(find.text('Change habit'), findsOneWidget);
  });

  testWidgets('invite revoke and leave use safe confirmation sheets', (
    tester,
  ) async {
    final controller = _MutationController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [overview],
      ),
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Revoke').first);
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    expect(find.text('Revoke this invite code?'), findsOneWidget);
    expect(find.text('Keep code'), findsOneWidget);
    await tester.tap(find.text('Keep code'));
    await tester.pumpAndSettle();
    expect(controller.revokeCalls, 0);
    await tester.ensureVisible(find.text('Revoke').first);
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke code'));
    await tester.pumpAndSettle();
    expect(controller.revokeCalls, 1);

    await tester.ensureVisible(find.byTooltip('Leave group'));
    await tester.tap(find.byTooltip('Leave group'));
    await tester.pumpAndSettle();
    expect(find.text('Stay'), findsOneWidget);
    expect(
      find.textContaining(
        "You're the only member. This group will be removed for everyone.",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(controller.leaveCalls, 0);
  });

  testWidgets('relink sheet selects own habit and links once', (tester) async {
    final relink = GroupOverviewState(
      snapshot: overview.snapshot,
      streak: overview.streak,
      activeMembers: overview.activeMembers,
      ownLink: null,
      needsRelink: true,
      ownCompletedToday: false,
      ownCompletedThisWeek: 0,
      isOwner: false,
      activeInvite: null,
    );
    final controller = _MutationController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [relink],
        linkableHabitIds: {'habit-1'},
      ),
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose a habit'));
    await tester.tap(find.text('Choose a habit'));
    await tester.pumpAndSettle();
    expect(find.text('Save habit'), findsOneWidget);
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.tap(find.text('Save habit'));
    await tester.pumpAndSettle();
    expect(controller.linkCalls, 1);
  });

  testWidgets(
    'overview sorts handles alphabetically and relink replaces own card',
    (tester) async {
      final zed = member.copyFor(handle: 'Zulu', id: 'm2');
      final alpha = member.copyFor(handle: 'Alpha', id: 'm3');
      final relinkOverview = GroupOverviewState(
        snapshot: GroupSnapshot(
          group: group,
          members: [zed, alpha],
          checkIns: const [],
          links: const [],
        ),
        streak: overview.streak,
        activeMembers: [
          GroupMemberProgress(
            member: zed,
            completedToday: false,
            completedThisWeek: 0,
          ),
          GroupMemberProgress(
            member: alpha,
            completedToday: false,
            completedThisWeek: 0,
          ),
        ],
        ownLink: null,
        needsRelink: true,
        ownCompletedToday: false,
        ownCompletedThisWeek: 0,
        isOwner: false,
        activeInvite: null,
      );
      await tester.pumpWidget(
        themed(
          GroupOverviewScreen(groupId: group.id),
          overrides: [
            groupOverviewControllerProvider(group.id).overrideWithValue(
              _StateController(
                GroupControllerState(
                  status: GroupControllerStatus.ready,
                  groups: [relinkOverview],
                ),
              ),
            ),
            activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
          ],
        ),
      );
      await tester.pump();
      final alphaY = tester.getTopLeft(find.text('Alpha')).dy;
      final zuluY = tester.getTopLeft(find.text('Zulu')).dy;
      expect(alphaY, lessThan(zuluY));
      expect(find.text('Relink your habit'), findsOneWidget);
      expect(find.text('Choose a habit'), findsOneWidget);
    },
  );

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      '${brightness.name} 2x groups card remains unclipped with 48dp action',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          themed(const _GroupsScaleHarness(), brightness: brightness, scale: 2),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final button = tester.getSize(find.byType(FilledButton).first);
        expect(button.height, greaterThanOrEqualTo(48));
        expect(find.byType(SbBottomNav), findsOneWidget);
        final navItems = find.descendant(
          of: find.byType(SbBottomNav),
          matching: find.byType(InkWell),
        );
        expect(navItems, findsNWidgets(3));
      },
    );
  }

  test('only authoritative synced active standard habits are linkable', () {
    final reflection = Habit(
      id: 'reflection',
      title: 'Private reflection',
      description: null,
      iconKey: 'walk',
      colorKey: 'ocean',
      habitKind: HabitKind.reflection,
      frequencyType: FrequencyType.daily,
      targetDaysPerWeek: 7,
      restDaysPerWeek: 0,
      initialShields: 1,
      shieldsRemaining: 1,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      archivedAt: null,
      deletedAt: null,
    );
    expect(linkableGroupHabits([habit, reflection], {'habit-1'}), [habit]);
    expect(linkableGroupHabits([habit], const {}), isEmpty);
  });

  testWidgets(
    'invalid 7-character invite is inline, focused, and never calls RPC',
    (tester) async {
      final controller = _JoinTestController();
      await tester.pumpWidget(
        themed(
          const JoinGroupScreen(),
          overrides: [
            groupsControllerProvider.overrideWithValue(controller),
            groupsStateProvider.overrideWith(
              (ref) => Stream.value(
                const GroupControllerState(
                  status: GroupControllerStatus.ready,
                  linkableHabitIds: {'habit-1'},
                ),
              ),
            ),
            activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ABC2345');
      await tester.tap(find.text('Morning walk'));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(controller.joinCodes, isEmpty);
      expect(find.text('Enter the 8-character invite code.'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.decoration?.errorText, 'Enter the 8-character invite code.');
      expect(field.focusNode, isNotNull);
      expect(field.focusNode!.hasFocus, isTrue);
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel('Enter the 8-character invite code.'),
        findsOneWidget,
      );
      semantics.dispose();
    },
  );

  for (final status in [
    GroupControllerStatus.cloudOff,
    GroupControllerStatus.offline,
    GroupControllerStatus.error,
  ]) {
    testWidgets('degraded $status overview is cached read-only', (
      tester,
    ) async {
      final controller = _StateController(
        GroupControllerState(status: status, groups: [overview]),
      );
      await tester.pumpWidget(
        themed(
          GroupOverviewScreen(groupId: group.id),
          overrides: [
            groupOverviewControllerProvider(group.id)
                .overrideWithValue(controller),
            activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
          ],
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Morning crew'), findsOneWidget);
      expect(find.text('K7M2P9QX'), findsNothing);
      expect(find.text('Copy code'), findsNothing);
      expect(find.text('Revoke'), findsNothing);
      expect(find.text('Create new invite code'), findsNothing);
      expect(find.text('Change habit'), findsNothing);
      expect(find.text('Choose a habit'), findsNothing);
      expect(find.byTooltip('Leave group'), findsNothing);
    });
  }

  testWidgets(
    'member sees only handles/check-ins, never another habit metadata',
    (tester) async {
      final viewer = GroupMember(
        id: 'member-2',
        groupId: group.id,
        userId: 'user-2',
        displayHandle: 'Beta-Fox',
        role: GroupRole.member,
        joinedAtUtc: DateTime.utc(2026, 12, 2),
        joinedDate: LocalDate(2026, 12, 2),
      );
      final viewerLink = GroupLink(
        groupId: group.id,
        userId: viewer.userId,
        habitId: habit.id,
        createdAtUtc: DateTime.utc(2026, 12, 2),
        updatedAtUtc: DateTime.utc(2026, 12, 2),
      );
      final otherPrivateHabit = Habit(
        id: 'habit-private-owner',
        title: "Other Member's Secret Habit",
        description: 'Never render this metadata',
        iconKey: 'walk',
        colorKey: 'ocean',
        habitKind: HabitKind.standard,
        frequencyType: FrequencyType.daily,
        targetDaysPerWeek: 7,
        restDaysPerWeek: 0,
        initialShields: 1,
        shieldsRemaining: 1,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
        archivedAt: null,
        deletedAt: null,
      );
      final memberOverview = GroupOverviewState(
        snapshot: GroupSnapshot(
          group: group,
          members: [member, viewer],
          checkIns: const [],
          links: [viewerLink],
          invites: [overview.activeInvite!],
        ),
        streak: overview.streak,
        activeMembers: [
          overview.activeMembers.single,
          GroupMemberProgress(
            member: viewer,
            completedToday: false,
            completedThisWeek: 1,
          ),
        ],
        ownLink: viewerLink,
        needsRelink: false,
        ownCompletedToday: false,
        ownCompletedThisWeek: 1,
        isOwner: false,
        activeInvite: overview.activeInvite,
      );
      await tester.pumpWidget(
        themed(
          GroupOverviewScreen(groupId: group.id),
          overrides: [
            groupOverviewControllerProvider(group.id).overrideWithValue(
              _StateController(
                GroupControllerState(
                  status: GroupControllerStatus.ready,
                  groups: [memberOverview],
                ),
              ),
            ),
            activeHabitsProvider.overrideWith(
              (ref) => Stream.value([habit, otherPrivateHabit]),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(member.displayHandle), findsOneWidget);
      expect(find.text(viewer.displayHandle), findsOneWidget);
      expect(find.text('Checked in today'), findsOneWidget);
      expect(find.text('Morning walk'), findsOneWidget);
      expect(find.text('habit-1'), findsNothing);
      expect(find.text(otherPrivateHabit.id), findsNothing);
      expect(find.text('K7M2P9QX'), findsNothing);
      expect(find.text('Copy code'), findsNothing);
      expect(find.text('Change habit'), findsOneWidget);
      expect(find.text("Other Member's Secret Habit"), findsNothing);
    },
  );

  testWidgets(
    'mutation failure stays local, exact, retryable, content visible',
    (tester) async {
      final withoutInvite = GroupOverviewState(
        snapshot: overview.snapshot,
        streak: overview.streak,
        activeMembers: overview.activeMembers,
        ownLink: overview.ownLink,
        needsRelink: overview.needsRelink,
        ownCompletedToday: overview.ownCompletedToday,
        ownCompletedThisWeek: overview.ownCompletedThisWeek,
        isOwner: overview.isOwner,
        activeInvite: null,
      );
      final controller = _MutationController(
        GroupControllerState(
          status: GroupControllerStatus.ready,
          groups: [withoutInvite],
        ),
        createInviteError: GroupException(
          GroupErrorCode.notOwner,
          'stale owner role',
        ),
      );
      await tester.pumpWidget(
        themed(
          GroupOverviewScreen(groupId: group.id),
          overrides: [
            groupOverviewControllerProvider(group.id)
                .overrideWithValue(controller),
            activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
          ],
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Create new invite code'));
      await tester.tap(find.text('Create new invite code'));
      await tester.pumpAndSettle();
      expect(controller.createInviteCalls, 1);
      expect(find.text("Couldn't create invite code"), findsOneWidget);
      expect(
        find.text(
          "Couldn't complete this change. Check your cloud connection and try again.",
        ),
        findsNothing,
      );
      expect(find.text('Morning crew'), findsOneWidget);
      expect(
        find.text("You're no longer the owner of this group."),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Copy code'), findsNothing);
    },
  );

  testWidgets('transient mutation retry stays local and retries same action', (
    tester,
  ) async {
    final withoutInvite = GroupOverviewState(
      snapshot: overview.snapshot,
      streak: overview.streak,
      activeMembers: overview.activeMembers,
      ownLink: overview.ownLink,
      needsRelink: false,
      ownCompletedToday: true,
      ownCompletedThisWeek: 1,
      isOwner: true,
      activeInvite: null,
    );
    final controller = _MutationController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [withoutInvite],
      ),
      createInviteError: GroupException(
        'network_unavailable',
        'secret network detail',
      ),
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Create new invite code'));
    await tester.tap(find.text('Create new invite code'));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Morning crew'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(controller.createInviteCalls, 2);
    expect(find.textContaining('secret network detail'), findsNothing);
  });

  testWidgets(
    'duplicate taps call each overview mutation once while in flight',
    (tester) async {
      final gate = Completer<Map<String, Object?>>();
      final controller = _MutationController(
        GroupControllerState(
          status: GroupControllerStatus.ready,
          groups: [overview],
        ),
        mutationGate: gate,
      );
      await tester.pumpWidget(
        themed(
          GroupOverviewScreen(groupId: group.id),
          overrides: [
            groupOverviewControllerProvider(group.id)
                .overrideWithValue(controller),
            activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
          ],
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Revoke'));
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revoke code'));
      await tester.pump();
      await tester.tap(find.text('Revoke code'), warnIfMissed: false);
      await tester.pump();
      expect(controller.revokeCalls, 1);
      gate.complete(const {'ok': true});
      await tester.pumpAndSettle();
    },
  );

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      '${brightness.name} actual create/join/overview at 2x with max content and 8 members',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final members = List.generate(8, (index) {
          final copy = member.copyFor(
            handle: 'Member-${index + 1}-with-a-long-handle',
            id: 'member-${index + 1}',
          );
          return GroupMemberProgress(
            member: copy,
            completedToday: index.isEven,
            completedThisWeek: index,
          );
        });
        final maxGroup = HabitGroup(
          id: group.id,
          name: 'A' * 48,
          sharedHabitTitle: 'B' * 60,
          frequency: GroupFrequency.weekly,
          weeklyTarget: 6,
          createdAtUtc: group.createdAtUtc,
          updatedAtUtc: group.updatedAtUtc,
        );
        final maxOverview = GroupOverviewState(
          snapshot: GroupSnapshot(
            group: maxGroup,
            members: members.map((progress) => progress.member).toList(),
            checkIns: const [],
            links: [overview.ownLink!],
            invites: [overview.activeInvite!],
          ),
          streak: overview.streak,
          activeMembers: members,
          ownLink: overview.ownLink,
          needsRelink: false,
          ownCompletedToday: true,
          ownCompletedThisWeek: 6,
          isOwner: true,
          activeInvite: overview.activeInvite,
        );
        final controller = _StateController(
          GroupControllerState(
            status: GroupControllerStatus.ready,
            groups: [maxOverview],
            linkableHabitIds: {'habit-1'},
          ),
        );
        for (final child in [
          const CreateGroupScreen(),
          const JoinGroupScreen(),
          GroupOverviewScreen(groupId: group.id),
        ]) {
          await tester.pumpWidget(
            themed(
              child,
              brightness: brightness,
              scale: 2,
              overrides: [
                groupsControllerProvider.overrideWithValue(controller),
                groupsStateProvider.overrideWith(
                  (ref) => Stream.value(controller.state),
                ),
                groupOverviewControllerProvider(group.id)
                    .overrideWithValue(controller),
                activeHabitsProvider.overrideWith(
                  (ref) => Stream.value([habit]),
                ),
              ],
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          for (final button in find.byType(FilledButton).evaluate()) {
            final size = tester.getSize(find.byWidget(button.widget));
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }
        }
      },
    );
  }

  testWidgets('create rejects habit that becomes unsynced before submit', (
    tester,
  ) async {
    final stateNotifier = _MutableGroupStateStream(
      const GroupControllerState(
        status: GroupControllerStatus.ready,
        linkableHabitIds: {'habit-1'},
      ),
    );
    final habitsNotifier = _MutableHabitsStream([habit]);
    addTearDown(stateNotifier.close);
    addTearDown(habitsNotifier.close);
    final controller = _CreateTestController(Completer<Map<String, Object?>>());
    await tester.pumpWidget(
      themed(
        const CreateGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith((ref) => stateNotifier.stream),
          activeHabitsProvider.overrideWith((ref) => habitsNotifier.stream),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Morning crew');
    await tester.enterText(find.byType(TextField).at(1), 'Move together');
    await tester.ensureVisible(find.text('Morning walk'));
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    stateNotifier.setLinkableHabitIds(const {});
    await tester.tap(find.text('Create group'));
    await tester.pump();
    expect(controller.calls, 0);
    expect(
      find.text('Choose an active synced personal habit before continuing.'),
      findsOneWidget,
    );
  });

  testWidgets('join rejects habit archived before submit', (tester) async {
    final stateNotifier = _MutableGroupStateStream(
      const GroupControllerState(
        status: GroupControllerStatus.ready,
        linkableHabitIds: {'habit-1'},
      ),
    );
    final habitsNotifier = _MutableHabitsStream([habit]);
    addTearDown(stateNotifier.close);
    addTearDown(habitsNotifier.close);
    final controller = _JoinTestController();
    await tester.pumpWidget(
      themed(
        const JoinGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith((ref) => stateNotifier.stream),
          activeHabitsProvider.overrideWith((ref) => habitsNotifier.stream),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'K7M2P9QX');
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    habitsNotifier.setHabits(const []);
    await tester.tap(find.text('Join group'));
    await tester.pump();
    expect(controller.joinCodes, isEmpty);
    expect(
      find.text('Choose an active synced personal habit before continuing.'),
      findsOneWidget,
    );
  });

  testWidgets('relink reconciles selection when authority changes while open', (
    tester,
  ) async {
    final stateNotifier = _MutableGroupStateStream(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [overviewWithRelink()],
        linkableHabitIds: const {'habit-1'},
      ),
    );
    final habitsNotifier = _MutableHabitsStream([habit]);
    addTearDown(stateNotifier.close);
    addTearDown(habitsNotifier.close);
    final controller = _MutationController(stateNotifier.value);
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          groupOverviewStateProvider(group.id)
              .overrideWith((ref) => stateNotifier.stream),
          activeHabitsProvider.overrideWith((ref) => habitsNotifier.stream),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose a habit'));
    await tester.tap(find.text('Choose a habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    stateNotifier.setLinkableHabitIds(const {});
    await tester.pump();
    expect(
      tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save habit'),
      ),
      isA<FilledButton>().having(
        (button) => button.onPressed,
        'onPressed',
        isNull,
      ),
    );
    expect(controller.linkCalls, 0);
  });

  testWidgets('duplicate create calls once while the first is in flight', (
    tester,
  ) async {
    final gate = Completer<Map<String, Object?>>();
    final controller = _CreateTestController(gate);
    await tester.pumpWidget(
      themed(
        const CreateGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith(
            (ref) => Stream.value(
              const GroupControllerState(
                status: GroupControllerStatus.ready,
                linkableHabitIds: {'habit-1'},
              ),
            ),
          ),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Morning crew');
    await tester.enterText(find.byType(TextField).at(1), 'Move together');
    await tester.ensureVisible(find.text('Morning walk'));
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.ensureVisible(find.text('Create group'));
    await tester.tap(find.text('Create group'));
    await tester.pump();
    await tester.tap(find.text('Creating your group…'), warnIfMissed: false);
    await tester.pump();
    expect(controller.calls, 1);
    gate.complete(const {'group_id': 'group-1'});
    await tester.pumpAndSettle();
  });

  testWidgets('duplicate final joins call once while the first is in flight', (
    tester,
  ) async {
    final gate = Completer<Map<String, Object?>>();
    final controller = _JoinTestController(joinGate: gate);
    await tester.pumpWidget(
      themed(
        const JoinGroupScreen(),
        overrides: [
          groupsControllerProvider.overrideWithValue(controller),
          groupsStateProvider.overrideWith(
            (ref) => Stream.value(
              const GroupControllerState(
                status: GroupControllerStatus.ready,
                linkableHabitIds: {'habit-1'},
              ),
            ),
          ),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'K7M2P9QX');
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.tap(find.text('Join group'));
    await tester.pump();
    await tester.tap(find.text('Joining group…'), warnIfMissed: false);
    await tester.pump();
    expect(controller.joinCodes, ['K7M2P9QX']);
    gate.complete(const {'group_id': 'group-1'});
    await tester.pumpAndSettle();
  });

  testWidgets('duplicate relink save calls once while in flight', (
    tester,
  ) async {
    final gate = Completer<Map<String, Object?>>();
    final relink = GroupOverviewState(
      snapshot: overview.snapshot,
      streak: overview.streak,
      activeMembers: overview.activeMembers,
      ownLink: null,
      needsRelink: true,
      ownCompletedToday: false,
      ownCompletedThisWeek: 0,
      isOwner: false,
      activeInvite: null,
    );
    final controller = _MutationController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [relink],
        linkableHabitIds: {'habit-1'},
      ),
      mutationGate: gate,
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Choose a habit'));
    await tester.tap(find.text('Choose a habit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning walk'));
    await tester.pump();
    await tester.tap(find.text('Save habit'));
    await tester.pump();
    await tester.tap(find.text('Updating your habit…'), warnIfMissed: false);
    await tester.pump();
    expect(controller.linkCalls, 1);
    gate.complete(const {'ok': true});
    await tester.pumpAndSettle();
  });

  testWidgets('duplicate leave confirmation calls once while in flight', (
    tester,
  ) async {
    final gate = Completer<Map<String, Object?>>();
    final controller = _MutationController(
      GroupControllerState(
        status: GroupControllerStatus.ready,
        groups: [overview],
      ),
      mutationGate: gate,
    );
    await tester.pumpWidget(
      themed(
        GroupOverviewScreen(groupId: group.id),
        overrides: [
          groupOverviewControllerProvider(group.id)
              .overrideWithValue(controller),
          activeHabitsProvider.overrideWith((ref) => Stream.value([habit])),
        ],
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Leave group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave group').last);
    await tester.pump();
    await tester.tap(find.text('Leave group').last, warnIfMissed: false);
    await tester.pump();
    expect(controller.leaveCalls, 1);
    gate.complete(const {'ok': true});
    await tester.pumpAndSettle();
  });

  test('route constants and exact join copy mapping are frozen', () {
    expect(AppRoutes.groups, '/groups');
    expect(AppRoutes.group, '/groups/:id');
    expect(
      groupMutationErrorMessage(
        GroupException(GroupErrorCode.inviteNotFound, 'missing'),
        join: true,
      ),
      "We couldn't find that invite code. Check the 8 characters and try again.",
    );
    expect(
      groupMutationErrorMessage(
        GroupException(GroupErrorCode.groupFull, 'full'),
        join: true,
      ),
      'This group already has 8 members. Ask the owner if they can make room.',
    );
  });
}

class _GroupsStateHarness extends StatelessWidget {
  const _GroupsStateHarness(this.state);
  final GroupControllerState state;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        child: state.status == GroupControllerStatus.loading
            ? const Text('Loading your groups…')
            : _GroupsTestContent(state),
      ),
    ),
  );
}

class _GroupsTestContent extends StatelessWidget {
  const _GroupsTestContent(this.state);
  final GroupControllerState state;
  @override
  Widget build(BuildContext context) {
    if (state.status == GroupControllerStatus.error) {
      return const SbErrorBanner(
        title: "Couldn't load your groups",
        message: 'There was a problem reading your cached groups.',
      );
    }
    if (state.status == GroupControllerStatus.offline) {
      return Column(
        children: [
          SbCloudSyncRequiredBanner(
            isCloudOff: false,
            lastUpdated: state.lastUpdated,
          ),
          if (state.groups.isNotEmpty)
            SbGroupCard(group: state.groups.first, onTap: () {}),
        ],
      );
    }
    if (state.status == GroupControllerStatus.cloudOff) {
      return const SbCloudSyncRequiredBanner(
        isCloudOff: true,
        onTurnOnCloudSync: _noop,
      );
    }
    return state.groups.isEmpty
        ? const Text('No groups yet')
        : SbGroupCard(group: state.groups.first, onTap: () {});
  }

  static void _noop() {}
}

class _GroupsScaleHarness extends StatelessWidget {
  const _GroupsScaleHarness();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const Expanded(
          child: SingleChildScrollView(child: SbGroupPrivacyBanner()),
        ),
        FilledButton(onPressed: () {}, child: const Text('Create a group')),
      ],
    ),
    bottomNavigationBar: const SbBottomNav(currentIndex: 2),
  );
}

class _MutableGroupStateStream {
  _MutableGroupStateStream(this.value);

  final StreamController<GroupControllerState> controller =
      StreamController<GroupControllerState>.broadcast();
  GroupControllerState value;

  Stream<GroupControllerState> get stream async* {
    yield value;
    yield* controller.stream;
  }

  void setLinkableHabitIds(Set<String> ids) {
    value = value.copyWith(linkableHabitIds: ids);
    controller.add(value);
  }

  Future<void> close() => controller.close();
}

class _MutableHabitsStream {
  _MutableHabitsStream(this.value);

  final StreamController<List<Habit>> controller =
      StreamController<List<Habit>>.broadcast();
  List<Habit> value;

  Stream<List<Habit>> get stream async* {
    yield value;
    yield* controller.stream;
  }

  void setHabits(List<Habit> habits) {
    value = habits;
    controller.add(habits);
  }

  Future<void> close() => controller.close();
}

class _StateController implements GroupController {
  _StateController(this.fixed);
  final GroupControllerState fixed;
  @override
  GroupControllerState get state => fixed;
  @override
  Stream<GroupControllerState> get stream => Stream.value(fixed);
  @override
  Future<void> refresh() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutationController extends _StateController {
  _MutationController(super.fixed, {this.mutationGate, this.createInviteError});
  final Completer<Map<String, Object?>>? mutationGate;
  final GroupException? createInviteError;
  int createInviteCalls = 0;
  int revokeCalls = 0;
  int leaveCalls = 0;
  int linkCalls = 0;
  @override
  Future<Map<String, Object?>> createInvite(String groupId) async {
    createInviteCalls++;
    if (createInviteError != null) throw createInviteError!;
    return mutationGate?.future ?? Future.value(const {'ok': true});
  }

  @override
  Future<Map<String, Object?>> revokeInvite(String code) async {
    revokeCalls++;
    return mutationGate?.future ?? Future.value(const {'ok': true});
  }

  @override
  Future<Map<String, Object?>> leave(String groupId) async {
    leaveCalls++;
    return mutationGate?.future ?? Future.value(const {'ok': true});
  }

  @override
  Future<Map<String, Object?>> link({
    required String groupId,
    required String habitId,
  }) async {
    linkCalls++;
    return const {'ok': true};
  }
}

class _CreateTestController extends _StateController {
  _CreateTestController(this.gate)
    : super(const GroupControllerState(status: GroupControllerStatus.ready));
  final Completer<Map<String, Object?>> gate;
  int calls = 0;
  @override
  Future<Map<String, Object?>> create({
    required String name,
    required String title,
    required GroupFrequency frequency,
    required int target,
    required String habitId,
  }) async {
    calls++;
    return gate.future;
  }
}

class _JoinTestController implements GroupController {
  _JoinTestController({this.onJoin, this.joinError, this.joinGate});
  final VoidCallback? onJoin;
  final GroupException? joinError;
  final Completer<Map<String, Object?>>? joinGate;
  final List<String> joinCodes = [];
  int refreshCalls = 0;
  @override
  Future<Map<String, Object?>> join({
    required String code,
    required String habitId,
  }) async {
    joinCodes.add(code);
    onJoin?.call();
    if (joinError != null) throw joinError!;
    return joinGate?.future ?? Future.value({'group_id': 'group-1'});
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }

  @override
  Future<void> dispose() async {}
  @override
  Stream<GroupControllerState> get stream => const Stream.empty();
  @override
  GroupControllerState get state =>
      const GroupControllerState(status: GroupControllerStatus.ready);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

extension on GroupMember {
  GroupMember copyFor({required String handle, required String id}) =>
      GroupMember(
        id: id,
        groupId: groupId,
        userId: id,
        displayHandle: handle,
        role: GroupRole.member,
        joinedAtUtc: joinedAtUtc,
        joinedDate: joinedDate,
      );
}
