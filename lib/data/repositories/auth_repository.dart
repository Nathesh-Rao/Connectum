import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import '../api/api_client.dart';
import '../session_store.dart';
import 'session_repository.dart';
import '../../core/network/api_endpoints.dart';

enum LoginStartKind { codeSent, trusted, throttled }

class LoginStart {
  const LoginStart(this.kind, {this.retryAfter = 0, this.expiresInSec = 300});

  final LoginStartKind kind;
  final int retryAfter;
  final int expiresInSec;
}

/// The account needs a step the mobile app does not support (2FA or a
/// forced password change).
class UnsupportedStep implements Exception {
  const UnsupportedStep(this.reasons);

  final List<String> reasons;
}

/// The answer of `password/check`: the server's own words when the password
/// does not meet its rules (8 to 128 characters).
class PasswordCheck {
  const PasswordCheck({required this.isOk, this.message = ''});

  final bool isOk;
  final String message;
}

class SetupResult {
  const SetupResult(this.enterpriseId, this.name);

  final String enterpriseId;
  final String name;
}

class EnterpriseHit {
  const EnterpriseHit(this.id, this.name, this.city);

  final String id;
  final String name;
  final String city;
}

class AuthRepository extends GetxService {
  AuthRepository(this._api, this._store, this._session);

  final ApiClient _api;
  final SessionStore _store;
  final SessionRepository _session;

  /// Hands the session repository the silent re-entry it may try once when a
  /// session ends by itself (see [silentRelogin]).
  void attachSilentRelogin() => _session.silentRelogin = silentRelogin;

  String _identityToken() {
    final token = _store.identity.value?.token;
    if (token == null) throw const ApiException('unauthenticated', '');
    return token;
  }

  // ---- sign in ----------------------------------------------------------------

  Future<LoginStart> startLogin(String email) async {
    final trust = await _store.trustFor(email);
    try {
      return await _startLogin(email, trust);
    } on ApiException catch (e) {
      const keep = {
        'no_account',
        'rate_limited',
        'invalid',
        'network',
        'bad_response',
      };
      if (trust == null || keep.contains(e.code)) rethrow;
      // A trusted start the server refused goes on with a code. The token is
      // only deleted when the server answers `sent:true`.
      AppLog.d('trust', 'login/start with trust refused (${e.code})');
      return _startLogin(email, null);
    }
  }

  /// True when a trust token is stored for this email (the sign-in screen's
  /// "You're remembered on this device." hint). The token is never exposed.
  Future<bool> isRemembered(String email) async {
    final isHeld = (await _store.trustFor(email))?.isNotEmpty ?? false;
    AppLog.d(
      'trust',
      'trust: stored for this e-mail: ${isHeld ? 'yes' : 'no'}',
    );
    return isHeld;
  }

  Future<LoginStart> _startLogin(String email, String? trust) async {
    AppLog.d(
      'trust',
      'login/start sent trust: ${trust == null ? 'no' : 'yes'}',
    );
    final data = await _api.post(
      ApiEndpoints.loginStart,
      body: {'email': email, 'trust': ?trust},
      shouldRetry: true,
    );
    if (data['trusted'] == true && data['token'] != null) {
      AppLog.d('trust', 'login/start answer: trusted: true');
      await _acceptIdentity(data, email);
      return const LoginStart(LoginStartKind.trusted);
    }
    AppLog.d(
      'trust',
      'login/start answer: ${data['sent'] == false ? 'sent: false' : 'sent: true'}',
    );
    // A token that did not sign in is no longer valid (expired, made up, the
    // password changed): forget it and go on with the code. Not an error.
    if (trust != null && data['sent'] != false) {
      await _store.clearTrust(email, 'sent:true');
    }
    if (data['sent'] == false) {
      return LoginStart(
        LoginStartKind.throttled,
        retryAfter: intOf(data['retryAfter']),
      );
    }
    return LoginStart(
      LoginStartKind.codeSent,
      expiresInSec: data['expiresInSec'] == null
          ? 300
          : intOf(data['expiresInSec']),
    );
  }

  /// [shouldRemember] is the "Remember my sign-in on this device" box: the
  /// request carries `remember: true` only when it is ticked.
  Future<IdentityInfo> verifyLogin(
    String email,
    String otp, {
    bool shouldRemember = false,
  }) async {
    final data = await _api.post(
      ApiEndpoints.loginVerify,
      body: {
        'email': email,
        'otp': otp,
        'deviceId': await _store.deviceId(),
        if (shouldRemember) 'remember': true,
      },
    );
    return _finishLogin(data, email, shouldRemember: shouldRemember);
  }

