import 'dart:async';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/crypto/identity_service.dart';
import '../../../domain/groups/group_models.dart';
import '../../../domain/groups/group_streak_engine.dart';
import '../../../domain/groups/group_wire.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/sync/sync_contracts.dart';
import '../../account/data/cloud_account_repository.dart';
import '../../check_ins/data/check_in_repository.dart';
import '../../habits/data/habit_repository.dart';
import '../data/group_cache_repository.dart';
import '../data/group_remote_gateway.dart';

/// Stable high-level availability state for G7 without binding it to widgets.
enum GroupControllerStatus { loading, ready, empty, cloudOff, offline, error }

/// Member progress exposed without personal habit metadata.
final class GroupMemberProgress {
  final GroupMember member;
  final bool completedToday;
  final int completedThisWeek;

  const GroupMemberProgress({
    required this.member,
    required this.completedToday,
    required this.completedThisWeek,
  });
}

/// Derived, read-only overview for one cached group.
final class GroupOverviewState {
  final GroupSnapshot snapshot;
  final GroupStreakSnapshot streak;
  final List<GroupMemberProgress> activeMembers;
  final GroupLink? ownLink;
  final bool needsRelink;
  final bool ownCompletedToday;
  final int ownCompletedThisWeek;
  final bool isOwner;

  /// Owner invite selected using the injected clock; cached expired/revoked
  /// invites are never exposed to presentation as active.
  final GroupInvite? activeInvite;

  bool get isInviteActive => activeInvite != null;

  const GroupOverviewState({
    required this.snapshot,
    required this.streak,
    required this.activeMembers,
    required this.ownLink,
    required this.needsRelink,
    required this.ownCompletedToday,
    required this.ownCompletedThisWeek,
    required this.isOwner,
    required this.activeInvite,
  });
}

/// Reactive controller snapshot for either `/groups` or `/groups/:id`.
final class GroupControllerState {
  final GroupControllerStatus status;
  final List<GroupOverviewState> groups;
  final DateTime? lastUpdated;
  final bool isRefreshing;
  final String? errorCode;
  final String? errorMessage;

  /// Authoritative active standard habits currently known to be cloud-synced.
  /// Presentation must not infer this from a local [Habit] row.
  final Set<String> linkableHabitIds;

  const GroupControllerState({
    this.status = GroupControllerStatus.loading,
    this.groups = const [],
    this.lastUpdated,
    this.isRefreshing = false,
    this.errorCode,
    this.errorMessage,
    this.linkableHabitIds = const {},
  });

  bool get hasCachedGroups => groups.isNotEmpty;
  GroupOverviewState? group(String id) =>
      groups.where((item) => item.snapshot.group.id == id).firstOrNull;

  GroupControllerState copyWith({
    GroupControllerStatus? status,
    List<GroupOverviewState>? groups,
    Object? lastUpdated = _sentinel,
    bool? isRefreshing,
    Object? errorCode = _sentinel,
    Object? errorMessage = _sentinel,
    Set<String>? linkableHabitIds,
  }) => GroupControllerState(
    status: status ?? this.status,
    groups: groups ?? this.groups,
    lastUpdated: identical(lastUpdated, _sentinel)
        ? this.lastUpdated
        : lastUpdated as DateTime?,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    errorCode: identical(errorCode, _sentinel)
        ? this.errorCode
        : errorCode as String?,
    errorMessage: identical(errorMessage, _sentinel)
        ? this.errorMessage
        : errorMessage as String?,
    linkableHabitIds: linkableHabitIds ?? this.linkableHabitIds,
  );
}

const Object _sentinel = Object();

/// Pull/mutation coordinator plus reactive cache-derived list/overview state.
///
/// Cloud-off and mutations never call a remote gateway. Cached groups remain
/// readable regardless of connectivity. For the caller only, engine inputs and
/// progress replace server-cached dates with local linked-habit check-ins so
/// same-day check-in/undo updates are immediate; other members remain cached.
class GroupController {
  final GroupRemoteGateway _gateway;
  final GroupCacheRepository _cache;
  final IdentityService _identityService;
  final LocalDateClock _clock;
  final HabitRepository _habitRepository;
  final CheckInRepository _checkInRepository;
  final CloudAccountRepository _accountRepository;
  final CloudMode _cloudMode;
  final Future<Set<String>> Function(List<Habit>, DateTime?)
  _readLinkableHabitIds;
  final String? focusGroupId;

