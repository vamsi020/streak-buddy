import 'dart:async';

import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/features/groups/data/group_remote_gateway.dart';

final class FakeGroupRemoteGateway implements GroupRemoteGateway {
  final List<GroupRpcRequest> requests = [];
  GroupsPullResponse pullResponse = const GroupsPullResponse([]);
  Object? nextError;
  Completer<void>? pullGate;

  @override
  Future<Map<String, Object?>> createHabitGroup(
    CreateHabitGroupRequest request,
  ) => _mutation(request);
  @override
  Future<Map<String, Object?>> joinHabitGroup(JoinHabitGroupRequest request) =>
      _mutation(request);
  @override
  Future<Map<String, Object?>> setHabitGroupLink(
    SetHabitGroupLinkRequest request,
  ) => _mutation(request);
  @override
  Future<Map<String, Object?>> leaveHabitGroup(
    LeaveHabitGroupRequest request,
  ) => _mutation(request);
  @override
  Future<Map<String, Object?>> updateHabitGroup(
    UpdateHabitGroupRequest request,
  ) => _mutation(request);
  @override
  Future<Map<String, Object?>> createHabitGroupInvite(
    CreateHabitGroupInviteRequest request,
  ) => _mutation(request);
  @override
  Future<Map<String, Object?>> revokeHabitGroupInvite(
    RevokeHabitGroupInviteRequest request,
  ) => _mutation(request);
  @override
  Future<GroupsPullResponse> groupsPull(GroupsPullRequest request) async {
    requests.add(request);
    final error = nextError;
    nextError = null;
    if (error != null) throw error;
    final gate = pullGate;
    if (gate != null) await gate.future;
    return pullResponse;
  }

  Future<Map<String, Object?>> _mutation(GroupRpcRequest request) async {
    requests.add(request);
    final error = nextError;
    nextError = null;
    if (error != null) throw error;
    return <String, Object?>{'ok': true};
  }
}