  /// Password sign-in (`login/password`): the same answer, and the same path
  /// after it, as the code sign-in. A wrong or unset password is one
  /// `invalid_credentials` error; too many wrong tries is `rate_limited`.
  Future<IdentityInfo> loginWithPassword(
    String email,
    String password, {
    bool shouldRemember = false,
  }) async {
    final data = await _api.post(
      ApiEndpoints.loginPassword,
      body: {
        'email': email,
        'password': password,
        'deviceId': await _store.deviceId(),
        if (shouldRemember) 'remember': true,
      },
    );
    return _finishLogin(data, email, shouldRemember: shouldRemember);
  }

  /// A sign-in keeps the `trust` token the server gave (only when the box was
  /// ticked); a sign-in that did not tick it forgets any token held for the
  /// address, like the web.
  Future<IdentityInfo> _finishLogin(
    Map<String, dynamic> data,
    String email, {
    required bool shouldRemember,
    String reason = 'signed in without tick',
  }) async {
    final trust = data['trust'];
    if (shouldRemember && trust is String && trust.isNotEmpty) {
      await _store.saveTrust(email, trust);
    } else if (!shouldRemember) {
      await _store.clearTrust(email, reason);
    }
    return _acceptIdentity(data, email);
  }

  // ---- a password of one's own ------------------------------------------------

  /// Emails a code to the account's own email; it confirms setting or
  /// removing the password.
  Future<LoginStart> startPasswordChange() async {
    final data = await _api.post(
      ApiEndpoints.accountPasswordStart,
      bearer: _identityToken(),
    );
    if (data['sent'] == false) {
      return LoginStart(
        LoginStartKind.throttled,
        retryAfter: intOf(data['retryAfter']),
      );
    }
    return LoginStart(
      LoginStartKind.codeSent,
      expiresInSec: data['expiresInSec'] == null
          ? 300
          : intOf(data['expiresInSec']),
    );
  }

  /// Asks the server whether a password meets its rules (nothing is stored).
  /// Sent exactly as typed. A refusal is a result, not an error; anything else
  /// (no connection, a limit) throws.
  Future<PasswordCheck> passwordCheck(String password) async {
    try {
      await _api.post(ApiEndpoints.passwordCheck, body: {'password': password});
      return const PasswordCheck(isOk: true);
    } on ApiException catch (e) {
      if (e.code == 'invalid') {
        return PasswordCheck(isOk: false, message: e.message);
      }
      rethrow;
    }
  }

  /// Emails a reset code. The answer is `{sent:true}` for every address, so
  /// the caller shows the same neutral message whatever happens on the server.
  Future<void> passwordForgot(String email) async {
    await _api.post(ApiEndpoints.passwordForgot, body: {'email': email});
  }

  /// Sets a new password with the emailed code and signs the person in (the
  /// same answer as the code sign-in). Nothing is kept on a refusal, so the
  /// caller can retry with the same code.
  Future<IdentityInfo> passwordReset(
    String email,
    String otp,
    String newPassword,
  ) async {
    final data = await _api.post(
      ApiEndpoints.passwordReset,
      body: {
        'email': email,
        'otp': otp,
        'newPassword': newPassword,
        'deviceId': await _store.deviceId(),
      },
    );
    // Every device remembered before the reset is no longer trusted.
    return _finishLogin(
      data,
      email,
      shouldRemember: false,
      reason: 'password changed',
    );
  }

  Future<void> setPassword(String otp, String newPassword) async {
    await _api.post(
      ApiEndpoints.accountPasswordSet,
      body: {'otp': otp, 'newPassword': newPassword},
      bearer: _identityToken(),
    );
    await _forgetOwnTrust();
    await _rememberHasPassword(true);
  }

  Future<void> removePassword(String otp) async {
    await _api.post(
      ApiEndpoints.accountPasswordRemove,
      body: {'otp': otp},
      bearer: _identityToken(),
    );
    await _forgetOwnTrust();
    await _rememberHasPassword(false);
  }

  /// A changed, set or removed password ends every remembered device on the
  /// server; the token kept here for this account goes too.
  Future<void> _forgetOwnTrust() async {
    final email = _store.identity.value?.email;
    if (email != null && email.isNotEmpty) {
      await _store.clearTrust(email, 'password changed');
    }
  }

  Future<void> _rememberHasPassword(bool value) async {
    final current = _store.identity.value;
    if (current != null) {
      await _store.saveIdentity(current.copyWith(hasPassword: value));
    }
  }

  // ---- set up an enterprise -----------------------------------------------------

  Future<LoginStart> startSetup(Map<String, dynamic> body) async {
    final data = await _api.post(
      ApiEndpoints.setupStart,
      body: body,
      shouldRetry: true,
    );
    if (data['sent'] == false) {
      return LoginStart(
        LoginStartKind.throttled,
        retryAfter: intOf(data['retryAfter']),
      );
    }
    return LoginStart(
      LoginStartKind.codeSent,
      expiresInSec: data['expiresInSec'] == null
          ? 300
          : intOf(data['expiresInSec']),
    );
  }

