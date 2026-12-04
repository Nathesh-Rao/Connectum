import 'dart:async';

import 'package:get/get.dart';

import '../../core/routes/app_routes.dart';
import '../../core/routes/deep_link_service.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../api/api_client.dart';
import '../attachment_cache.dart';
import '../redact.dart';
import 'e2e_repository.dart';
import '../session_store.dart';
import '../../core/network/api_endpoints.dart';

class SessionRepository extends GetxService {
  SessionRepository(
    this._store,
    this._db,
    this._api,
    this._socket,
    this._attachmentCache,
    this._links,
  );

  static const replacedNotice =
      'You were signed out because this account signed in on another tab or device.';
  static const endedNotice = 'Your session has ended. Please sign in again.';
  static const expiredNotice = 'Your session expired. Please sign in again.';
  static const supersededNotice =
      'This account was opened on another device, so this one was signed out. Sign in again to use it here.';

  final SessionStore _store;
  final AttachmentCache _attachmentCache;
  final DeepLinkService _links;
  final AppDatabase _db;
  final ApiClient _api;
  final SocketService _socket;

  final loginNotice = RxnString();

  /// One silent try to enter the same enterprise again after a 401, with the
  /// remembered-device token (set by `AuthRepository.attachSilentRelogin`).
  Future<bool> Function(String enterprise)? silentRelogin;
  DateTime? _lastSilentTry;
  static const _silentRetryGap = Duration(minutes: 2);

  /// Set by a log out so the sign-in screen opens with the email filled in.
  final loginEmail = RxnString();
  final _ready = Completer<void>();

  /// Completes once the stored session has been read.
  Future<void> get ready => _ready.future;
  bool _isHandling = false;

  SessionStore get store => _store;

  @override
  Future<void> onInit() async {
    super.onInit();
    _api.unauthorized.listen(
      (_) => handleAuthFailed(canRelogin: true),
      onError: streamOnError('session_repository'),
    );
    ever(_socket.connection, (state) {
      if (state == SocketState.sessionReplaced) handleSessionReplaced();
      if (state == SocketState.authFailed) {
        handleAuthFailed(canRelogin: true);
      }
      if (state == SocketState.expired) handleAuthFailed(notice: expiredNotice);
      if (state == SocketState.superseded)
        handleAuthFailed(notice: supersededNotice);
    });
    await _store.load();
    final info = _store.current.value;
    if (info != null && info.isExpired) {
      await _store.clear();
    } else if (info != null) {
      _socket.start();
      fireAndLog('session_repository', () => _socket.sessions.refresh());
    }
    _ready.complete();
  }

  Future<void> signIn({
    required String orgId,
    required String userId,
    required String token,
    int? expiresTs,
    String? orgName,
    String? userName,
  }) async {
    await _store.save(
      SessionInfo(
        orgId: orgId,
        userId: userId,
        expiresTs: expiresTs,
        userName: userName,
      ),
      token,
    );
    await _db.insert(
      'INSERT OR REPLACE INTO organisations(org_id, user_id, name, last_active_ts) VALUES(?,?,?,?)',
      [orgId, userId, orgName, DateTime.now().millisecondsSinceEpoch],
    );
    loginNotice.value = null;
    _isHandling = false;
    AppLog.i('session', 'sign-in ok (organisation session started)');
    _socket.start();
  }

  /// Runs the `enter` flow and returns a redacted description of the answer
  /// (key names and value types only) to help settle conflict C1.
  Future<String> enter(String identityToken, String enterpriseId) async {
    final data = await _api.enter(
      identityToken,
      enterpriseId,
      await _store.deviceId(),
    );
    final user = (data['user'] as Map?) ?? {};
    await signIn(
      orgId: idText(data['enterprise'] ?? enterpriseId),
      userId: idText(user['username']),
      token: idText(data['token']),
      expiresTs: data['expiresTs'] == null ? null : intOf(data['expiresTs']),
      userName: SessionInfo.nameFrom(user['name']),
      orgName: _store.identity.value?.enterprises
          .where((e) => e.enterprise == enterpriseId)
          .map((e) => e.name)
          .firstOrNull,
    );
    return Redact.shape(Redact.value(data));
  }

  /// Leaves the current enterprise on a switch: closes its socket, asks the
  /// server to end its session (best effort, never awaited) and drops that
  /// organisation's token. Its cached rows and outbox stay (they are scoped by
  /// organisation and user) and go out when the person enters it again.
  Future<void> leaveCurrent({required bool endOnServer}) async {
    final token = _store.token;
    final info = _store.current.value;
    if (info == null) return;
    AppLog.i(
      'session',
      'organisation switch: leaving current (endOnServer=$endOnServer)',
    );
    _isHandling = true;
    await _socket.stop();
    await _db.update(
      'DELETE FROM form_choice_cache WHERE org_id = ? AND user_id = ?',
      [info.orgId, info.userId],
    );
    if (endOnServer && token != null) {
      fireAndLog(
        'session_repository',
        () => _api.post(ApiEndpoints.logout, bearer: token),
      );
    }
    await _store.clear();
  }