  final StreamController<GroupControllerState> _states =
      StreamController<GroupControllerState>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  bool _disposed = false;
  bool _isRefreshing = false;
  int _derivationRevision = 0;
  int _refreshGeneration = 0;

  List<HabitGroup>? _groups;
  List<GroupMember>? _members;
  List<GroupCheckIn>? _checkIns;
  List<GroupLink>? _links;
  List<GroupInvite>? _invites;
  List<CheckIn>? _localCheckIns;
  List<Habit>? _localHabits;
  DateTime? _lastUpdated;
  CloudAccountState? _account;
  GroupControllerState _state = const GroupControllerState();

  GroupController({
    required this._gateway,
    required this._cache,
    required this._identityService,
    required this._clock,
    required this._habitRepository,
    required this._checkInRepository,
    required this._accountRepository,
    required this._cloudMode,
    Future<Set<String>> Function(List<Habit>, DateTime?)? readLinkableHabitIds,
    this.focusGroupId,
  }) : _readLinkableHabitIds =
           readLinkableHabitIds ??
           ((habits, lastSyncedAt) async => <String>{
             for (final habit in habits)
               if (lastSyncedAt != null &&
                   !habit.updatedAt.isAfter(lastSyncedAt))
                 habit.id,
           }) {
    _listen();
  }

  Stream<GroupControllerState> get stream => _states.stream;
  GroupControllerState get state => _state;

