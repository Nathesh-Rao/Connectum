import 'dart:convert';
import 'dart:typed_data';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/api/api_client.dart';
import 'package:connectum/data/models/identity_info.dart';
import 'package:connectum/data/repositories/auth_repository.dart';
import 'package:connectum/data/repositories/session_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _trustA = 'trust-token-for-a';
const _trustB = 'trust-token-for-b';

Map<String, dynamic> _signedIn({String? trust}) => {
  'token': 'identity-token',
  'expiresTs': 4102444800000,
  'identity': {'connectumId': 'CID'},
  'enterprises': [
    {
      'enterprise': 'ENT1',
      'name': 'Org One',
      'username': 'user1',
      'category': 'staff',
      'status': 'active',
    },
  ],
  'trust': ?trust,
};

class _Call {
  _Call(this.path, this.body, this.bearer);

  final String path;
  final Map<String, dynamic> body;
  final String? bearer;
}

/// Answers by path from a queue (the last answer repeats) and records every
/// request. An answer is `{ok:true,data}` or, with a status, an error.
class _Server implements HttpClientAdapter {
  final answers = <String, List<Object>>{};
  final calls = <_Call>[];

  void on(String path, Object answer) =>
      (answers[path] ??= <Object>[]).add(answer);

  List<_Call> to(String path) => [
    for (final c in calls)
      if (c.path == path) c,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final raw = options.data;
    calls.add(
      _Call(
        options.path,
        raw is Map ? raw.cast<String, dynamic>() : <String, dynamic>{},
        options.headers['Authorization'] as String?,
      ),
    );
    final queue = answers[options.path] ?? const [<String, dynamic>{}];
    final index = to(options.path).length - 1;
    final answer = queue[index < queue.length ? index : queue.length - 1];
    final status = answer is _Fail ? answer.status : 200;
    final body = answer is _Fail
        ? {
            'ok': false,
            'error': {
              'code': answer.code,
              'message': answer.message,
              'retryAfter': ?answer.retryAfter,
            },
          }
        : {'ok': true, 'data': answer};
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Fail {
  _Fail(this.status, this.code, this.message, {this.retryAfter});

  final int status;
  final String code;
  final String message;
  final int? retryAfter;
}

class _Session implements SessionRepository {
  final signedIn = <Map<String, Object?>>[];
  int cleared = 0;

  @override
  Future<bool> Function(String enterprise)? silentRelogin;

  @override
  Future<void> signIn({
    required String orgId,
    required String userId,
    required String token,
    int? expiresTs,
    String? orgName,
    String? userName,
  }) async {
    signedIn.add({'orgId': orgId, 'userId': userId, 'token': token});
  }

  @override
  Future<void> leaveCurrent({required bool endOnServer}) async {}

  @override
  Future<void> clearConnectTarget() async => cleared++;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Rig {
  _Rig() {
    FlutterSecureStorage.setMockInitialValues({});
    store = SessionStore(storage: const FlutterSecureStorage());
    api = ApiClient(
      store,
      dio: Dio(BaseOptions(baseUrl: 'http://dev.test/api/sd'))
        ..httpClientAdapter = server,
      retryDelays: const [Duration(milliseconds: 1)],
    );
    auth = AuthRepository(api, store, session);
  }

  final server = _Server();
  final session = _Session();
  late final SessionStore store;
  late final ApiClient api;
  late final AuthRepository auth;
}

void main() {
  group('sign-in with the code', () {
    test('unticked sends no remember and stores nothing', () async {
      final r = _Rig();
      r.server.on('/login/verify', _signedIn());
      await r.auth.verifyLogin('A@B.co', '123456');
      final body = r.server.to('/login/verify').single.body;
      expect(body.containsKey('remember'), isFalse);
      expect(body['deviceId'], isA<String>());
      expect(body['deviceId'], isNotEmpty);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });

    test('ticked sends a real boolean true and stores per email', () async {
      final r = _Rig();
      r.server.on('/login/verify', _signedIn(trust: _trustA));
      await r.auth.verifyLogin(' A@B.co ', '123456', shouldRemember: true);
      final body = r.server.to('/login/verify').single.body;
      expect(body['remember'], isA<bool>());
      expect(body['remember'], isTrue);
      expect(await r.store.trustFor('a@b.co'), _trustA);
      expect(await r.store.trustFor('A@B.CO'), _trustA);
    });

    test('a sign-in without the tick deletes the stored token', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/verify', _signedIn());
      await r.auth.verifyLogin('a@b.co', '123456');
      expect(await r.store.trustFor('a@b.co'), isNull);
    });

    test('two emails keep separate tokens', () async {
      final r = _Rig();
      r.server.on('/login/verify', _signedIn(trust: _trustA));
      r.server.on('/login/verify', _signedIn(trust: _trustB));
      await r.auth.verifyLogin('a@b.co', '1', shouldRemember: true);
      await r.auth.verifyLogin('c@d.co', '2', shouldRemember: true);
      expect(await r.store.trustFor('a@b.co'), _trustA);
      expect(await r.store.trustFor('c@d.co'), _trustB);
      r.server.on('/login/verify', _signedIn());
      await r.auth.verifyLogin('a@b.co', '3');
      expect(await r.store.trustFor('a@b.co'), isNull);
      expect(await r.store.trustFor('c@d.co'), _trustB);
    });

    test('a trust value that is not a string is ignored', () async {
      final r = _Rig();
      r.server.on('/login/verify', {..._signedIn(), 'trust': 12345});
      await r.auth.verifyLogin('a@b.co', '1', shouldRemember: true);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });
  });

  group('sign-in with the password', () {
    test('behaves the same: unticked, then ticked', () async {
      final r = _Rig();
      r.server.on('/login/password', _signedIn());
      await r.auth.loginWithPassword('a@b.co', 'Pw-123456');
      expect(
        r.server.to('/login/password').single.body.containsKey('remember'),
        isFalse,
      );
      expect(await r.store.trustFor('a@b.co'), isNull);

      r.server.on('/login/password', _signedIn(trust: _trustA));
      await r.auth.loginWithPassword(
        'a@b.co',
        'Pw-123456',
        shouldRemember: true,
      );
      final body = r.server.to('/login/password').last.body;
      expect(body['remember'], isTrue);
      expect(body['deviceId'], isNotEmpty);
      expect(await r.store.trustFor('a@b.co'), _trustA);

      r.server.on('/login/password', _signedIn());
      await r.auth.loginWithPassword('a@b.co', 'Pw-123456');
      expect(await r.store.trustFor('a@b.co'), isNull);
    });
  });

  group('login/start', () {
    test('sends the stored token and, when trusted, signs in', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/start', {'trusted': true, ..._signedIn()});
      final result = await r.auth.startLogin('A@b.co');
      expect(result.kind, LoginStartKind.trusted);
      expect(r.server.to('/login/start').single.body['trust'], _trustA);
      final identity = r.store.identity.value!;
      expect(identity.token, 'identity-token');
      expect(identity.enterprises.single.enterprise, 'ENT1');
      expect(await r.store.trustFor('a@b.co'), _trustA);
    });

    test('with no stored token sends no trust', () async {
      final r = _Rig();
      r.server.on('/login/start', {'sent': true});
      final result = await r.auth.startLogin('a@b.co');
      expect(result.kind, LoginStartKind.codeSent);
      expect(
        r.server.to('/login/start').single.body.containsKey('trust'),
        false,
      );
    });

    test('sent:true deletes the token and goes on with the code', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/start', {'sent': true});
      final result = await r.auth.startLogin('a@b.co');
      expect(result.kind, LoginStartKind.codeSent);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });

    test('a made-up token is ignored without an error', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', 'made-up');
      r.server.on('/login/start', {'sent': true});
      await expectLater(r.auth.startLogin('a@b.co'), completes);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });

    test('a rate limit keeps the token and is an error', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on(
        '/login/start',
        _Fail(429, 'rate_limited', 'Too many tries.', retryAfter: 40),
      );
      await expectLater(
        r.auth.startLogin('a@b.co'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', 'Too many tries.')
              .having((e) => e.retryAfterSeconds, 'wait', 40),
        ),
      );
      expect(await r.store.trustFor('a@b.co'), _trustA);
    });