  /// session_replaced: this account signed in elsewhere. Cached rows and the
  /// outbox for this organisation and user are wiped.
  Future<void> handleSessionReplaced() async {
    final info = _store.current.value;
    if (_isHandling || info == null) return;
    AppLog.w('session', 'session_replaced: local data wiped, back to login');
    _isHandling = true;
    await _socket.stop();
    await _db.wipeScope(info.orgId, info.userId);
    await _store.deleteValue(
      E2eRepository.noticeKeyFor(info.orgId, info.userId),
    );
    await _attachmentCache.clear();
    await WebDataCleaner.clear();
    await _links.clear();
    await _store.clear();
    _goToLogin(replacedNotice);
  }

  /// Expired token or handshake failure: the token goes, the cached rows and
  /// the outbox stay and flush after the next login to the same org and user.
  ///
  /// With [canRelogin] (a 401 or a handshake error, never a superseded or
  /// replaced session) and a remembered-device token, one silent sign-in is
  /// tried first, at most once in two minutes; if it works the person never
  /// sees the sign-in screen.
  Future<void> handleAuthFailed({
    String notice = endedNotice,
    bool canRelogin = false,
  }) async {
    final info = _store.current.value;
    if (_isHandling || info == null) return;
    AppLog.w('session', 'auth failed or expired: token cleared, back to login');
    _isHandling = true;
    await _socket.stop();
    await _store.clear();
    if (canRelogin && await _trySilentRelogin(info.orgId)) return;
    _goToLogin(notice);
  }

  Future<bool> _trySilentRelogin(String orgId) async {
    final relogin = silentRelogin;
    final last = _lastSilentTry;
    final now = DateTime.now();
    if (relogin == null ||
        (last != null && now.difference(last) < _silentRetryGap)) {
      return false;
    }
    _lastSilentTry = now;
    final isBack = await relogin(orgId);
    AppLog.i('session', 'silent re-login ${isBack ? 'ok' : 'not possible'}');
    return isBack;
  }

  Future<void> signOut() async {
    final info = _store.current.value;
    if (info == null) return;
    AppLog.i('session', 'sign-out (organisation)');
    _isHandling = true;
    try {
      await _api.logout();
    } catch (e, st) {
      AppLog.e('session_repository', e, st);
    }
    await _socket.stop();
    await _db.wipeScope(info.orgId, info.userId);
    await _store.deleteValue(
      E2eRepository.noticeKeyFor(info.orgId, info.userId),
    );
    await _attachmentCache.clear();
    await WebDataCleaner.clear();
    await _links.clear();
    await _store.clear();
    _goToLogin(null);
  }

  /// Drops a link waiting to be confirmed (an account sign out).
  Future<void> clearConnectTarget() => _links.clear();

  Future<int> unsentCount() => _db.unsentCount();

  /// The person's own log out. Ends both server sessions (best effort, a
  /// failure never blocks), stops the socket, drops the organisation token and
  /// the account session, and wipes every cached row and the outbox. The
  /// remembered-device tokens stay (`SessionStore.shouldForgetDeviceOnSignOut`).
  /// Kept: the encryption keys and key pins and the device id. The people and screens behind it read from the stores, which
  /// are emptied here, so nothing stale is left for the next sign-in.
  Future<void> logOut({required String notice}) async {
    AppLog.i('session', 'log out (account)');
    _isHandling = true;
    final email = _store.identity.value?.email;
    final info = _store.current.value;
    if (info != null) {
      await _store.deleteValue(
        E2eRepository.noticeKeyFor(info.orgId, info.userId),
      );
    }
    final orgToken = _store.token;
    final identityToken = _store.identity.value?.token;
    await Future.wait([
      for (final token in [orgToken, identityToken])
        if (token != null)
          _api
              .post(ApiEndpoints.logout, bearer: token)
              .timeout(const Duration(seconds: 3))
              .then(
                (_) {},
                onError: (Object e, StackTrace st) =>
                    AppLog.w('session_repository', 'logout ${e.runtimeType}'),
              ),
    ]);
    await _socket.stop();
    await _db.wipeAll();
    await _attachmentCache.clear();
    await WebDataCleaner.clear();
    await _links.clear();
    await _store.clear();
    await _store.clearIdentity();
    await _store.forgetDeviceOnSignOut();
    loginEmail.value = email;
    _goToLogin(notice);
  }

  void _goToLogin(String? notice) {
    loginNotice.value = notice;
    Get.offAllNamed(AppRoutes.authentication);
  }
}