  void _listen() {
    _subscriptions.add(
      _cache.watchGroups().listen((value) {
        _groups = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _cache.watchMembers().listen((value) {
        _members = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _cache.watchCheckIns().listen((value) {
        _checkIns = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _cache.watchLinks().listen((value) {
        _links = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _cache.watchInvites().listen((value) {
        _invites = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _cache.watchLastUpdated().listen((value) {
        _lastUpdated = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _checkInRepository.watchAllActiveCheckIns().listen((value) {
        _localCheckIns = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _habitRepository.watchActiveHabits().listen((value) {
        _localHabits = value;
        unawaited(_emitDerived());
      }),
    );
    _subscriptions.add(
      _accountRepository.watchAccountState().listen((value) {
        final previous = _account;
        _account = value;
        if (previous != null &&
            (previous.userId != value.userId ||
                previous.accountState != value.accountState)) {
          _refreshGeneration++;
        }
        unawaited(_emitDerived());
      }),
    );
  }

  Future<void> refresh() async {
    if (_disposed || _isRefreshing) return;
    if (!_canUseCloud) {
      await _emitDerived();
      return;
    }
    final refreshGeneration = _refreshGeneration;
    final refreshUserId = _account?.userId;
    _isRefreshing = true;
    await _emitState(_state.copyWith(isRefreshing: true));
    if (_disposed ||
        refreshGeneration != _refreshGeneration ||
        refreshUserId != _account?.userId) {
      return;
    }
    try {
      final identity = await _identityService.ensureIdentity();
      if (_disposed ||
          refreshGeneration != _refreshGeneration ||
          refreshUserId != _account?.userId) {
        return;
      }
      await _cache.pullGroups(devicePublicKey: identity.publicKeyB64);
      if (_disposed ||
          refreshGeneration != _refreshGeneration ||
          refreshUserId != _account?.userId) {
        return;
      }
      await _emitState(
        _state.copyWith(
          isRefreshing: false,
          errorCode: null,
          errorMessage: null,
        ),
      );
    } catch (error) {
      final mapped = mapSupabaseGroupError(error);
      if (_disposed ||
          refreshGeneration != _refreshGeneration ||
          refreshUserId != _account?.userId) {
        return;
      }
      await _emitState(
        _state.copyWith(
          status: _state.hasCachedGroups
              ? GroupControllerStatus.offline
              : GroupControllerStatus.error,
          isRefreshing: false,
          errorCode: mapped.code,
          errorMessage: groupErrorMessage(mapped.code),
        ),
      );
    } finally {
      _isRefreshing = false;
    }
  }

  Future<Map<String, Object?>> create({
    required String name,
    required String title,
    required GroupFrequency frequency,
    required int target,
    required String habitId,
  }) => _mutation(() async {
    final key = await _deviceKey();
    return _gateway.createHabitGroup(
      CreateHabitGroupRequest(
        key: key,
        name: name,
        title: title,
        frequency: frequency,
        target: target,
        habitId: habitId,
        localDate: _clock.todayLocalDate(),
      ),
    );
  });

  Future<Map<String, Object?>> join({
    required String code,
    required String habitId,
  }) => _mutation(() async {
    final key = await _deviceKey();
    return _gateway.joinHabitGroup(
      JoinHabitGroupRequest(
        key: key,
        code: code,
        habitId: habitId,
        localDate: _clock.todayLocalDate(),
      ),
    );
  });

  Future<Map<String, Object?>> link({
    required String groupId,
    required String habitId,
  }) => _mutation(() async {
    return _gateway.setHabitGroupLink(
      SetHabitGroupLinkRequest(
        key: await _deviceKey(),
        groupId: groupId,
        habitId: habitId,
      ),
    );
  });

  Future<Map<String, Object?>> updateGroup({
    required String groupId,
    required String name,
    required String title,
  }) => _mutation(() async {
    return _gateway.updateHabitGroup(
      UpdateHabitGroupRequest(
        key: await _deviceKey(),
        groupId: groupId,
        name: name,
        title: title,
      ),
    );
  });

  Future<Map<String, Object?>> leave(String groupId) => _mutation(() async {
    return _gateway.leaveHabitGroup(
      LeaveHabitGroupRequest(
        key: await _deviceKey(),
        groupId: groupId,
        localDate: _clock.todayLocalDate(),
      ),
    );
  });

  Future<Map<String, Object?>> createInvite(String groupId) =>
      _mutation(() async {
        return _gateway.createHabitGroupInvite(
          CreateHabitGroupInviteRequest(
            key: await _deviceKey(),
            groupId: groupId,
          ),
        );
      });

  Future<Map<String, Object?>> revokeInvite(String code) => _mutation(() async {
    return _gateway.revokeHabitGroupInvite(
      RevokeHabitGroupInviteRequest(key: await _deviceKey(), code: code),
    );
  });

  Future<Map<String, Object?>> _mutation(
    Future<Map<String, Object?>> Function() run,
  ) async {
    if (!_canUseCloud) {
      final code = _cloudMode == CloudMode.unavailable
          ? SyncErrorCode.cloudUnavailable
          : SyncErrorCode.networkUnavailable;
      throw GroupException(code, groupErrorMessage(code));
    }
    try {
      final result = await run();
      await refresh();
      return result;
    } catch (error) {
      throw mapSupabaseGroupError(error);
    }
  }

  bool get _canUseCloud =>
      _cloudMode == CloudMode.available &&
      _gateway is! UnavailableGroupRemoteGateway &&
      _account != null &&
      _account!.accountState != AccountState.localOnly &&
      _account!.userId != null &&
      _account!.isOnline != false;

  Future<String> _deviceKey() async {
    final identity = await _identityService.ensureIdentity();
    return identity.publicKeyB64;
  }

  Future<void> _emitDerived() async {
    final revision = ++_derivationRevision;
    if (_disposed ||
        _groups == null ||
        _members == null ||
        _checkIns == null ||
        _links == null ||
        _invites == null ||
        _localCheckIns == null ||
        _localHabits == null ||
        _account == null) {
      return;
    }

    final callerId = _account!.userId;
    final linkableHabitIds = await _readLinkableHabitIds(
      _localHabits!,
      _account!.lastSyncedAt,
    );
    if (_disposed || revision != _derivationRevision) return;
    final overviews = <GroupOverviewState>[];
    for (final cachedGroup in _groups!) {
      if (focusGroupId != null && cachedGroup.id != focusGroupId) continue;
      final members = _members!
          .where((member) => member.groupId == cachedGroup.id)
          .toList();
      final links = _links!
          .where((link) => link.groupId == cachedGroup.id)
          .toList();
      final invites = _invites!
          .where((invite) => invite.groupId == cachedGroup.id)
          .toList();
      final ownLink = callerId == null
          ? null
          : links.where((link) => link.userId == callerId).firstOrNull;
      final activeOwnMember = callerId == null
          ? null
          : members
                .where((member) => member.userId == callerId && member.isActive)
                .firstOrNull;
      final localStatus = await _localStatus(
        ownLink,
        activeOwnMember?.joinedDate,
      );
      if (_disposed || revision != _derivationRevision) return;
      final serverCheckIns = _checkIns!
          .where((checkIn) => checkIn.groupId == cachedGroup.id)
          .toList();
      final effectiveCheckIns = <GroupCheckIn>[
        for (final checkIn in serverCheckIns)
          if (callerId == null ||
              checkIn.userId != callerId ||
              activeOwnMember == null ||
              checkIn.localDate < activeOwnMember.joinedDate)
            checkIn,
        if (callerId != null && ownLink != null && !localStatus.needsRelink)
          for (final date in localStatus.activeDates)
            GroupCheckIn(
              groupId: cachedGroup.id,
              userId: callerId,
              localDate: date,
              updatedAtUtc: _clock.nowUtc(),
            ),
      ];
      final snapshot = GroupSnapshot(
        group: cachedGroup,
        members: members,
        checkIns: effectiveCheckIns,
        links: links,
        invites: invites,
      );
      final today = _clock.todayLocalDate();
      final streak = GroupStreakEngine.evaluate(
        GroupStreakInput(
          group: cachedGroup,
          members: members,
          checkIns: effectiveCheckIns,
          todayLocalDate: today,
          nowUtc: _clock.nowUtc(),
        ),
      );
      final activeMembers = members.where((member) => member.isActive).map((
        member,
      ) {
        final activeDates = member.userId == callerId
            ? localStatus.activeDates
            : effectiveCheckIns
                  .where(
                    (checkIn) =>
                        checkIn.isActive && checkIn.userId == member.userId,
                  )
                  .map((checkIn) => checkIn.localDate)
                  .toSet();
        return GroupMemberProgress(
          member: member,
          completedToday: activeDates.contains(today),
          completedThisWeek: activeDates
              .where((date) => date >= today.isoWeekMonday() && date <= today)
              .length,
        );
      }).toList();
      overviews.add(
        GroupOverviewState(
          snapshot: snapshot,
          streak: streak,
          activeMembers: activeMembers,
          ownLink: ownLink,
          needsRelink: ownLink == null || localStatus.needsRelink,
          ownCompletedToday: localStatus.completedToday,
          ownCompletedThisWeek: localStatus.completedThisWeek,
          isOwner:
              callerId != null &&
              activeMembers.any(
                (progress) =>
                    progress.member.userId == callerId &&
                    progress.member.role == GroupRole.owner,
              ),
          activeInvite: invites
              .where(
                (invite) =>
                    invite.revokedAtUtc == null &&
                    invite.expiresAtUtc.isAfter(_clock.nowUtc()),
              )
              .lastOrNull,
        ),
      );
    }

    final GroupControllerStatus status;
    if (_cloudMode != CloudMode.available ||
        _account!.accountState == AccountState.localOnly) {
      status = GroupControllerStatus.cloudOff;
    } else if (_state.errorCode != null ||
        (_account!.lastSyncError == SyncErrorCode.networkUnavailable) ||
        _account!.isOnline == false) {
      status = overviews.isEmpty
          ? GroupControllerStatus.error
          : GroupControllerStatus.offline;
    } else if (overviews.isEmpty) {
      status = GroupControllerStatus.empty;
    } else {
      status = GroupControllerStatus.ready;
    }

    if (_disposed || revision != _derivationRevision) return;
    await _emitState(
      _state.copyWith(
        status: status,
        groups: List<GroupOverviewState>.unmodifiable(overviews),
        lastUpdated: _lastUpdated,
        isRefreshing: _isRefreshing,
        linkableHabitIds: Set<String>.unmodifiable(linkableHabitIds),
      ),
    );
  }

  Future<LocalLinkedCheckInStatus> _localStatus(
    GroupLink? link,
    LocalDate? activeJoinedDate,
  ) async {
    if (link == null) return const LocalLinkedCheckInStatus.unlinked();
    final habit = _localHabits!
        .where((item) => item.id == link.habitId)
        .firstOrNull;
    if (habit == null ||
        !habit.isActive ||
        habit.habitKind == HabitKind.reflection) {
      return LocalLinkedCheckInStatus.relinkNeeded(link.habitId);
    }
    final today = _clock.todayLocalDate();
    final dates = _localCheckIns!
        .where(
          (checkIn) =>
              checkIn.habitId == link.habitId &&
              activeJoinedDate != null &&
              checkIn.localDate >= activeJoinedDate,
        )
        .map((checkIn) => checkIn.localDate)
        .toSet();
    return LocalLinkedCheckInStatus.active(
      habitId: link.habitId,
      activeDates: dates,
      completedToday: dates.contains(today),
      completedThisWeek: dates
          .where((date) => date >= today.isoWeekMonday() && date <= today)
          .length,
    );
  }

  Future<void> _emitState(GroupControllerState next) async {
    if (_disposed) return;
    _state = next;
    _states.add(next);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _derivationRevision++;
    _refreshGeneration++;
    _cache.invalidateGeneration();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _states.close();
  }
}