  /// Creates the enterprise. The answer holds the account (identity) session
  /// and a session inside the new enterprise: both are stored like the sign-in
  /// and enter flows do, and the socket starts.
  Future<SetupResult> verifySetup(String email, String otp) async {
    final data = await _api.post(
      ApiEndpoints.setupVerify,
      body: {'email': email, 'otp': otp, 'deviceId': await _store.deviceId()},
    );
    final session = ((data['session'] as Map?) ?? {}).cast<String, dynamic>();
    _checkBlockers(data);
    _checkBlockers(session);
    await _store.saveIdentity(
      IdentityInfo.fromResponse(
        idText(data['token']),
        data,
        fallbackEmail: email,
      ),
    );
    final user = ((session['user'] as Map?) ?? {}).cast<String, dynamic>();
    final enterpriseId = idText(session['enterprise'] ?? data['enterprise']);
    await _session.signIn(
      orgId: enterpriseId,
      userId: idText(user['username']),
      userName: SessionInfo.nameFrom(user['name']),
      token: idText(session['token']),
      expiresTs: session['expiresTs'] == null
          ? null
          : intOf(session['expiresTs']),
      orgName: idText(data['name']),
    );
    return SetupResult(
      idText(data['enterprise'] ?? enterpriseId),
      idText(data['name']),
    );
  }

  // ---- create account -----------------------------------------------------------

  Future<void> startRegister(Map<String, dynamic> body) async {
    await _api.post(ApiEndpoints.registerStart, body: body, shouldRetry: true);
  }

  Future<IdentityInfo> verifyRegister(String email, String otp) async {
    final data = await _api.post(
      ApiEndpoints.registerVerify,
      body: {'email': email, 'otp': otp, 'deviceId': await _store.deviceId()},
    );
    return _acceptIdentity(data, email);
  }

  Future<IdentityInfo> _acceptIdentity(
    Map<String, dynamic> data,
    String email,
  ) async {
    _checkBlockers(data);
    final info = IdentityInfo.fromResponse(
      idText(data['token']),
      data,
      fallbackEmail: email,
    );
    await _store.saveIdentity(info);
    return info;
  }

  void _checkBlockers(Map<String, dynamic> data) {
    final reasons = [
      if (data['totpDue'] == true) 'two-step verification (totpDue)',
      if (data['mustChangePassword'] == true)
        'a required password change (mustChangePassword)',
    ];
    if (reasons.isNotEmpty) throw UnsupportedStep(reasons);
  }

  Future<List<String>> countries() async {
    final data = await _api.get(ApiEndpoints.geoCountries);
    return ((data['countries'] as List?) ?? []).map(idText).toList();
  }

  Future<List<String>> cities(String country) async {
    final data = await _api.get(
      ApiEndpoints.geoCities,
      query: {'country': country},
    );
    return ((data['cities'] as List?) ?? []).map(idText).toList();
  }

  // ---- enterprises ---------------------------------------------------------------

  Future<IdentityInfo?> refreshMe() async {
    final current = _store.identity.value;
    if (current == null) return null;
    final data = await _api.get(ApiEndpoints.me, bearer: current.token);
    final identity = ((data['identity'] as Map?) ?? {}).cast<String, dynamic>();
    final next = current.copyWith(
      enterprises: IdentityInfo.parseEnterprises(data['enterprises']),
      expiresTs: data['sessionExpiresTs'] == null
          ? null
          : intOf(data['sessionExpiresTs']),
      connectumId: idText(identity['connectumId']).isEmpty
          ? null
          : idText(identity['connectumId']),
      hasPassword: identity['hasPassword'] == true,
    );
    await _store.saveIdentity(next);
    return next;
  }

  /// The person's status in the organisation a person's link names, after a
  /// best-effort refresh of the account's memberships. Null when not a member.
  Future<String?> membershipStatus(ConnectCode target) async {
    try {
      await refreshMe();
    } on ApiException catch (e) {
      AppLog.w('auth_repository', '${e.runtimeType}');
    } catch (e, st) {
      AppLog.e('auth_repository', e, st);
    }
    String plain(String id) => id.replaceAll('-', '').toUpperCase();
    final org = plain(target.org ?? target.code);
    for (final m in _store.identity.value?.enterprises ?? const []) {
      if (plain(m.enterprise) == org) return m.status;
    }
    return null;
  }

  Future<List<EnterpriseHit>> search(String query) async {
    final data = await _api.get(ApiEndpoints.enterprises, query: {'q': query});
    return ((data['enterprises'] as List?) ?? []).whereType<Map>().map((e) {
      return EnterpriseHit(
        idText(e['enterprise']),
        idText(e['name']),
        idText(e['city']),
      );
    }).toList();
  }

