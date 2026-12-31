import 'dart:async';

import 'package:drift/drift.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/groups/group_models.dart';
import '../../../domain/groups/group_wire.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../check_ins/data/check_in_repository.dart';
import '../../habits/data/habit_repository.dart';
import 'group_remote_gateway.dart';

/// Atomic offline snapshot cache for Habit Groups (spec 005, ADR 015).
///
/// Group tables are server-cache only: this repository never creates sync
/// outbox events and never writes personal habits, check-ins, or streak state.
class GroupCacheRepository {
  static final Expando<int> _databaseGenerations = Expando<int>(
    'group-cache-generations',
  );

  final AppDatabase _db;

  int get _generation => _databaseGenerations[_db] ?? 0;

  /// Invalidates group pulls started on this database, including pulls owned by
  /// repository instances created by another provider subtree.
  static int invalidateDatabase(AppDatabase database) {
    final next = (_databaseGenerations[database] ?? 0) + 1;
    _databaseGenerations[database] = next;
    return next;
  }

  GroupCacheRepository({
    required AppDatabase database,
    required this.gateway,
    required this.clock,
  }) : _db = database;

  /// Gateway dependency remains override-friendly for repository tests.
  final GroupRemoteGateway gateway;

  /// Clock used for pull timestamps and current-period local progress.
  final LocalDateClock clock;

  /// Invalidates in-flight pulls. The returned token belongs to the new
  /// account/cache generation and must be captured by the next pull.
  int invalidateGeneration() => invalidateDatabase(_db);

  /// Pulls the caller's full snapshot and atomically replaces every group table.
  Future<GroupsPullResponse> pullGroups({
    required String devicePublicKey,
  }) async {
    final generation = _generation;
    final account = await (_db.select(
      _db.cloudAccount,
    )..where((row) => row.id.equals('local'))).getSingleOrNull();
    final expectedUserId = account?.userId;
    if (expectedUserId == null ||
        account?.accountState == AccountState.localOnly.wireValue) {
      return const GroupsPullResponse([]);
    }

    final response = await gateway.groupsPull(
      GroupsPullRequest(key: devicePublicKey),
    );
    await replaceSnapshot(
      response,
      updatedAtUtc: clock.nowUtc(),
      expectedUserId: expectedUserId,
      expectedGeneration: generation,
    );
    return response;
  }

