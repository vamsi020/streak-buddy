import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/crypto/secure_key_store.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/core/theme/widgets/sb_primitives.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_habit_card.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_habit_type_selector.dart';
import 'package:streak_buddy/features/habits/presentation/habit_form_screen.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_reflection_habit_card.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_ritual_entry_pill.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_my_writings_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_questions_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/pulse_writing_editor_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/pulse_formatters.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:streak_buddy/features/pulse/presentation/ritual_home_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_ritual_widgets.dart';

import 'reflection_ritual_qa_support.dart';

int _idCounter = 0;

class _UiHarness {
  _UiHarness({
    LocalDate? today,
    String? catalogJson,
    ThemeMode themeMode = ThemeMode.light,
    List<Override> Function(_UiHarness h)? extraOverrides,
  }) : db = AppDatabase.forTesting(NativeDatabase.memory()),
       clock = FakeLocalDateClock(
         today: today ?? LocalDate(2026, 12, 30),
       ),
       secure = InMemorySecureKeyStore(),
       pulseKeyStore = InMemoryPulseKeyStore(),
       encryption = PulseEncryptionService(),
       catalogJson = catalogJson {
    catalogRepo = qaCatalogRepository(db, catalogJson: catalogJson);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localDateClockProvider.overrideWithValue(clock),
        secureKeyStoreProvider.overrideWithValue(secure),
        pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
        supabaseConfigProvider.overrideWithValue(
          const SupabaseConfig(url: '', anonKey: ''),
        ),
        supabaseClientProvider.overrideWithValue(null),
        pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
        if (extraOverrides != null) ...extraOverrides(this),
      ],
    );
    container.read(themeModeProvider.notifier).setThemeMode(themeMode);
  }

  final AppDatabase db;
  final FakeLocalDateClock clock;
  final InMemorySecureKeyStore secure;
  final InMemoryPulseKeyStore pulseKeyStore;
  final PulseEncryptionService encryption;
  final String? catalogJson;
  late final PulseCatalogRepository catalogRepo;
  late final ProviderContainer container;
  bool _acknowledged = false;

  HabitRepository get habitRepo => container.read(habitRepositoryProvider);
  CheckInController get checkInController =>
      container.read(checkInControllerProvider);
  PulseWritingRepository get pulseRepo =>
      container.read(pulseWritingRepositoryProvider);
  GoRouter get router => container.read(appRouterProvider);

  Future<void> ensureAcknowledged() async {
    if (_acknowledged) return;
    final service = container.read(identityServiceProvider);
    await service.ensureIdentity();
    await service.acknowledgeDeviceLossDisclosure();
    _acknowledged = true;
  }

  Future<Habit> createHabit({
    required String title,
    HabitKind kind = HabitKind.standard,
    FrequencyType frequency = FrequencyType.daily,
    int targetDays = 7,
  }) {
    return habitRepo.createHabit(
      CreateHabitInput(
        title: title,
        iconKey: kind.isReflection ? 'journal' : 'run',
        colorKey: kind.isReflection ? 'ocean' : 'ember',
        habitKind: kind,
        frequencyType: frequency,
        targetDaysPerWeek: targetDays,
      ),
    );
  }

  Future<void> insertCheckIn(String habitId, String isoDate, {String? note}) async {
    final nowIso = clock.nowUtc().toUtc().toIso8601String();
    await db
        .into(db.checkIns)
        .insert(
          CheckInsCompanion.insert(
            id: 'qa-ci-${_idCounter++}',
            habitId: habitId,
            localDate: isoDate,
            note: Value(note),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  Future<void> seedActivityDates(
    Iterable<String> isoDates, {
    String? syncedAt,
  }) async {
    for (final date in isoDates) {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(
              activityDate: date,
              syncedAt: Value(syncedAt),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<List<CheckInRow>> activeCheckIns(String habitId) async {
    return (db.select(db.checkIns)
          ..where((c) => c.habitId.equals(habitId) & c.deletedAt.isNull()))
        .get();
  }

  Future<List<ReflectionActivityDayRow>> activityRows() {
    return (db.select(
      db.reflectionActivityDays,
    )..orderBy([(t) => OrderingTerm.asc(t.activityDate)])).get();
  }

  Future<List<PulseWritingRow>> activeWritings() async {
    return (db.select(db.pulseWritings)
          ..where((w) => w.deletedAt.isNull()))
        .get();
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

_UiHarness _harness(
  WidgetTester tester, {
  LocalDate? today,
  String? catalogJson,
  ThemeMode themeMode = ThemeMode.light,
  List<Override> Function(_UiHarness h)? extraOverrides,
}) {
  final harness = _UiHarness(
    today: today,
    catalogJson: catalogJson,
    themeMode: themeMode,
    extraOverrides: extraOverrides,
  );
  addTearDown(() async {
    try {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    } catch (_) {
      // Ignore teardown pump failures after an assertion failure.
    }
    await harness.dispose();
  });
  return harness;
}

Future<void> _pumpApp(
  WidgetTester tester,
  _UiHarness h, {
  bool acknowledge = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (textScale != 1.0) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  if (acknowledge) {
    await h.ensureAcknowledged();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: const StreakBuddyApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _openRitual(WidgetTester tester) async {
  final pill = find.byTooltip(SbRitualEntryPill.semanticsLabel);
  expect(pill, findsOneWidget);
  await tester.tap(pill);
  await tester.pumpAndSettle();
  expect(find.text('Habits and reflections, tracked separately.'), findsOneWidget);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterWritingAndSave(
  WidgetTester tester,
  String text, {
  bool edit = false,
}) async {
  final field = find.byType(TextField);
  expect(field, findsOneWidget);
  await tester.enterText(field, text);
  await tester.pump();
  final saveLabel = edit ? 'Save changes' : 'Save';
  final save = find.widgetWithText(FilledButton, saveLabel);
  expect(save, findsOneWidget);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void _expectNoTextOverflow(WidgetTester tester, {Set<String>? criticalTexts}) {
  expect(tester.takeException(), isNull);
  final seen = <String>{};
  for (final element in find.byType(RichText).evaluate()) {
    final render = element.renderObject;
    if (render is! RenderParagraph || !render.attached) continue;
    final plain = render.text.toPlainText();
    if (criticalTexts != null && !criticalTexts.contains(plain)) continue;
    seen.add(plain);
    expect(
      render.didExceedMaxLines,
      isFalse,
      reason: 'Clipped/truncated text: "$plain" (${render.size})',
    );
    expect(
      render.debugHasOverflowShader,
      isFalse,
      reason: 'Overflow-clipped text: "$plain"',
    );
  }
  if (criticalTexts != null) {
    for (final text in criticalTexts) {
      expect(seen, contains(text), reason: 'expected rendered text "$text"');
    }
  }
}

List<String> _allSemanticsLabels(WidgetTester tester) {
  final root = tester.binding.renderViews.first.owner?.semanticsOwner
      ?.rootSemanticsNode;
  final labels = <String>[];
  if (root == null) return labels;
  void visit(SemanticsNode node) {
    if (node.label.isNotEmpty) labels.add(node.label);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return labels;
}

List<String> _allTextStrings(WidgetTester tester) {
  return [
    for (final element in find.byType(Text).evaluate())
      (element.widget as Text).data ?? '',
  ];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('Disclosure guard and route entry', () {
    testWidgets('unacknowledged disclosure redirects /ritual and other routes',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h, acknowledge: false);

      expect(find.text('Start Tracking Offline'), findsOneWidget);

      for (final location in <String>[
        '/ritual',
        '/habits/new',
        '/pulse/write',
      ]) {
        h.router.go(location);
        await tester.pumpAndSettle();
        expect(find.text('Start Tracking Offline'), findsOneWidget,
            reason: 'route $location must stay behind disclosure guard');
        expect(find.text('Weekly reset'), findsNothing);
        expect(find.text('New Habit'), findsNothing);
        expect(find.text('New writing'), findsNothing);
      }
    });

    testWidgets(
        'Ritual reachable from Today pill, back returns to Today, and bottom nav remains 3 tabs',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h);

      expect(find.byType(SbBottomNav), findsOneWidget);
      final navLabels = find.descendant(
        of: find.byType(SbBottomNav),
        matching: find.byType(Text),
      );
      expect(
        navLabels.evaluate().map((e) => (e.widget as Text).data).toList(),
        ['Today', 'Badges', 'Profile'],
      );

      final pillFinder = find.byTooltip(SbRitualEntryPill.semanticsLabel);
      final pillSize = tester.getSize(pillFinder);
      expect(pillSize.width, greaterThanOrEqualTo(48));
      expect(pillSize.height, greaterThanOrEqualTo(48));

      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      expect(find.text('Ritual'), findsOneWidget);
      expect(
        find.text('Habits and reflections, tracked separately.'),
        findsOneWidget,
      );
      expect(find.byType(SbBottomNav), findsNothing);
      expect(find.text('Habits'), findsOneWidget);
      expect(find.text('Reflections'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SbBottomNav), findsOneWidget);
      expect(find.text('Habits'), findsNothing);
    });
  });

  group('Today reflection habit check-in via Pulse editor', () {
    testWidgets(
        'pen opens editor without recording; save records check-in/activity with combined confirmation and Undo keeps writing/activity',
        (tester) async {
      final h = _harness(tester);
      final habit = await h.createHabit(
        title: 'Morning Pages',
        kind: HabitKind.reflection,
      );
      await _pumpApp(tester, h);

      expect(find.byType(SbReflectionHabitCard), findsOneWidget);
      expect(find.text('Reflection · Write to check in'), findsOneWidget);
      final pen = find.byTooltip('Write a reflection to check in Morning Pages');
      expect(pen, findsOneWidget);
      final penSize = tester.getSize(find.byType(SbCheckInButton));
      expect(penSize.width, greaterThanOrEqualTo(48));
      expect(penSize.height, greaterThanOrEqualTo(48));
      expect(await h.activityRows(), isEmpty);
      expect(await h.activeCheckIns(habit.id), isEmpty);

      await tester.tap(pen);
      await tester.pumpAndSettle();
      expect(find.text('New writing'), findsOneWidget);
      expect(find.text('Only you can ever read this'), findsWidgets);
      expect(await h.activityRows(), isEmpty);
      expect(await h.activeCheckIns(habit.id), isEmpty);

      await _enterWritingAndSave(tester, 'A calm private reflection');

      expect(find.text('New writing'), findsNothing);
      expect(find.text('Reflection · Checked in today'), findsOneWidget);
      expect(find.text('Reflection saved · Checked in'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(find.byTooltip("Undo today's check-in for Morning Pages"),
          findsOneWidget);
      expect(await h.activityRows(), hasLength(1));
      expect((await h.activeCheckIns(habit.id)), hasLength(1));
      expect(await h.activeWritings(), hasLength(1));

      final undoButton = find.widgetWithText(TextButton, 'Undo');
      expect(tester.getSize(undoButton).height, greaterThanOrEqualTo(48));
      final confirmationSemantics = tester.ensureSemantics();
      await tester.pump();
      final snackNode = tester.getSemantics(
        find.text('Reflection saved · Checked in'),
      );
      expect(snackNode.flagsCollection.isLiveRegion, isTrue);
      confirmationSemantics.dispose();

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Reflection · Write to check in'), findsOneWidget);
      expect(await h.activeCheckIns(habit.id), isEmpty);
      expect(await h.activityRows(), hasLength(1),
          reason: 'undo must keep reflection activity date');
      expect(await h.activeWritings(), hasLength(1),
          reason: 'undo must keep the saved writing');

      // Checked control later undoes today's check-in only as any check-in.
      await h.checkInController.checkInToday(habitId: habit.id);
      await tester.pumpAndSettle();
      final checked = find.byTooltip(
        "Undo today's check-in for Morning Pages",
      );
      expect(checked, findsOneWidget);
      await tester.tap(checked);
      await tester.pumpAndSettle();
      expect(find.text("Undid today's check-in"), findsOneWidget);
      expect(await h.activeCheckIns(habit.id), isEmpty);
      expect(await h.activityRows(), hasLength(1));
      expect(await h.activeWritings(), hasLength(1));
    });

    testWidgets(
        'archived-only reflection habit is skipped and confirmation stays Saved privately',
        (tester) async {
      final h = _harness(tester);
      final archived = await h.createHabit(
        title: 'Archived Reflection',
        kind: HabitKind.reflection,
      );
      await h.checkInController.archiveHabit(habitId: archived.id);
      final standard = await h.createHabit(title: 'Standard Habit');
      await _pumpApp(tester, h);

      expect(find.byType(SbReflectionHabitCard), findsNothing);
      expect(find.text('Archived Reflection'), findsNothing);

      unawaited(h.router.push('/pulse/write'));
      await tester.pumpAndSettle();
      expect(find.text('New writing'), findsOneWidget);
      await _enterWritingAndSave(tester, 'Private writing without active habit');

      expect(find.text('Saved privately'), findsOneWidget);
      expect(find.text('Reflection saved · Checked in'), findsNothing);
      expect(find.text('Undo'), findsNothing);
      expect(await h.activityRows(), hasLength(1));
      expect(await h.activeCheckIns(archived.id), isEmpty);
      expect(await h.activeCheckIns(standard.id), isEmpty);
      expect(await h.activeWritings(), hasLength(1));
    });

    testWidgets(
        'check-in hook failure still saves writing/date and shows Saved privately',
        (tester) async {
      final h = _harness(
        tester,
        extraOverrides: (h) => [
          pulseWritingRepositoryProvider.overrideWithValue(
            PulseWritingRepository(
              database: h.db,
              keyStore: h.pulseKeyStore,
              encryptionService: h.encryption,
              clock: h.clock,
              checkInReflectionHabit: (_) async {
                throw StateError('simulated check-in failure');
              },
            ),
          ),
        ],
      );
      final habit = await h.createHabit(
        title: 'Reflective Habit',
        kind: HabitKind.reflection,
      );
      await _pumpApp(tester, h);

      await tester.tap(
        find.byTooltip('Write a reflection to check in Reflective Habit'),
      );
      await tester.pumpAndSettle();
      await _enterWritingAndSave(tester, 'Writing survives hook failure');

      expect(find.text('Saved privately'), findsOneWidget);
      expect(find.text('Reflection saved · Checked in'), findsNothing);
      expect(find.text('Reflection · Write to check in'), findsOneWidget);
      expect(await h.activityRows(), hasLength(1));
      expect(await h.activeCheckIns(habit.id), isEmpty);
      expect(await h.activeWritings(), hasLength(1));
    });

    testWidgets('standard habit keeps direct one-tap check-in (no editor)',
        (tester) async {
      final h = _harness(tester);
      final standard = await h.createHabit(title: 'Morning Run');
      await _pumpApp(tester, h);

      expect(find.byType(SbReflectionHabitCard), findsNothing);
      final checkIn = find.byTooltip('Check in Morning Run for today');
      expect(checkIn, findsOneWidget);
      await tester.tap(checkIn);
      await tester.pumpAndSettle();

      expect(find.text('New writing'), findsNothing);
      expect(await h.activeCheckIns(standard.id), hasLength(1));
      expect(find.textContaining('Checked in: Morning Run'), findsOneWidget);
      expect(
        find.byTooltip("Undo today's check-in for Morning Run"),
        findsOneWidget,
      );
    });
  });

  group('Habit form type selector and locked edit', () {
    testWidgets(
        'create mode explains Standard/Reflection, defaults Standard, shows privacy card only for Reflection, and persists kind',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h);

      await tester.tap(find.text('New Habit'));
      await tester.pumpAndSettle();
      expect(find.text('New Habit'), findsOneWidget);
      expect(find.text('HABIT TYPE'), findsOneWidget);
      expect(find.text('Standard'), findsOneWidget);
      expect(find.text('Reflection'), findsOneWidget);
      expect(find.text('One-tap check-in on Today.'), findsOneWidget);
      expect(
        find.text(
          'Check-ins open the private Pulse editor. Completing a writing '
          'checks in today.',
        ),
        findsOneWidget,
      );
      expect(
        find.text("Habit type can't be changed after creation."),
        findsOneWidget,
      );
      expect(find.text('Private by design'), findsNothing);
      // HABIT TYPE section is before the Title field.
      expect(
        tester.getTopLeft(find.text('HABIT TYPE')).dy,
        lessThan(tester.getTopLeft(find.text('Title')).dy),
      );
      // Default selected Standard is indicated by a check/radio, not color.
      expect(
        find.descendant(
          of: find.byType(SbHabitTypeSelector),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      final formSemantics = tester.ensureSemantics();
      await tester.pump();
      final standardOption = find.bySemanticsLabel(
        'Standard habit type. One-tap check-in on Today.',
      );
      final reflectionOption = find.bySemanticsLabel(
        'Reflection habit type. Check-ins open the private Pulse editor. '
        'Completing a writing checks in today.',
      );
      expect(standardOption, findsOneWidget);
      expect(reflectionOption, findsOneWidget);
      expect(
        tester.getSemantics(standardOption).flagsCollection.isSelected.toBoolOrNull() == true,
        isTrue,
      );
      expect(
        tester.getSemantics(reflectionOption).flagsCollection.isSelected.toBoolOrNull() == true,
        isFalse,
      );

      await tester.tap(find.text('Reflection'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(standardOption).flagsCollection.isSelected.toBoolOrNull() == true,
        isFalse,
      );
      expect(
        tester.getSemantics(reflectionOption).flagsCollection.isSelected.toBoolOrNull() == true,
        isTrue,
      );
      formSemantics.dispose();
      expect(find.text('Private by design'), findsOneWidget);
      expect(
        find.text(
          'Reflection writings are encrypted on-device. Only you can ever '
          'read them.',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SbHabitTypeSelector),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField).first, 'Daily Journal');
      await tester.tap(find.text('Create Habit'));
      await tester.pumpAndSettle();

      expect(find.text('Habit created'), findsOneWidget);
      final rows = await h.db.select(h.db.habits).get();
      expect(rows, hasLength(1));
      expect(rows.single.title, 'Daily Journal');
      expect(rows.single.habitKind, 'reflection');
      expect(find.byType(SbReflectionHabitCard), findsOneWidget);
    });

    testWidgets('create mode default Standard persists standard with no privacy card',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h);

      await tester.tap(find.text('New Habit'));
      await tester.pumpAndSettle();
      expect(find.text('Private by design'), findsNothing);
      await tester.enterText(find.byType(TextFormField).first, 'Morning Run');
      await tester.tap(find.text('Create Habit'));
      await tester.pumpAndSettle();

      final rows = await h.db.select(h.db.habits).get();
      expect(rows.single.habitKind, 'standard');
      expect(find.text('Habit created'), findsOneWidget);
      expect(find.byType(SbReflectionHabitCard), findsNothing);
      expect(find.byTooltip('Check in Morning Run for today'), findsOneWidget);
    });

    testWidgets(
        'edit reflection shows locked read-only card, guidance card, and save preserves kind',
        (tester) async {
      final h = _harness(tester);
      final habit = await h.createHabit(
        title: 'Night Reflection',
        kind: HabitKind.reflection,
      );
      await _pumpApp(tester, h);

      // Card body opens habit detail, not editor.
      await tester.tap(find.text('Night Reflection'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit habit'), findsOneWidget);
      expect(find.text('New writing'), findsNothing);
      await tester.tap(find.byTooltip('Edit habit'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Habit'), findsOneWidget);
      final selector = tester.widget<SbHabitTypeSelector>(
        find.byType(SbHabitTypeSelector),
      );
      expect(selector.locked, isTrue);
      expect(find.text('Reflection'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(
        find.text("Habit type can't be changed after creation."),
        findsOneWidget,
      );
      expect(find.text('Standard'), findsNothing);
      expect(
        find.text(
          'Check-ins open the private Pulse editor. Completing a writing '
          'checks in today.',
        ),
        findsOneWidget,
      );
      expect(find.text('Private by design'), findsNothing);
      expect(find.text('Check-ins happen when you write'), findsOneWidget);
      expect(
        find.text(
          'Creating or extending a writing checks in today. Deleting a '
          'writing keeps the check-in.',
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextFormField).first,
        'Renamed Reflection',
      );
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Changes saved'), findsOneWidget);
      final updated = await (h.db.select(
        h.db.habits,
      )..where((row) => row.id.equals(habit.id))).getSingle();
      expect(updated.title, 'Renamed Reflection');
      expect(updated.habitKind, 'reflection');
      final outbox = await (h.db.select(h.db.syncOutbox)
            ..where(
              (o) =>
                  o.entityType.equals('habit') & o.entityId.equals(habit.id),
            )
            ..orderBy([(o) => OrderingTerm.desc(o.createdAt)]))
          .get();
      expect(
        (jsonDecode(outbox.first.payloadJson) as Map<String, Object?>)['habit_kind'],
        'reflection',
      );
    });

    testWidgets('edit standard shows locked Standard with no guidance card',
        (tester) async {
      final h = _harness(tester);
      final habit = await h.createHabit(title: 'Standard Edit');
      await _pumpApp(tester, h);
      unawaited(h.router.push('/habits/${habit.id}/edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Habit'), findsOneWidget);
      expect(find.text('Standard'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.text('Reflection'), findsNothing);
      expect(find.text('Check-ins happen when you write'), findsNothing);
      expect(find.text('Private by design'), findsNothing);
    });

    testWidgets('create validation and dirty discard dialog preserved',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h);
      await tester.tap(find.text('New Habit'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Habit'));
      await tester.pumpAndSettle();
      expect(find.text('Habit title is required.'), findsOneWidget);
      expect(await h.db.select(h.db.habits).get(), isEmpty);
      expect(find.text('Habit created'), findsNothing);

      await tester.enterText(find.byType(TextFormField).first, 'Draft Habit');
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('New Habit'), findsOneWidget);
      expect(await h.db.select(h.db.habits).get(), isEmpty);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(await h.db.select(h.db.habits).get(), isEmpty);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });
  });

  group('Unified Ritual Home — sections, counters, rows, empty state', () {
    testWidgets(
        'Habits and Reflections are distinct with separate counters, rows, no composite score or check-in controls',
        (tester) async {
      final h = _harness(tester);
      final run = await h.createHabit(title: 'Run');
      for (final date in ['2026-12-28', '2026-12-29', '2026-12-30']) {
        await h.insertCheckIn(run.id, date);
      }
      final journal = await h.createHabit(
        title: 'Journal',
        kind: HabitKind.reflection,
      );
      await h.insertCheckIn(journal.id, '2026-12-30');
      await h.createHabit(
        title: 'Gym',
        frequency: FrequencyType.weekly,
        targetDays: 3,
      );
      final archived = await h.createHabit(
        title: 'Old Journal',
        kind: HabitKind.reflection,
      );
      await h.checkInController.archiveHabit(habitId: archived.id);
      await h.seedActivityDates(['2026-12-16', '2026-12-23']);

      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(find.text('HABIT STREAK'), findsOneWidget);
      expect(find.text('REFLECTION STREAK'), findsOneWidget);
      expect(find.text('3 days'), findsOneWidget);
      expect(find.text('3 active habits'), findsOneWidget);
      expect(find.text('Best 3 days'), findsOneWidget);
      expect(find.text('2 weeks'), findsOneWidget);
      expect(find.text('MON–SUN'), findsNWidgets(2));
      expect(find.text('No shields'), findsOneWidget);
      expect(find.text('This week open'), findsOneWidget);
      expect(
        find.text('Write once by Sunday to keep it going.'),
        findsOneWidget,
      );
      expect(find.text('Daily · 3 day streak'), findsOneWidget);
      expect(find.text('Reflection habit · 1 day streak'), findsOneWidget);
      expect(find.textContaining('Weekly ·'), findsOneWidget);
      expect(find.text('Old Journal'), findsNothing);

      // No check-in control on /ritual rows.
      expect(find.byType(SbCheckInButton), findsNothing);
      expect(find.text('Reflection · Checked in today'), findsNothing);
      expect(find.text('Reflection · Write to check in'), findsNothing);

      // No composite/blended score copy or semantics.
      final texts = _allTextStrings(tester);
      for (final text in texts) {
        final lower = text.toLowerCase();
        if (lower.contains('never combined')) continue;
        expect(lower.contains('composite'), isFalse, reason: text);
        expect(RegExp(r'\btotal\b').hasMatch(lower), isFalse, reason: text);
        expect(RegExp(r'\bscore\b').hasMatch(lower), isFalse, reason: text);
        expect(RegExp(r'\boverall\b').hasMatch(lower), isFalse, reason: text);
        expect(RegExp(r'\bcombined\b').hasMatch(lower), isFalse, reason: text);
      }

      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();
      final labels = _allSemanticsLabels(tester);
      semanticsHandle.dispose();
      expect(
        labels.any((l) => l.contains('Habit Streak, 3 days') &&
            l.contains('Best 3 days') &&
            l.contains('3 active habits')),
        isTrue,
      );
      expect(
        labels.any((l) => l.contains('Reflection Streak, 2 weeks') &&
            l.contains('This week open') &&
            l.contains('No shields')),
        isTrue,
      );
      expect(
        labels.any((l) =>
            l.contains('Habit Streak') && l.contains('Reflection Streak')),
        isFalse,
      );
      expect(
        labels.any((l) => l.contains('Journal') &&
            l.contains('Reflection habit · 1 day streak') &&
            l.contains('Double tap to open habit details')),
        isTrue,
      );

      // Tapping a habit row opens detail and back returns to ritual.
      await _tapVisible(tester, find.text('Run'));
      expect(find.text('Run'), findsWidgets);
      expect(find.byTooltip('Edit habit'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        find.text('Habits and reflections, tracked separately.'),
        findsOneWidget,
      );
    });

    testWidgets(
        'empty state shows No habits yet, 0 weeks open, kept separate, no fake 0 days, and bundled offline question',
        (tester) async {
      final h = _harness(tester);
      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(find.text('No habits yet'), findsOneWidget);
      expect(
        find.text('Create a habit or add a reflection habit to get started.'),
        findsOneWidget,
      );
      expect(find.text('Create habit'), findsOneWidget);
      expect(find.text('HABIT STREAK'), findsNothing);
      expect(find.text('0 days'), findsNothing);
      expect(find.text('0 weeks'), findsOneWidget);
      expect(find.text('This week open'), findsOneWidget);
      expect(
        find.text('Write once this week to start your streak.'),
        findsOneWidget,
      );
      expect(find.text('Kept separate'), findsOneWidget);
      expect(
        find.text('Your habit streaks and reflection streak are never combined.'),
        findsOneWidget,
      );
      expect(find.text('SUGGESTED QUESTION'), findsOneWidget);
      expect(
        find.text(
          'What small routine anchored your week, even on the hard days?',
        ),
        findsOneWidget,
      );
      expect(find.text('Self-reflection · Habits & Growth'), findsOneWidget);
      expect(find.text('Write about this'), findsOneWidget);
      expect(find.text('All questions'), findsOneWidget);
      expect(find.text('Free write'), findsOneWidget);
      expect(find.text('+ Add habit'), findsOneWidget);
      expect(find.text('My writings'), findsOneWidget);
      expect(find.textContaining('offline'), findsNothing);
      expect(find.textContaining('No connection'), findsNothing);

      // Empty-state Create habit and section + Add habit both open the form.
      await _tapVisible(tester, find.text('Create habit'));
      expect(find.byType(HabitFormScreen), findsOneWidget);
      expect(find.text('New Habit'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(RitualHomeScreen), findsOneWidget);
      await _tapVisible(tester, find.text('+ Add habit'));
      expect(find.byType(HabitFormScreen), findsOneWidget);
    });

    testWidgets('week counted state shows counted pill and weekly helper',
        (tester) async {
      final h = _harness(tester);
      await h.seedActivityDates(['2026-12-30']);
      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(find.text('1 week'), findsOneWidget);
      expect(find.text('This week counted'), findsOneWidget);
      expect(
        find.text('One writing each Mon–Sun week keeps it going.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    });
  });

  group('Weekly Reset Card', () {
    Map<String, Object?> customCatalog() => qaCatalogJson(
      questions: [
        qaQuestionJson(
          id: 'q-inactive',
          prompt: 'Inactive question prompt',
          sortOrder: 0,
          active: false,
        ),
        qaQuestionJson(
          id: 'q-b',
          prompt: 'Beta prompt of the tie',
          sortOrder: 1,
        ),
        qaQuestionJson(
          id: 'q-a',
          prompt: 'Alpha prompt of the tie',
          sortOrder: 1,
        ),
        qaQuestionJson(
          id: 'q-z',
          prompt: 'Zeta later question',
          sortOrder: 2,
        ),
        qaQuestionJson(
          id: 'q-c',
          prompt: 'Gamma final question',
          sortOrder: 3,
        ),
      ],
      topics: [
        {
          'id': 'topic-a',
          'label': 'Topic A',
          'description': null,
          'active': true,
          'alias_of': null,
          'version': 1,
          'synced_at': '2026-12-30T00:00:00.000Z',
        },
      ],
    );

    testWidgets(
        'deterministic first unread active question (sort_order, id), drafts ignored, saves advance, deletes do not revert',
        (tester) async {
      final h = _harness(tester, catalogJson: jsonEncode(customCatalog()));
      await h.createHabit(title: 'Standard Habit');
      await h.createHabit(
        title: 'Reflection Habit',
        kind: HabitKind.reflection,
      );
      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(
        find.text('2 active habits · 1 reflection habit'),
        findsOneWidget,
      );
      expect(find.text('SUGGESTED QUESTION'), findsOneWidget);
      expect(find.text('Alpha prompt of the tie'), findsOneWidget);
      expect(find.text('Self-reflection · Topic A'), findsOneWidget);
      expect(find.text('Inactive question prompt'), findsNothing);
      expect(find.text('Beta prompt of the tie'), findsNothing);

      // Draft for q-a never marks it answered.
      await h.pulseRepo.saveDraft(
        draftKey: pulseCreateDraftKey(questionId: 'q-a'),
        bodyText: 'Draft body for q-a',
      );
      await tester.pumpAndSettle();
      expect(find.text('Alpha prompt of the tie'), findsOneWidget);

      // Saving a writing for q-a advances to q-b (tie broken by id ascending).
      final alpha = await h.pulseRepo.createWriting(
        authorId: 'local',
        questionId: 'q-a',
        bodyText: 'Answer to alpha',
      );
      await tester.pumpAndSettle();
      expect(find.text('Beta prompt of the tie'), findsOneWidget);
      expect(find.text('Alpha prompt of the tie'), findsNothing);

      // Answer then delete q-b: it stays answered, so suggestion advances to
      // q-z and deleting never reverts to the deleted question.
      final beta = await h.pulseRepo.createWriting(
        authorId: 'local',
        questionId: 'q-b',
        bodyText: 'Answer to beta',
      );
      await h.pulseRepo.deleteWriting(writingId: beta.metadata.id);
      await tester.pumpAndSettle();
      expect(find.text('Zeta later question'), findsOneWidget);
      expect(find.text('Beta prompt of the tie'), findsNothing);

      // Deleting the earlier q-a writing does not make q-a unread either.
      await h.pulseRepo.deleteWriting(writingId: alpha.metadata.id);
      await tester.pumpAndSettle();
      expect(find.text('Zeta later question'), findsOneWidget);
      expect(find.text('Alpha prompt of the tie'), findsNothing);
    });

    testWidgets(
        'all caught up state shows exact copy and Free write / My writings route actions',
        (tester) async {
      final h = _harness(
        tester,
        catalogJson: jsonEncode(
          qaCatalogJson(
            questions: [
              qaQuestionJson(
                id: 'q-only',
                prompt: 'The only question prompt',
                sortOrder: 1,
              ),
            ],
          ),
        ),
      );
      final writing = await h.pulseRepo.createWriting(
        authorId: 'local',
        questionId: 'q-only',
        bodyText: 'Answered this question',
      );
      await h.pulseRepo.deleteWriting(writingId: writing.metadata.id);
      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(find.text('WEEKLY RESET'), findsOneWidget);
      expect(find.text('Question pool'), findsOneWidget);
      expect(find.text('All caught up'), findsOneWidget);
      expect(
        find.text(
          "You've answered every question in the pool. Free write to keep "
          'your streak going.',
        ),
        findsOneWidget,
      );
      expect(find.text('SUGGESTED QUESTION'), findsNothing);
      expect(find.text('The only question prompt'), findsNothing);
      expect(find.text('No active habits yet'), findsOneWidget);

      final resetCard = find.byType(SbWeeklyResetCard);
      final freeWrite = find.descendant(
        of: resetCard,
        matching: find.widgetWithText(FilledButton, 'Free write'),
      );
      final myWritings = find.descendant(
        of: resetCard,
        matching: find.widgetWithText(TextButton, 'My writings'),
      );
      expect(freeWrite, findsOneWidget);
      expect(myWritings, findsOneWidget);
      expect(tester.getSize(freeWrite).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(myWritings).height, greaterThanOrEqualTo(48));

      await _tapVisible(tester, freeWrite);
      expect(find.byType(PulseWritingEditorScreen), findsOneWidget);
      expect(find.text('New writing'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(RitualHomeScreen), findsOneWidget);

      await _tapVisible(tester, myWritings);
      expect(find.byType(PulseMyWritingsScreen), findsOneWidget);
      expect(find.text('My writings'), findsWidgets);
    });

    testWidgets(
        'Write about this opens the exact question editor and All questions opens the browser',
        (tester) async {
      final h = _harness(
        tester,
        catalogJson: jsonEncode(
          qaCatalogJson(
            questions: [
              qaQuestionJson(
                id: 'q-exact',
                prompt: 'Exact question prompt for routing',
                sortOrder: 1,
              ),
            ],
          ),
        ),
      );
      await _pumpApp(tester, h);
      await _openRitual(tester);

      expect(find.text('Exact question prompt for routing'), findsOneWidget);
      await tester.tap(find.text('Write about this'));
      await tester.pumpAndSettle();
      expect(find.byType(PulseWritingEditorScreen), findsOneWidget);
      expect(find.text('New writing'), findsOneWidget);
      expect(find.text('Exact question prompt for routing'), findsOneWidget);
      expect(
        h.router.routeInformationProvider.value.uri.queryParameters['questionId'],
        'q-exact',
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(RitualHomeScreen), findsOneWidget);

      await tester.tap(find.text('All questions'));
      await tester.pumpAndSettle();
      expect(find.byType(PulseQuestionsScreen), findsOneWidget);
      expect(find.text('Questions'), findsOneWidget);
      expect(find.text('Exact question prompt for routing'), findsOneWidget);
    });

    testWidgets('only inactive questions in pool falls back to all-caught-up',
        (tester) async {
      final h = _harness(
        tester,
        catalogJson: jsonEncode(
          qaCatalogJson(
            questions: [
              qaQuestionJson(
                id: 'q-off',
                prompt: 'Retired prompt',
                sortOrder: 1,
                active: false,
              ),
            ],
          ),
        ),
      );
      await _pumpApp(tester, h);
      await _openRitual(tester);
      expect(find.text('All caught up'), findsOneWidget);
      expect(find.text('Retired prompt'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SbWeeklyResetCard),
          matching: find.text('Free write'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SbWeeklyResetCard),
          matching: find.text('My writings'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Ritual loading and local read error states', () {
    testWidgets('loading skeleton exposes live-region caption and no fake data',
        (tester) async {
      final completer = Completer<List<HabitWithStreak>>();
      final h = _harness(
        tester,
        extraOverrides: (h) => [
          activeHabitsWithStreaksProvider.overrideWith(
            (ref) => completer.future,
          ),
        ],
      );
      await _pumpApp(tester, h, settle: false);
      await tester.pump();
      h.router.go('/ritual');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Loading your ritual…'), findsOneWidget);
      expect(find.text('HABIT STREAK'), findsNothing);
      expect(find.text('REFLECTION STREAK'), findsNothing);
      expect(find.text('Weekly reset'), findsNothing);
      expect(find.text('0 weeks'), findsNothing);
      expect(find.text('Write about this'), findsNothing);
      expect(find.byType(SbWeeklyResetCard), findsNothing);

      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();
      final loadingNode = tester.getSemantics(find.text('Loading your ritual…'));
      expect(loadingNode.flagsCollection.isLiveRegion, isTrue);
      semanticsHandle.dispose();

      completer.complete(const <HabitWithStreak>[]);
      await tester.pumpAndSettle();
      expect(find.text('Loading your ritual…'), findsNothing);
      expect(find.text('No habits yet'), findsOneWidget);
      expect(find.text('0 weeks'), findsOneWidget);
      expect(find.text('Weekly reset'), findsOneWidget);
    });

    testWidgets('local read error shows exact copy, live region, and Retry recovers',
        (tester) async {
      var attempts = 0;
      final h = _harness(
        tester,
        extraOverrides: (h) => [
          activeHabitsWithStreaksProvider.overrideWith((ref) {
            attempts++;
            if (attempts == 1) {
              return Future<List<HabitWithStreak>>.error(
                StateError('simulated local db read failure'),
              );
            }
            return Future<List<HabitWithStreak>>.value(
              const <HabitWithStreak>[],
            );
          }),
        ],
      );
      await _pumpApp(tester, h);
      h.router.go('/ritual');
      await tester.pumpAndSettle();

      expect(find.text("Couldn't load your ritual"), findsOneWidget);
      expect(
        find.text(
          'There was a problem reading your local habits and reflections. '
          'Nothing was changed — please try again.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Your data is still on this device — nothing was changed.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('HABIT STREAK'), findsNothing);
      expect(find.text('REFLECTION STREAK'), findsNothing);
      expect(find.text('Weekly reset'), findsNothing);
      expect(find.text('Loading your ritual…'), findsNothing);

      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();
      final errorNode = tester.getSemantics(find.text("Couldn't load your ritual"));
      expect(errorNode.flagsCollection.isLiveRegion, isTrue);
      semanticsHandle.dispose();

      final retryFinder = find.widgetWithText(FilledButton, 'Retry');
      expect(tester.getSize(retryFinder).height, greaterThanOrEqualTo(48));
      await tester.tap(retryFinder);
      await tester.pumpAndSettle();
      expect(attempts, greaterThanOrEqualTo(2));
      expect(find.text("Couldn't load your ritual"), findsNothing);
      expect(find.text('No habits yet'), findsOneWidget);
      expect(find.text('0 weeks'), findsOneWidget);
    });
  });

  group('Responsive wide layout', () {
    testWidgets(
        'wide viewport renders Weekly Reset + Habits left and Reflections right with documented reading order',
        (tester) async {
      final h = _harness(tester);
      await h.createHabit(title: 'Run');
      await h.seedActivityDates(['2026-12-23']);
      await _pumpApp(tester, h, size: const Size(1100, 900));
      await _openRitual(tester);

      final weekly = find.text('Weekly reset');
      final habitsHeader = find.text('Habits');
      final reflectionsHeader = find.text('Reflections');
      final reflectionCard = find.byType(SbReflectionStreakCard);
      expect(weekly, findsOneWidget);
      expect(habitsHeader, findsOneWidget);
      expect(reflectionsHeader, findsOneWidget);
      expect(reflectionCard, findsOneWidget);

      final weeklyTop = tester.getTopLeft(weekly);
      final habitsTop = tester.getTopLeft(habitsHeader);
      final reflectionsTop = tester.getTopLeft(reflectionsHeader);
      final reflectionCardTop = tester.getTopLeft(reflectionCard);
      expect(weeklyTop.dx, lessThan(reflectionsTop.dx));
      expect(habitsTop.dx, lessThan(reflectionsTop.dx));
      expect(reflectionsTop.dx, greaterThan(500));
      expect((weeklyTop.dy - reflectionsTop.dy).abs(), lessThan(48));
      expect(habitsTop.dy, greaterThan(weeklyTop.dy));
      expect(reflectionCardTop.dy, greaterThan(reflectionsTop.dy));

      // Depth-first order remains Weekly Reset -> Habits -> Reflections.
      final texts = [
        for (final element in find.byType(Text).evaluate())
          (element.widget as Text).data ?? '',
      ];
      final weeklyIndex = texts.indexOf('Weekly reset');
      final habitsIndex = texts.indexOf('Habits');
      final reflectionsIndex = texts.indexOf('Reflections');
      expect(weeklyIndex, isNonNegative);
      expect(habitsIndex, greaterThan(weeklyIndex));
      expect(reflectionsIndex, greaterThan(habitsIndex));
    });
  });

  group('2.0x text scaling — unclipped in Light and Dark', () {
    for (final theme in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
          'Today reflection card and /ritual unclipped at 2.0x (${theme.name})',
          (tester) async {
        final h = _harness(tester, themeMode: theme);
        await h.createHabit(title: 'Reflect', kind: HabitKind.reflection);
        await h.createHabit(title: 'Move');
        await h.seedActivityDates(['2026-12-23']);
        await _pumpApp(tester, h, textScale: 2.0);
        _expectNoTextOverflow(
          tester,
          criticalTexts: {'Ritual'},
        );

        // At 2.0x the ListView lazily builds the habit card after scrolling.
        await tester.scrollUntilVisible(
          find.byType(SbReflectionHabitCard),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byType(SbReflectionHabitCard), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        _expectNoTextOverflow(
          tester,
          criticalTexts: {
            'Reflect',
            'Reflection · Write to check in',
          },
        );

        await _openRitual(tester);
        expect(find.text('HABIT STREAK'), findsOneWidget);
        expect(find.text('REFLECTION STREAK'), findsOneWidget);
        expect(find.text('Weekly reset'), findsOneWidget);
        _expectNoTextOverflow(
          tester,
          criticalTexts: {
            'Weekly reset',
            'SUGGESTED QUESTION',
            'Self-reflection · Habits & Growth',
            'What small routine anchored your week, even on the hard days?',
            'Write about this',
            'All questions',
            'HABIT STREAK',
            'REFLECTION STREAK',
            'MON–SUN',
            'No shields',
            'This week open',
            'Write once by Sunday to keep it going.',
            '+ Add habit',
            'My writings',
            'Free write',
          },
        );
        for (final element in find.byType(RichText).evaluate()) {
          final render = element.renderObject;
          if (render is! RenderParagraph || !render.attached) continue;
          expect(render.size.width, lessThanOrEqualTo(390.5));
        }
      });

      testWidgets(
          'habit form create and locked edit unclipped at 2.0x (${theme.name})',
          (tester) async {
        final h = _harness(tester, themeMode: theme);
        final habit = await h.createHabit(
          title: 'Reflect',
          kind: HabitKind.reflection,
        );
        await _pumpApp(tester, h, textScale: 2.0);

        unawaited(h.router.push('/habits/new'));
        await tester.pumpAndSettle();
        expect(find.byType(HabitFormScreen), findsOneWidget);
        expect(find.text('HABIT TYPE'), findsOneWidget);
        final optionCard = find.byType(SbHabitTypeSelector);
        expect(tester.getSize(optionCard).height, greaterThan(48));
        _expectNoTextOverflow(
          tester,
          criticalTexts: {
            'HABIT TYPE',
            'Standard',
            'Reflection',
            'One-tap check-in on Today.',
            'Check-ins open the private Pulse editor. Completing a writing '
                'checks in today.',
            "Habit type can't be changed after creation.",
            'HABIT TITLE',
          },
        );
        await _tapVisible(tester, find.text('Reflection'));
        expect(find.text('Private by design'), findsOneWidget);
        _expectNoTextOverflow(
          tester,
          criticalTexts: {
            'Private by design',
            'Reflection writings are encrypted on-device. Only you can ever '
                'read them.',
            'Reflection',
          },
        );

        h.router.go('/habits/${habit.id}/edit');
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);
        expect(find.text('Locked'), findsOneWidget);
        expect(find.text('Check-ins happen when you write'), findsOneWidget);
        _expectNoTextOverflow(
          tester,
          criticalTexts: {
            'Edit Habit',
            'Reflection',
            'Locked',
            'Check-ins happen when you write',
            'Creating or extending a writing checks in today. Deleting a '
                'writing keeps the check-in.',
            "Habit type can't be changed after creation.",
          },
        );
      });
    }
  });

  group('Accessibility, contrast and touch targets', () {
    for (final theme in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
          'Light/Dark link colors use approved AA tokens and all ritual actions meet 48dp (${theme.name})',
          (tester) async {
        final h = _harness(tester, themeMode: theme);
        await h.createHabit(title: 'Run');
        await _pumpApp(tester, h);

        final todayRitual = find.byTooltip(SbRitualEntryPill.semanticsLabel);
        expect(tester.getSize(todayRitual).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(todayRitual).width, greaterThanOrEqualTo(48));

        await _openRitual(tester);
        final expectedLinkColor = theme == ThemeMode.dark
            ? StreakBuddyColors.dark.brandPrimary
            : StreakBuddyColors.light.brandOnPrimaryContainer;
        final expectedWrongLight = StreakBuddyColors.light.brandPrimary;
        for (final label in <String>[
          '+ Add habit',
          'My writings',
          'All questions',
          'Free write',
        ]) {
          final finder = find.widgetWithText(TextButton, label);
          expect(finder, findsOneWidget, reason: label);
          final button = tester.widget<TextButton>(finder);
          final color = button.style?.foregroundColor?.resolve(<WidgetState>{});
          expect(color, equals(expectedLinkColor), reason: '$theme $label');
          if (theme == ThemeMode.light) {
            expect(color, isNot(expectedWrongLight));
          }
        }

        // Touch targets on ritual actions, rows, and back.
        for (final finder in <Finder>[
          find.byTooltip('Back'),
          find.widgetWithText(TextButton, '+ Add habit'),
          find.widgetWithText(TextButton, 'My writings'),
          find.widgetWithText(TextButton, 'All questions'),
          find.widgetWithText(TextButton, 'Free write'),
          find.widgetWithText(FilledButton, 'Write about this'),
          find.byType(SbRitualHabitRow),
        ]) {
          final size = tester.getSize(finder);
          expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
          expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
        }
      });
    }

    testWidgets(
        'semantics: headers, separate counters, exact check-in labels, non-color icon states, locked card announcement',
        (tester) async {
      final h = _harness(tester);
      final habit = await h.createHabit(
        title: 'Reflection Habit',
        kind: HabitKind.reflection,
      );
      final editHabit = await h.createHabit(
        title: 'Locked Standard',
      );
      await _pumpApp(tester, h);

      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();

      // Today: card and check-in are distinct semantic targets; no reflection
      // weeks shown on Today.
      var labels = _allSemanticsLabels(tester);
      expect(
        labels.any((l) => l.contains('Write a reflection to check in Reflection Habit')),
        isTrue,
      );
      expect(
        labels.any((l) =>
            l.contains('Reflection Habit, reflection habit') &&
            l.contains('Double tap to open details')),
        isTrue,
      );
      expect(
        labels.any((l) => l.contains('Reflection Streak')),
        isFalse,
      );
      expect(
        labels.any((l) => l.contains('Ritual home')),
        isTrue,
      );
      // Pen icon before check-in, no check icon inside the reflection control.
      final reflectionCheckIn = find.descendant(
        of: find.byType(SbReflectionHabitCard),
        matching: find.byType(SbCheckInButton),
      );
      expect(reflectionCheckIn, findsOneWidget);
      expect(
        find.descendant(
          of: reflectionCheckIn,
          matching: find.byIcon(Icons.edit_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: reflectionCheckIn,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsNothing,
      );
      // Status chips pair an icon with text (never color alone).
      final statusChip = find.byType(SbStatusChip).first;
      expect(
        find.descendant(of: statusChip, matching: find.byType(Icon)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: statusChip, matching: find.byType(Text)),
        findsOneWidget,
      );

      await _openRitual(tester);
      labels = _allSemanticsLabels(tester);
      expect(labels.any((l) => l.contains('Habit Streak, 0 days')), isTrue);
      expect(labels.any((l) => l.contains('Reflection Streak, 0 weeks')), isTrue);
      // Open-week pill uses a clock icon + text, not color alone.
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.text('This week open'), findsOneWidget);
      final habitsNode = tester.getSemantics(find.text('Habits'));
      expect(habitsNode.flagsCollection.isHeader, isTrue);
      final reflectionsNode = tester.getSemantics(find.text('Reflections'));
      expect(reflectionsNode.flagsCollection.isHeader, isTrue);
      final ritualNode = tester.getSemantics(find.text('Ritual'));
      expect(ritualNode.flagsCollection.isHeader, isTrue);
      final resetNode = tester.getSemantics(find.byType(SbWeeklyResetCard));
      expect(resetNode.flagsCollection.isHeader, isTrue);
      expect(resetNode.label, contains('Weekly reset. MON–SUN.'));
      expect(resetNode.label, contains('Suggested question:'));
      semanticsHandle.dispose();

      // Edit locked form announces locked type and has no toggle/option card.
      h.router.go('/habits/${editHabit.id}/edit');
      await tester.pumpAndSettle();
      final formSemantics = tester.ensureSemantics();
      await tester.pump();
      final formLabels = _allSemanticsLabels(tester);
      expect(
        formLabels.any(
          (l) =>
              l.contains('Habit type: Standard. Locked.') &&
              l.contains("Habit type can't be changed after creation."),
        ),
        isTrue,
      );
      final lockedTypeFinder = find.bySemanticsLabel(
        RegExp(r'^Habit type: Standard\. Locked\.'),
      );
      expect(lockedTypeFinder, findsOneWidget);
      final lockedTypeNode = tester.getSemantics(lockedTypeFinder);
      expect(lockedTypeNode.flagsCollection.isButton, isFalse);
      expect(
        lockedTypeNode.flagsCollection.isToggled.toBoolOrNull(),
        isNot(true),
      );
      formSemantics.dispose();
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

      // Reflection card icon changes from pen to check after check-in.
      await h.checkInController.checkInToday(habitId: habit.id);
      h.router.go('/');
      await tester.pumpAndSettle();
      final checkedReflectionControl = find.descendant(
        of: find.byType(SbReflectionHabitCard),
        matching: find.byType(SbCheckInButton),
      );
      expect(
        find.descendant(
          of: checkedReflectionControl,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: checkedReflectionControl,
          matching: find.byIcon(Icons.edit_rounded),
        ),
        findsNothing,
      );
    });

    testWidgets('reflection check-in control is separated from card tap target >= 12dp',
        (tester) async {
      final h = _harness(tester);
      await h.createHabit(title: 'Separation Habit', kind: HabitKind.reflection);
      await _pumpApp(tester, h);

      final card = find.byType(SbReflectionHabitCard);
      final bodyInk = find.descendant(of: card, matching: find.byType(InkWell));
      expect(bodyInk, findsOneWidget);
      final bodyRect = tester.getRect(bodyInk);
      final checkRect = tester.getRect(find.byType(SbCheckInButton));
      expect(checkRect.left - bodyRect.right, greaterThanOrEqualTo(12));
      expect(checkRect.width, greaterThanOrEqualTo(48));
      expect(checkRect.height, greaterThanOrEqualTo(48));
    });
  });
}