    test('isRemembered says whether a token is held', () async {
      final r = _Rig();
      expect(await r.auth.isRemembered('a@b.co'), isFalse);
      await r.store.saveTrust('a@b.co', _trustA);
      expect(await r.auth.isRemembered(' A@B.co'), isTrue);
    });
  });

  group('sign-up', () {
    test('sends no remember and stores no token', () async {
      final r = _Rig();
      r.server.on('/register/verify', _signedIn());
      await r.auth.verifyRegister('a@b.co', '123456');
      final body = r.server.to('/register/verify').single.body;
      expect(body.containsKey('remember'), isFalse);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });
  });

  group('sign-out, expiry and passwords', () {
    test(
      'a normal sign out keeps the token and the next start sends it',
      () async {
        final r = _Rig();
        await r.store.saveIdentity(
          const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []),
        );
        await r.store.saveTrust('a@b.co', _trustA);
        await r.store.saveTrust('c@d.co', _trustB);
        await r.auth.signOutIdentity();
        expect(r.store.identity.value, isNull);
        expect(await r.store.trustFor('a@b.co'), _trustA);
        expect(await r.store.trustFor('c@d.co'), _trustB);

        r.server.on('/login/start', {'trusted': true, ..._signedIn()});
        final result = await r.auth.startLogin('A@B.co');
        expect(result.kind, LoginStartKind.trusted);
        expect(r.server.to('/login/start').single.body['trust'], _trustA);
      },
    );

    test('the choice lives in one constant', () {
      expect(SessionStore.shouldForgetDeviceOnSignOut, isFalse);
    });

    test(
      'a deleteAll-style wipe of the session keys keeps the token',
      () async {
        final r = _Rig();
        await r.store.saveIdentity(
          const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []),
        );
        await r.store.saveTrust('a@b.co', _trustA);
        await r.store.clear();
        await r.store.clearIdentity();
        await r.store.forgetDeviceOnSignOut();
        expect(await r.store.trustFor('a@b.co'), _trustA);
      },
    );

    test('forget this device removes every token', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      await r.store.saveTrust('c@d.co', _trustB);
      await r.store.clearAllTrust('forget this device');
      expect(await r.store.trustFor('a@b.co'), isNull);
      expect(await r.store.trustFor('c@d.co'), isNull);
    });

    test('every deletion says why in the log, never the token', () async {
      final r = _Rig();
      final lines = <String>[];
      AppLog.sink = lines.add;
      addTearDown(() => AppLog.sink = null);
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/start', {'sent': true});
      await r.auth.startLogin('a@b.co');
      await r.store.saveTrust('a@b.co', _trustA);
      await r.store.clearAllTrust('forget this device');
      final text = lines.join('\n');
      expect(text, contains('login/start sent trust: yes'));
      expect(text, contains('login/start answer: sent: true'));
      expect(text, contains('trust deleted (sent:true)'));
      expect(text, contains('trust deleted (forget this device)'));
      expect(text, isNot(contains(_trustA)));
      expect(text, isNot(contains('a@b.co')));
    });

    test('a session that ended by itself keeps the token', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []),
      );
      await r.store.saveTrust('a@b.co', _trustA);
      await r.store.clear();
      await r.store.clearIdentity();
      expect(await r.store.trustFor('a@b.co'), _trustA);
    });

    test('changing the password deletes this account\'s token', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []),
      );
      await r.store.saveTrust('a@b.co', _trustA);
      await r.store.saveTrust('c@d.co', _trustB);
      r.server.on('/account/password/set', <String, dynamic>{});
      await r.auth.setPassword('123456', 'New-Pass-123');
      expect(await r.store.trustFor('a@b.co'), isNull);
      expect(await r.store.trustFor('c@d.co'), _trustB);
    });

    test('resetting the password deletes the token', () async {
      final r = _Rig();
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/password/reset', _signedIn());
      await r.auth.passwordReset('a@b.co', '123456', 'New-Pass-123');
      expect(await r.store.trustFor('a@b.co'), isNull);
    });
  });

  group('sessions', () {
    test('entering an organisation says it is a phone', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 'idt', email: 'a@b.co', enterprises: []),
      );
      r.server.on('/enter', {
        'token': 'org-token',
        'enterprise': 'ENT1',
        'user': {'username': 'user1'},
      });
      await r.auth.enter('ENT1');
      final body = r.server.to('/enter').single.body;
      expect(body['client'], 'mobile');
      expect(body['enterprise'], 'ENT1');
      expect(body['deviceId'], isNotEmpty);
    });

    test('a silent re-login enters the same enterprise', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 'old', email: 'a@b.co', enterprises: []),
      );
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/start', {'trusted': true, ..._signedIn()});
      r.server.on('/enter', {
        'token': 'org-token',
        'enterprise': 'ENT1',
        'user': {'username': 'user1'},
      });
      r.session.signedIn.clear();
      final isBack = await r.auth.silentRelogin('ENT1');
      expect(isBack, isTrue);
      expect(r.server.to('/login/start').single.body['trust'], _trustA);
      expect(r.server.to('/enter').single.body['client'], 'mobile');
      expect(r.session.signedIn.single['orgId'], 'ENT1');
    });

    test('a silent re-login does nothing without a token', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 'old', email: 'a@b.co', enterprises: []),
      );
      expect(await r.auth.silentRelogin('ENT1'), isFalse);
      expect(r.server.calls, isEmpty);
    });

    test('a silent re-login with a dead token drops it, no UI', () async {
      final r = _Rig();
      await r.store.saveIdentity(
        const IdentityInfo(token: 'old', email: 'a@b.co', enterprises: []),
      );
      await r.store.saveTrust('a@b.co', _trustA);
      r.server.on('/login/start', {'sent': true});
      expect(await r.auth.silentRelogin('ENT1'), isFalse);
      expect(r.server.to('/login/start'), hasLength(1));
      expect(r.server.to('/enter'), isEmpty);
      expect(await r.store.trustFor('a@b.co'), isNull);
    });
  });
}