  /// Replaces the five cache tables from [response] in one transaction.
  ///
  /// Deleting parent groups first uses the declared cascades for all dependent
  /// rows, then rebuilds parents and children in foreign-key-safe order.
  Future<void> replaceSnapshot(
    GroupsPullResponse response, {
    required DateTime updatedAtUtc,
    String? expectedUserId,
    int? expectedGeneration,
  }) async {
    final nowIso = updatedAtUtc.toUtc().toIso8601String();
    final account = await (_db.select(
      _db.cloudAccount,
    )..where((row) => row.id.equals('local'))).getSingleOrNull();
    final fallbackUserId = account?.userId;
    final capturedUserId = expectedUserId ?? fallbackUserId;
    final capturedGeneration = expectedGeneration ?? _generation;
    await _db.transaction(() async {
      final current = await (_db.select(
        _db.cloudAccount,
      )..where((row) => row.id.equals('local'))).getSingleOrNull();
      final accountStillMatches =
          current != null &&
          current.userId != null &&
          current.userId == capturedUserId &&
          current.accountState != AccountState.localOnly.wireValue;
      if (!accountStillMatches || capturedGeneration != _generation) return;

      await clearAllGroupCache();

      for (final snapshot in response.groups) {
        final group = snapshot.group;
        await _db
            .into(_db.habitGroups)
            .insert(
              HabitGroupsCompanion.insert(
                id: group.id,
                name: group.name,
                sharedHabitTitle: group.sharedHabitTitle,
                frequency: group.frequency.wireValue,
                weeklyTarget: group.weeklyTarget,
                maxMembers: Value(group.maxMembers),
                createdAt: group.createdAtUtc.toUtc().toIso8601String(),
                updatedAt: group.updatedAtUtc.toUtc().toIso8601String(),
                deletedAt: Value(group.deletedAtUtc?.toUtc().toIso8601String()),
              ),
            );
      }

      for (final snapshot in response.groups) {
        for (final member in snapshot.members) {
          await _db
              .into(_db.habitGroupMembers)
              .insert(
                HabitGroupMembersCompanion.insert(
                  id: member.id,
                  groupId: member.groupId,
                  userId: member.userId,
                  displayHandle: member.displayHandle,
                  role: member.role.wireValue,
                  joinedAt: member.joinedAtUtc.toUtc().toIso8601String(),
                  joinedDate: member.joinedDate.toIsoString(),
                  leftAt: Value(member.leftAtUtc?.toUtc().toIso8601String()),
                  leftDate: Value(member.leftDate?.toIsoString()),
                ),
              );
        }
        for (final checkIn in snapshot.checkIns) {
          await _db
              .into(_db.habitGroupCheckins)
              .insert(
                HabitGroupCheckinsCompanion.insert(
                  groupId: checkIn.groupId,
                  userId: checkIn.userId,
                  localDate: checkIn.localDate.toIsoString(),
                  updatedAt: checkIn.updatedAtUtc.toUtc().toIso8601String(),
                  deletedAt: Value(
                    checkIn.deletedAtUtc?.toUtc().toIso8601String(),
                  ),
                ),
              );
        }
        for (final link in snapshot.links) {
          await _db
              .into(_db.habitGroupLinks)
              .insert(
                HabitGroupLinksCompanion.insert(
                  groupId: link.groupId,
                  userId: link.userId,
                  habitId: link.habitId,
                  createdAt: link.createdAtUtc.toUtc().toIso8601String(),
                  updatedAt: link.updatedAtUtc.toUtc().toIso8601String(),
                ),
              );
        }
        for (final invite in snapshot.invites) {
          await _db
              .into(_db.habitGroupInvites)
              .insert(
                HabitGroupInvitesCompanion.insert(
                  code: invite.code,
                  groupId: invite.groupId,
                  createdBy: invite.createdBy,
                  expiresAt: invite.expiresAtUtc.toUtc().toIso8601String(),
                  revokedAt: Value(
                    invite.revokedAtUtc?.toUtc().toIso8601String(),
                  ),
                  createdAt: invite.createdAtUtc.toUtc().toIso8601String(),
                ),
              );
        }
      }

      await _db
          .into(_db.cloudAccount)
          .insert(
            CloudAccountCompanion.insert(
              id: const Value('local'),
              createdAt: nowIso,
              updatedAt: nowIso,
              lastGroupsPulledAt: Value(nowIso),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      await (_db.update(
        _db.cloudAccount,
      )..where((row) => row.id.equals('local'))).write(
        CloudAccountCompanion(
          lastGroupsPulledAt: Value(nowIso),
          updatedAt: Value(nowIso),
        ),
      );
    });
  }

  Stream<List<HabitGroup>> watchGroups() =>
      (_db.select(_db.habitGroups)
            ..orderBy([(group) => OrderingTerm.asc(group.name)]))
          .watch()
          .map((rows) => rows.map(_groupFromRow).toList(growable: false));

  Stream<List<GroupMember>> watchMembers({String? groupId}) {
    final query = _db.select(_db.habitGroupMembers);
    if (groupId != null) query.where((row) => row.groupId.equals(groupId));
    query.orderBy([
      (row) => OrderingTerm.asc(row.displayHandle),
      (row) => OrderingTerm.asc(row.id),
    ]);
    return query.watch().map(
      (rows) => rows.map(_memberFromRow).toList(growable: false),
    );
  }

  Stream<List<GroupCheckIn>> watchCheckIns({String? groupId}) {
    final query = _db.select(_db.habitGroupCheckins);
    if (groupId != null) query.where((row) => row.groupId.equals(groupId));
    query.orderBy([
      (row) => OrderingTerm.asc(row.localDate),
      (row) => OrderingTerm.asc(row.userId),
    ]);
    return query.watch().map(
      (rows) => rows.map(_checkInFromRow).toList(growable: false),
    );
  }

  Stream<List<GroupLink>> watchLinks({String? groupId}) {
    final query = _db.select(_db.habitGroupLinks);
    if (groupId != null) query.where((row) => row.groupId.equals(groupId));
    return query.watch().map(
      (rows) => rows.map(_linkFromRow).toList(growable: false),
    );
  }

  Stream<List<GroupInvite>> watchInvites({String? groupId}) {
    final query = _db.select(_db.habitGroupInvites);
    if (groupId != null) query.where((row) => row.groupId.equals(groupId));
    query.orderBy([(row) => OrderingTerm.desc(row.createdAt)]);
    return query.watch().map(
      (rows) => rows.map(_inviteFromRow).toList(growable: false),
    );
  }

  Stream<GroupSnapshot?> watchGroupSnapshot(String groupId) {
    return watchGroupsCombined(groupId: groupId);
  }

  Stream<GroupSnapshot?> watchGroupsCombined({required String groupId}) {
    late final StreamController<GroupSnapshot?> controller;
    StreamSubscription<List<HabitGroup>>? groupsSub;
    StreamSubscription<List<GroupMember>>? membersSub;
    StreamSubscription<List<GroupCheckIn>>? checkInsSub;
    StreamSubscription<List<GroupLink>>? linksSub;
    StreamSubscription<List<GroupInvite>>? invitesSub;

    List<HabitGroup>? groups;
    List<GroupMember>? members;
    List<GroupCheckIn>? checkIns;
    List<GroupLink>? links;
    List<GroupInvite>? invites;
    bool emitted = false;
    void emit() {
      if (controller.isClosed ||
          groups == null ||
          members == null ||
          checkIns == null ||
          links == null ||
          invites == null) {
        return;
      }
      final group = groups!.where((item) => item.id == groupId).firstOrNull;
      controller.add(
        group == null
            ? null
            : GroupSnapshot(
                group: group,
                members: members!,
                checkIns: checkIns!,
                links: links!,
                invites: invites!,
              ),
      );
      emitted = true;
    }

    controller = StreamController<GroupSnapshot?>(
      onListen: () {
        groupsSub = watchGroups().listen((value) {
          groups = value;
          emit();
        }, onError: controller.addError);
        membersSub = watchMembers(groupId: groupId).listen((value) {
          members = value;
          emit();
        }, onError: controller.addError);
        checkInsSub = watchCheckIns(groupId: groupId).listen((value) {
          checkIns = value;
          emit();
        }, onError: controller.addError);
        linksSub = watchLinks(groupId: groupId).listen((value) {
          links = value;
          emit();
        }, onError: controller.addError);
        invitesSub = watchInvites(groupId: groupId).listen((value) {
          invites = value;
          emit();
        }, onError: controller.addError);
        if (!emitted && groups != null) emit();
      },
      onCancel: () async {
        await groupsSub?.cancel();
        await membersSub?.cancel();
        await checkInsSub?.cancel();
        await linksSub?.cancel();
        await invitesSub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<HabitGroup?> getGroupById(String groupId) async {
    final row = await (_db.select(
      _db.habitGroups,
    )..where((group) => group.id.equals(groupId))).getSingleOrNull();
    return row == null ? null : _groupFromRow(row);
  }

  Future<GroupLink?> ownLink({
    required String groupId,
    required String callerUserId,
  }) async {
    final row =
        await (_db.select(_db.habitGroupLinks)..where(
              (link) =>
                  link.groupId.equals(groupId) &
                  link.userId.equals(callerUserId),
            ))
            .getSingleOrNull();
    return row == null ? null : _linkFromRow(row);
  }

  /// Reads the linked personal habit's active local check-in for today/week use.
  Future<LocalLinkedCheckInStatus> localLinkedCheckInStatus({
    required String groupId,
    required String callerUserId,
    required HabitRepository habitRepository,
    required CheckInRepository checkInRepository,
  }) async {
    final link = await ownLink(groupId: groupId, callerUserId: callerUserId);
    if (link == null) return const LocalLinkedCheckInStatus.unlinked();
    final habit = await habitRepository.getHabitById(link.habitId);
    if (habit == null ||
        !habit.isActive ||
        habit.habitKind.name == 'reflection') {
      return LocalLinkedCheckInStatus.relinkNeeded(link.habitId);
    }

    final today = clock.todayLocalDate();
    final checkIns = await checkInRepository
        .watchCheckInsForHabit(link.habitId)
        .first;
    final dates = checkIns.map((checkIn) => checkIn.localDate).toSet();
    return LocalLinkedCheckInStatus.active(
      habitId: link.habitId,
      activeDates: dates,
      completedToday: dates.contains(today),
      completedThisWeek: dates
          .where((date) => date >= today.isoWeekMonday() && date <= today)
          .length,
    );
  }

  /// Clears only server-cached group data. Personal data and outbox stay intact.
  Future<void> clearAllGroupCache({bool invalidate = false}) async {
    if (invalidate) invalidateDatabase(_db);
    await _db.delete(_db.habitGroups).go();
    // Defensive explicit clears also cover legacy databases that were created
    // before FK cascades were enabled; parent deletion is still authoritative.
    await _db.delete(_db.habitGroupMembers).go();
    await _db.delete(_db.habitGroupCheckins).go();
    await _db.delete(_db.habitGroupLinks).go();
    await _db.delete(_db.habitGroupInvites).go();
  }

  Stream<DateTime?> watchLastUpdated() =>
      (_db.select(
        _db.cloudAccount,
      )..where((row) => row.id.equals('local'))).watchSingleOrNull().map((row) {
        final raw = row?.lastGroupsPulledAt;
        return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
      });
}

final class LocalLinkedCheckInStatus {
  final String? habitId;
  final bool needsRelink;
  final Set<LocalDate> activeDates;
  final bool completedToday;
  final int completedThisWeek;

  const LocalLinkedCheckInStatus._({
    this.habitId,
    required this.needsRelink,
    required this.activeDates,
    required this.completedToday,
    required this.completedThisWeek,
  });

  const LocalLinkedCheckInStatus.unlinked()
    : this._(
        needsRelink: true,
        activeDates: const <LocalDate>{},
        completedToday: false,
        completedThisWeek: 0,
      );

  const LocalLinkedCheckInStatus.relinkNeeded(String habitId)
    : this._(
        habitId: habitId,
        needsRelink: true,
        activeDates: const <LocalDate>{},
        completedToday: false,
        completedThisWeek: 0,
      );

  const LocalLinkedCheckInStatus.active({
    required String habitId,
    required Set<LocalDate> activeDates,
    required bool completedToday,
    required int completedThisWeek,
  }) : this._(
         habitId: habitId,
         needsRelink: false,
         activeDates: activeDates,
         completedToday: completedToday,
         completedThisWeek: completedThisWeek,
       );
}

HabitGroup _groupFromRow(HabitGroupRow row) => HabitGroup(
  id: row.id,
  name: row.name,
  sharedHabitTitle: row.sharedHabitTitle,
  frequency: GroupFrequency.parse(row.frequency),
  weeklyTarget: row.weeklyTarget,
  maxMembers: row.maxMembers,
  createdAtUtc: DateTime.parse(row.createdAt).toUtc(),
  updatedAtUtc: DateTime.parse(row.updatedAt).toUtc(),
  deletedAtUtc: row.deletedAt == null
      ? null
      : DateTime.parse(row.deletedAt!).toUtc(),
);

GroupMember _memberFromRow(HabitGroupMemberRow row) => GroupMember(
  id: row.id,
  groupId: row.groupId,
  userId: row.userId,
  displayHandle: row.displayHandle,
  role: GroupRole.parse(row.role),
  joinedAtUtc: DateTime.parse(row.joinedAt).toUtc(),
  joinedDate: LocalDate.parse(row.joinedDate),
  leftAtUtc: row.leftAt == null ? null : DateTime.parse(row.leftAt!).toUtc(),
  leftDate: row.leftDate == null ? null : LocalDate.parse(row.leftDate!),
);

GroupCheckIn _checkInFromRow(HabitGroupCheckInRow row) => GroupCheckIn(
  groupId: row.groupId,
  userId: row.userId,
  localDate: LocalDate.parse(row.localDate),
  updatedAtUtc: DateTime.parse(row.updatedAt).toUtc(),
  deletedAtUtc: row.deletedAt == null
      ? null
      : DateTime.parse(row.deletedAt!).toUtc(),
);

GroupLink _linkFromRow(HabitGroupLinkRow row) => GroupLink(
  groupId: row.groupId,
  userId: row.userId,
  habitId: row.habitId,
  createdAtUtc: DateTime.parse(row.createdAt).toUtc(),
  updatedAtUtc: DateTime.parse(row.updatedAt).toUtc(),
);

GroupInvite _inviteFromRow(HabitGroupInviteRow row) => GroupInvite(
  code: row.code,
  groupId: row.groupId,
  createdBy: row.createdBy,
  expiresAtUtc: DateTime.parse(row.expiresAt).toUtc(),
  revokedAtUtc: row.revokedAt == null
      ? null
      : DateTime.parse(row.revokedAt!).toUtc(),
  createdAtUtc: DateTime.parse(row.createdAt).toUtc(),
);
