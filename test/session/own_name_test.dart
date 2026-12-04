import 'dart:convert';
import 'dart:typed_data';

import 'package:connectum/data/api/api_client.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/profile_photo/profile_photo_picker.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/chats/chats.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/new_chat_controller.dart';
import 'package:connectum/features/home_shell/home_shell_controller.dart';
import 'package:connectum/data/models/identity_info.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:connectum/features/conversation/models/chat_names.dart';
import 'package:connectum/features/profile/profile_controller.dart';
import 'package:connectum/features/profile_status/profile_status_controller.dart';
import 'package:connectum/features/workspace/workspace_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../profile/profile_fakes.dart' show FakeAvatars;

const _account = IdentityInfo(
  token: 'identity-token',
  email: 'a@b.co',
  enterprises: [],
  name: 'account_name',
  username: 'account_user',
);

class _Server implements HttpClientAdapter {
  Map<String, dynamic> data = {};
  bool isDown = false;
  final paths = <String>[];

  int count(String path) => paths.where((p) => p == path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    return ResponseBody.fromString(
      jsonEncode(
        isDown
            ? {
                'ok': false,
                'error': {'code': 'server', 'message': ''},
              }
            : {'ok': true, 'data': data},
      ),
      isDown ? 500 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _SignIn extends Fake implements SessionRepository {
  _SignIn(this.store);

  @override
  final SessionStore store;

  @override
  Future<void> signIn({
    required String orgId,
    required String userId,
    required String token,
    int? expiresTs,
    String? orgName,
    String? userName,
  }) => store.save(
    SessionInfo(orgId: orgId, userId: userId, userName: userName),
    token,
  );

  @override
  Future<void> leaveCurrent({required bool endOnServer}) => store.clear();
}

class _Rig {
  _Rig([Map<String, String> stored = const {}]) {
    FlutterSecureStorage.setMockInitialValues({...stored});
    api = ApiClient(
      store,
      dio: Dio(BaseOptions(baseUrl: 'http://dev.test/api/sd'))
        ..httpClientAdapter = server,
      retryDelays: const [],
    );
    sessions = OrgSessionRepository(api, store, now: () => clock);
    store.identity.value = _account;
  }

  final server = _Server();
  final store = SessionStore(storage: const FlutterSecureStorage());
  DateTime clock = DateTime(2026, 12, 4, 10);
  late final ApiClient api;
  late final OrgSessionRepository sessions;

  Future<void> enterAs(String user, {String? name, String org = 'ENT1'}) =>
      store.save(
        SessionInfo(orgId: org, userId: user, userName: name),
        'token-$org',
      );

  void answers(String? name, {String user = 'org_user'}) => server.data = {
    'mode': 'strict',
    'user': {'username': user, 'name': ?name},
  };

  /// What a restart of the app reads back.
  Future<SessionStore> reload() async {
    final next = SessionStore(storage: const FlutterSecureStorage())
      ..identity.value = _account;
    await next.load();
    return next;
  }
}

class _AppDatabase extends Fake implements AppDatabase {}

class _CommandRepository extends Fake implements CommandRepository {}

class _EnterpriseSwitcherController extends Fake
    implements EnterpriseSwitcherController {}

class _FeedRepository extends Fake implements FeedRepository {}

class _FormOptionsRepository extends Fake implements FormOptionsRepository {}

class _HomeShellController extends Fake implements HomeShellController {}

class _MarksRepository extends Fake implements MarksRepository {}

class _MessageRepository extends Fake implements MessageRepository {}

class _NewChatController extends Fake implements NewChatController {}

class _PeopleProfiles extends Fake implements PeopleProfiles {}

class _PresenceRepository extends Fake implements PresenceRepository {}

class _ProfilePhotoPicker extends Fake implements ProfilePhotoPicker {}

class _ProfilePhotoRepository extends Fake implements ProfilePhotoRepository {}

class _ProfileRepository extends Fake implements ProfileRepository {}

class _QrRepository extends Fake implements QrRepository {}

class _SessionRepository extends Fake implements SessionRepository {}

class _SubmissionRepository extends Fake implements SubmissionRepository {}

class _TicketRepository extends Fake implements TicketRepository {}

class _WorkspaceRepository extends Fake implements WorkspaceRepository {}

class _Conversations extends Fake implements ConversationRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('enter stores user.name and it wins over the account name', () async {
    final r = _Rig();
    r.server.data = {
      'token': 'ent-token',
      'enterprise': 'ENT1',
      'user': {'username': 'org_user', 'name': 'Org Person'},
    };
    await AuthRepository(r.api, r.store, _SignIn(r.store)).enter('ENT1');
    expect(r.store.myDisplayName, 'Org Person');
    expect(r.store.myHandle, 'org_user');
    expect((await r.reload()).myDisplayName, 'Org Person');
  });

  test('setup/verify stores the name of the session inside it', () async {
    final r = _Rig();
    r.server.data = {
      'token': 'identity-token',
      'enterprise': 'ENT2',
      'name': 'New Org',
      'identity': {'name': 'account_name'},
      'session': {
        'token': 'ent-token',
        'enterprise': 'ENT2',
        'user': {'username': 'owner', 'name': 'Owner Person'},
      },
    };
    await AuthRepository(
      r.api,
      r.store,
      _SignIn(r.store),
    ).verifySetup('a@b.co', '123456');
    expect(r.store.myDisplayName, 'Owner Person');
  });

  test('a session stored without the name falls back down the chain', () async {
    final r = _Rig({
      'session.current': jsonEncode({'orgId': 'ENT1', 'userId': 'org_user'}),
      'token.ENT1': 't',
    });
    await r.store.load();
    expect(r.store.current.value, isNotNull);
    expect(r.store.orgUserName, isNull);
    expect(r.store.myDisplayName, 'account_name');
    r.store.identity.value = const IdentityInfo(
      token: 't',
      email: '',
      enterprises: [],
      username: 'account_user',
    );
    expect(r.store.myDisplayName, 'org_user');
    expect(r.store.myHandle, 'org_user');
    await r.store.clear();
    expect(r.store.myDisplayName, 'account_user');
    expect(r.store.myHandle, 'account_user');
  });

  test('a stored name that is not text is ignored', () async {
    final r = _Rig({
      'session.current': jsonEncode({
        'orgId': 'ENT1',
        'userId': 'org_user',
        'userName': 7,
      }),
      'token.ENT1': 't',
    });
    await r.store.load();
    expect(r.store.current.value, isNotNull);
    expect(r.store.orgUserName, isNull);
  });

  test('a refresh stores the new name without replacing the session', () async {
    final r = _Rig();
    await r.enterAs('org_user');
    var changes = 0;
    final worker = ever(r.store.current, (_) => changes++);
    r.answers('Org Person');
    await r.sessions.refresh();
    worker.dispose();
    expect(r.store.myDisplayName, 'Org Person');
    expect(changes, 0);
    expect((await r.reload()).myDisplayName, 'Org Person');
  });

  test(
    'a failed refresh, or one without a name, keeps the stored one',
    () async {
      final r = _Rig();
      await r.enterAs('org_user', name: 'Kept');
      r.server.isDown = true;
      await r.sessions.refresh();
      expect(r.store.myDisplayName, 'Kept');
      r.server.isDown = false;
      r.clock = r.clock.add(const Duration(minutes: 2));
      r.answers(null);
      await r.sessions.refresh();
      expect(r.store.myDisplayName, 'Kept');
    },
  );

  test('an answer about somebody else is not stored', () async {
    final r = _Rig();
    await r.enterAs('org_user', name: 'Kept');
    r.answers('Other', user: 'someone_else');
    await r.sessions.refresh();
    expect(r.store.myDisplayName, 'Kept');
  });

  test('refresh asks at most once in 60 seconds', () async {
    final r = _Rig();
    await r.enterAs('org_user');
    r.answers('One');
    await r.sessions.refresh();
    r.clock = r.clock.add(const Duration(seconds: 59));
    await r.sessions.refresh();
    expect(r.server.count('/session'), 1);
    r.clock = r.clock.add(const Duration(seconds: 1));
    await r.sessions.refresh();
    expect(r.server.count('/session'), 2);
    await r.enterAs('org_user', org: 'ENT2');
    await r.sessions.refresh();
    expect(r.server.count('/session'), 3);
  });

  test('a direct read gives the mode and counts for the gap', () async {
    final r = _Rig();
    await r.enterAs('org_user');
    r.answers('Org Person');
    final answer = await r.sessions.fetch();
    expect(answer.mode, 'strict');
    expect(answer.name, 'Org Person');
    await r.sessions.refresh();
    expect(r.server.count('/session'), 1);
  });

  test('the socket welcome refreshes the name', () async {
    final r = _Rig();
    await r.enterAs('org_user');
    r.answers('Org Person');
    final socket = SocketService(
      r.store,
      ConnectivityService(),
      r.api,
      sessions: r.sessions,
    );
    socket.receiveForTest('{"type":"welcome"}');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(r.store.myDisplayName, 'Org Person');
  });

  test('a switch or a sign out never carries the name over', () async {
    final r = _Rig();
    await r.enterAs('org_user');
    r.answers('First Org Name');
    await r.sessions.refresh();
    await r.enterAs('other_user', org: 'ENT2');
    expect(r.store.orgUserName, isNull);
    expect(r.store.myDisplayName, 'account_name');
    await r.store.updateUserName('Late', forToken: 'token-ENT1');
    expect(r.store.orgUserName, isNull);
    await r.store.clear();
    await r.store.updateUserName('Late', forToken: 'token-ENT2');
    expect(r.store.orgUserName, isNull);
    expect((await r.reload()).current.value, isNull);
  });

  test('"You" matches every own name, old account-name lines too', () async {
    final r = _Rig();
    await r.enterAs('org_user', name: 'Org Person');
    final mine = r.store.ownNames;
    for (final n in [
      'Org Person',
      'account_name',
      'org_user',
      'account_user',
    ]) {
      expect(ChatNames.authorOf(n, mine), ChatNames.you, reason: n);
    }
    expect(ChatNames.authorOf('somebody', mine), 'somebody');
  });

  test('profile, chats header, status screen and welcome use the organisation '
      'name and handle', () async {
    final r = _Rig();
    await r.enterAs('org_user', name: 'Org Person');
    final avatars = FakeAvatars()
      ..urls['org_user'] = 'mine.png'
      ..urls['account_user'] = 'wrong.png';

    final profile = ProfileController(
      store: r.store,
      session: _SessionRepository(),
      connectivity: ConnectivityService(),
      switcher: _EnterpriseSwitcherController(),
      qr: _QrRepository(),
      avatars: avatars,
      photos: _ProfilePhotoRepository(),
      picker: _ProfilePhotoPicker(),
    );
    expect(profile.name, 'Org Person');
    expect(profile.username, 'org_user');
    expect(profile.picture, 'mine.png');

    final chats = ChatsController(
      conversations: _Conversations(),
      messages: _MessageRepository(),
      presence: _PresenceRepository(),
      feed: _FeedRepository(),
      store: r.store,
      connectivity: ConnectivityService(),
      db: _AppDatabase(),
      shell: _HomeShellController(),
      switcher: _EnterpriseSwitcherController(),
      newChat: _NewChatController(),
      avatars: avatars,
    );
    expect(chats.profileName, 'Org Person');
    expect(chats.myName, 'Org Person');
    expect(chats.profilePicture, 'mine.png');

    final status = ProfileStatusController(
      repository: _ProfileRepository(),
      profiles: _PeopleProfiles(),
      avatars: avatars,
      store: r.store,
    );
    expect(status.name, 'Org Person');
    expect(status.username, 'org_user');

    final workspace = WorkspaceController(
      submissions: _SubmissionRepository(),
      store: r.store,
      connectivity: ConnectivityService(),
      formOptions: _FormOptionsRepository(),
      shell: null,
      commands: _CommandRepository(),
      messages: _MessageRepository(),
      marks: _MarksRepository(),
      workspace: _WorkspaceRepository(),
      tickets: _TicketRepository(),
      newTicketDetail: (_) => throw UnimplementedError(),
    );
    expect(workspace.welcome, startsWith('Welcome Org Person.'));
  });
}