  /// A Connectum ID typed in the search box (the public page by ID).
  Future<EnterpriseHit?> byId(String id) async {
    try {
      final data = await _api.get(ApiEndpoints.enterprise(id));
      return EnterpriseHit(
        idText(data['enterprise']),
        idText(data['name']),
        '',
      );
    } on ApiException catch (e) {
      if (e.code == 'not_found') return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> publicPage(String id) =>
      _api.get(ApiEndpoints.enterprise(id));

  /// The organisation's public card for a scanned or typed code (no session).
  Future<ConnectCard> connectCard(ConnectCode link) async {
    final query = ConnectLinkParser.query({
      'org': link.org,
      'branch': link.branch,
    });
    final data = await _api.get(
      '${ApiEndpoints.connectLookup(link.code)}${query == null ? '' : '?$query'}',
    );
    return ConnectCard.fromJson(data);
  }

  /// Exchanges a referrer claim token for its invite (no session; used once,
  /// good for 24 hours). Null when the token is used or expired.
  Future<ConnectCode?> claimInvite(String token) async {
    try {
      final data = await _api.get(ApiEndpoints.connectClaim(token));
      final org = idText(data['org']);
      final branch = idText(data['branch']);
      return ConnectLinkParser.parse(
        ConnectLinkParser.link(idText(data['code']), org: org, branch: branch),
      ).value;
    } on ApiException catch (e) {
      if (e.status == 404 || e.code == 'not_found') return null;
      rethrow;
    }
  }

  /// `POST /join/check`: the fields so far (`category`, `affiliate`,
  /// `affiliateBranch`); nothing is stored.
  Future<Map<String, dynamic>> joinCheck(
    String enterprise,
    Map<String, dynamic> fields,
  ) => _api.post(
    ApiEndpoints.joinCheck,
    body: {'enterprise': enterprise, ...fields},
    bearer: _identityToken(),
  );

  Future<Map<String, dynamic>> join(
    String enterprise,
    Map<String, dynamic> fields, {
    String? branch,
  }) => _api.post(
    ApiEndpoints.join,
    body: {'enterprise': enterprise, ...fields, 'connectBranch': ?branch},
    bearer: _identityToken(),
  );

  /// Enters one enterprise: stores its session and starts the socket.
  Future<void> enter(String enterprise) async {
    final identity = _store.identity.value;
    if (identity == null) throw const ApiException('unauthenticated', '');
    try {
      final data = await _api.enter(
        identity.token,
        enterprise,
        await _store.deviceId(),
      );
      _checkBlockers(data);
      final user = ((data['user'] as Map?) ?? {}).cast<String, dynamic>();
      final current = _store.orgId;
      if (current != null) {
        // The server already ended the old token when it is the same enterprise.
        await _session.leaveCurrent(endOnServer: current != enterprise);
      }
      await _session.signIn(
        orgId: idText(data['enterprise'] ?? enterprise),
        userId: idText(user['username']),
        userName: SessionInfo.nameFrom(user['name']),
        token: idText(data['token']),
        expiresTs: data['expiresTs'] == null ? null : intOf(data['expiresTs']),
        orgName: identity.enterprises
            .where((e) => e.enterprise == enterprise)
            .map((e) => e.name)
            .firstOrNull,
      );
    } on ApiException catch (e) {
      if (e.code == 'unauthenticated') await _store.clearIdentity();
      rethrow;
    }
  }

  /// Leaves the account (identity) session. Cached enterprise data stays.
  Future<void> signOutIdentity() async {
    final token = _store.identity.value?.token;
    if (token != null) {
      try {
        await _api.post(ApiEndpoints.logout, bearer: token);
      } catch (e, st) {
        AppLog.e('auth_repository', e, st, 'logout');
      }
    }
    await _session.clearConnectTarget();
    await _store.clearIdentity();
    await _store.forgetDeviceOnSignOut();
  }

  /// One silent try after a session ended by itself (401): with the trust
  /// token kept for the stored email, `login/start` signs in without a code,
  /// and the same enterprise is entered again. Anything else is a plain false
  /// and the person sees the sign-in screen. Never throws.
  Future<bool> silentRelogin(String enterprise) async {
    final email = _store.identity.value?.email;
    if (email == null || email.isEmpty) return false;
    try {
      final trust = await _store.trustFor(email);
      if (trust == null || trust.isEmpty) return false;
      final result = await _startLogin(email, trust);
      if (result.kind != LoginStartKind.trusted) return false;
      await enter(enterprise);
      return true;
    } on ApiException catch (e) {
      AppLog.w('auth_repository', 'silent re-login ${e.code}');
      return false;
    } on UnsupportedStep {
      return false;
    } catch (e, st) {
      AppLog.e('auth_repository', e, st, 'silent re-login');
      return false;
    }
  }
}
