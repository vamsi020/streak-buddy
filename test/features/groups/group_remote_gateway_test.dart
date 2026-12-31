import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/groups/data/group_remote_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

supabase.SupabaseClient _client(http.Client transport) =>
    supabase.SupabaseClient(
      'https://example.supabase.co',
      'anon-placeholder',
      httpClient: transport,
      authOptions: const supabase.AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: supabase.AuthFlowType.implicit,
      ),
    );

http.Response _response(
  Object body, {
  int status = 200,
  http.BaseRequest? request,
}) => http.Response(
  jsonEncode(body),
  status,
  request: request,
  headers: const {'content-type': 'application/json'},
);

void main() {
  final date = LocalDate(2026, 12, 30);
  final requests = <GroupRpcRequest>[
    CreateHabitGroupRequest(
      key: 'device-key',
      name: 'Morning Crew',
      title: 'Morning Run',
      frequency: GroupFrequency.daily,
      target: 7,
      habitId: 'habit-private',
      localDate: date,
    ),
    JoinHabitGroupRequest(
      key: 'device-key',
      code: 'ABCD2345',
      habitId: 'habit-private',
      localDate: date,
    ),
    const SetHabitGroupLinkRequest(
      key: 'device-key',
      groupId: 'group-id',
      habitId: 'habit-private',
    ),
    LeaveHabitGroupRequest(
      key: 'device-key',
      groupId: 'group-id',
      localDate: date,
    ),
    UpdateHabitGroupRequest(
      key: 'device-key',
      groupId: 'group-id',
      name: 'Morning Crew',
      title: 'Morning Run',
    ),
    const CreateHabitGroupInviteRequest(key: 'device-key', groupId: 'group-id'),
    const RevokeHabitGroupInviteRequest(key: 'device-key', code: 'ABCD2345'),
  ];

  for (final request in requests) {
    test('invokes ${request.rpcName} with frozen wire params', () async {
      late http.Request captured;
      final gateway = SupabaseGroupRemoteGateway(
        _client(
          MockClient((http.Request incoming) async {
            captured = incoming;
            return _response(<String, Object?>{'ok': true}, request: incoming);
          }),
        ),
      );
      switch (request) {
        case CreateHabitGroupRequest():
          await gateway.createHabitGroup(request);
        case JoinHabitGroupRequest():
          await gateway.joinHabitGroup(request);
        case SetHabitGroupLinkRequest():
          await gateway.setHabitGroupLink(request);
        case LeaveHabitGroupRequest():
          await gateway.leaveHabitGroup(request);
        case UpdateHabitGroupRequest():
          await gateway.updateHabitGroup(request);
        case CreateHabitGroupInviteRequest():
          await gateway.createHabitGroupInvite(request);
        case RevokeHabitGroupInviteRequest():
          await gateway.revokeHabitGroupInvite(request);
        default:
          fail('unexpected request');
      }
      expect(captured.url.path, endsWith('/rpc/${request.rpcName}'));
      expect(jsonDecode(captured.body), request.toJson());
    });
  }

  test('groups_pull uses key and frozen response parser', () async {
    const response = GroupsPullResponse([]);
    final gateway = SupabaseGroupRemoteGateway(
      _client(
        MockClient((request) async {
          expect(request.url.path, endsWith('/rpc/groups_pull'));
          expect(jsonDecode(request.body), {'key': 'device-key'});
          return _response(response.toJson(), request: request);
        }),
      ),
    );
    expect(
      await gateway.groupsPull(const GroupsPullRequest(key: 'device-key')),
      response,
    );
  });

  for (final code in <String>{
    ...GroupErrorCode.all,
    SyncErrorCode.authRequired,
    SyncErrorCode.accountMerged,
    SyncErrorCode.deviceKeyNotBound,
    SyncErrorCode.invalidPayload,
    SyncErrorCode.internalError,
    SyncErrorCode.invalidToken,
  }) {
    test('maps $code to sanitized GroupException', () async {
      final gateway = SupabaseGroupRemoteGateway(
        _client(
          MockClient(
            (request) async => _response(
              <String, Object?>{
                'message': '$code secret@example.com eyJhbGciOiJ.token',
                'code': 'P0001',
              },
              status: 400,
              request: request,
            ),
          ),
        ),
      );
      await expectLater(
        gateway.groupsPull(const GroupsPullRequest(key: 'device-key')),
        throwsA(
          isA<GroupException>()
              .having((error) => error.code, 'code', code)
              .having(
                (error) => error.message,
                'message',
                isNot(contains('secret@example.com')),
              ),
        ),
      );
    });
  }

  test('join maps committed 200 error envelope to GroupException', () async {
    final gateway = SupabaseGroupRemoteGateway(
      _client(
        MockClient(
          (request) async => _response(<String, Object?>{
            'ok': false,
            'error_code': GroupErrorCode.inviteNotFound,
          }, request: request),
        ),
      ),
    );
    await expectLater(
      gateway.joinHabitGroup(requests[1] as JoinHabitGroupRequest),
      throwsA(
        isA<GroupException>()
            .having(
              (error) => error.code,
              'code',
              GroupErrorCode.inviteNotFound,
            )
            .having(
              (error) => error.message,
              'message',
              'That invite could not be found.',
            ),
      ),
    );
  });

  test('join rejects unknown committed error envelope safely', () async {
    final gateway = SupabaseGroupRemoteGateway(
      _client(
        MockClient(
          (request) async => _response(<String, Object?>{
            'ok': false,
            'error_code': 'sensitive_server_detail',
          }, request: request),
        ),
      ),
    );
    await expectLater(
      gateway.joinHabitGroup(requests[1] as JoinHabitGroupRequest),
      throwsA(
        isA<GroupException>()
            .having((error) => error.code, 'code', SyncErrorCode.invalidPayload)
            .having(
              (error) => error.message,
              'message',
              'The group request could not be accepted.',
            ),
      ),
    );
  });

  test('malformed mutation response uses sanitized mapping', () async {
    final gateway = SupabaseGroupRemoteGateway(
      _client(
        MockClient(
          (request) async => _response(
            'sensitive@example.com eyJhbGciOiJ.token',
            request: request,
          ),
        ),
      ),
    );
    await expectLater(
      gateway.createHabitGroup(requests.first as CreateHabitGroupRequest),
      throwsA(
        isA<GroupException>()
            .having((error) => error.code, 'code', SyncErrorCode.invalidPayload)
            .having(
              (error) => error.message,
              'message',
              'The group request could not be accepted.',
            )
            .having(
              (error) => error.message,
              'message',
              isNot(contains('eyJ')),
            ),
      ),
    );
  });

  test(
    'maps network failures and unavailable gateway without network',
    () async {
      final gateway = SupabaseGroupRemoteGateway(
        _client(MockClient((_) async => throw const SocketException('secret'))),
      );
      await expectLater(
        gateway.groupsPull(const GroupsPullRequest(key: 'device-key')),
        throwsA(
          isA<GroupException>().having(
            (error) => error.code,
            'code',
            SyncErrorCode.networkUnavailable,
          ),
        ),
      );
      await expectLater(
        const UnavailableGroupRemoteGateway().groupsPull(
          const GroupsPullRequest(key: 'device-key'),
        ),
        throwsA(isA<CloudUnavailableException>()),
      );
    },
  );
}
