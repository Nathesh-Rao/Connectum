import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';

import 'models/identity_info.dart';
import 'models/session_info.dart';
import '../core/log/app_log.dart';

class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? defaultStorage;

  /// Keychain: this device only, never restored onto another device from a
  /// backup, never synchronised. Keystore on Android.
  static const defaultStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      synchronizable: false,
    ),
  );

  /// The one place that decides what a normal Sign out does to the
  /// remembered device: false (the web's way, and the contract) = it stays
  /// remembered until its 15 days end; true = sign-out forgets it. A session
  /// that ended by itself (401) and an organisation switch never touch it.
  /// "Forget this device" (Profile > Security, or the Sign out box) always
  /// forgets it, whatever this says.
  static const shouldForgetDeviceOnSignOut = false;

  static const _currentKey = 'session.current';
  static const _trustPrefix = 'trust.';

  final FlutterSecureStorage _storage;

  final current = Rxn<SessionInfo>();
  final identity = Rxn<IdentityInfo>();
  String? _token;

  /// A name read after the session was stored, bound to that session object so
  /// it can never show for another one. [current] is not reassigned for it:
  /// that would reset everything which follows the session.
  final _freshName = Rxn<(SessionInfo, String?)>();
  int _sessionWrites = 0;

  String? get token => _token;
  String? get orgId => current.value?.orgId;
  String? get userId => current.value?.userId;
  bool get hasSession => current.value != null && _token != null;
  bool get hasEnterpriseSession => hasSession && !current.value!.isExpired;
  bool get hasIdentity => identity.value != null && !identity.value!.isExpired;
  bool get isSignedIn => hasEnterpriseSession || hasIdentity;

  /// My name inside the current organisation, or null.
  String? get orgUserName {
    final info = current.value;
    final fresh = _freshName.value;
    if (info == null) return null;
    return fresh != null && identical(fresh.$1, info)
        ? fresh.$2
        : info.userName;
  }

  /// The own name as shown: the organisation's, then the account's, then my
  /// username in the organisation, then the account's. Empty when signed out.
  String get myDisplayName =>
      _firstText([orgUserName, identity.value?.name, userId]) ??
      _firstText([identity.value?.username]) ??
      '';

  /// My username: the organisation's before the account's.
  String get myHandle =>
      _firstText([userId]) ?? _firstText([identity.value?.username]) ?? '';

  /// Every name that means me, trimmed and lower case: what was written under
  /// the account's name stays mine beside the organisation's.
  Set<String> get ownNames => {
    for (final n in [
      orgUserName,
      identity.value?.name,
      userId,
      identity.value?.username,
    ])
      if (n != null && n.trim().isNotEmpty) n.trim().toLowerCase(),
  };

  static String? _firstText(List<String?> values) {
    for (final v in values) {
      if (v != null && v.trim().isNotEmpty) return v;
    }
    return null;
  }

  Future<void> load() async {
    await _loadIdentity();
    try {
      final raw = await _storage.read(key: _currentKey);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final info = SessionInfo(
        orgId: json['orgId'] as String,
        userId: json['userId'] as String,
        expiresTs: json['expiresTs'] as int?,
        userName: SessionInfo.nameFrom(json['userName']),
      );
      final token = await _storage.read(key: 'token.${info.orgId}');
      if (token == null) return;
      _token = token;
      current.value = info;
    } catch (e, st) {
      // Unreadable stored session: start signed out, keep the stored data.
      AppLog.e('session_store', e, st, 'load session');
    }
  }

  Future<void> save(SessionInfo info, String token) async {
    _sessionWrites++;
    try {
      await _storage.write(key: 'token.${info.orgId}', value: token);
      await _writeCurrent(info, info.userName);
      _token = token;
      _freshName.value = null;
      current.value = info;
    } finally {
      _sessionWrites--;
    }
  }

  Future<void> clear() async {
    _sessionWrites++;
    try {
      final org = orgId;
      if (org != null) await _storage.delete(key: 'token.$org');
      await _storage.delete(key: _currentKey);
      _token = null;
      _freshName.value = null;
      current.value = null;
    } finally {
      _sessionWrites--;
    }
  }

  /// Keeps a newer organisation name for the session [forToken] belongs to.
  /// Ignored when that session is no longer the current one, or is being
  /// replaced or cleared.
  Future<void> updateUserName(String? name, {required String forToken}) async {
    final info = current.value;
    if (info == null || token != forToken || _sessionWrites > 0) return;
    if (name == orgUserName) return;
    _freshName.value = (info, name);
    await _writeCurrent(info, name);
  }

  Future<void> _writeCurrent(SessionInfo info, String? userName) =>
      _storage.write(
        key: _currentKey,
        value: jsonEncode({
          'orgId': info.orgId,
          'userId': info.userId,
          'expiresTs': info.expiresTs,
          'userName': ?userName,
        }),
      );

  Future<void> _loadIdentity() async {
    try {
      final token = await _storage.read(key: 'identity.token');
      final raw = await _storage.read(key: 'identity.data');
      if (token == null || raw == null) return;
      identity.value = IdentityInfo.fromJson(
        token,
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (e, st) {
      AppLog.e('session_store', e, st, 'load identity');
    }
  }

  Future<void> saveIdentity(IdentityInfo info) async {
    await _storage.write(key: 'identity.token', value: info.token);
    await _storage.write(
      key: 'identity.data',
      value: jsonEncode(info.toJson()),
    );
    identity.value = info;
  }

  Future<void> clearIdentity() async {
    await _storage.delete(key: 'identity.token');
    await _storage.delete(key: 'identity.data');
    identity.value = null;
  }

  // The remember-this-device token ("trust") is kept per email, in secure
  // storage only. It is as sensitive as a password for its 15 days.
  String _trustKey(String email) =>
      '$_trustPrefix${email.trim().toLowerCase()}';

  Future<String?> trustFor(String email) =>
      _storage.read(key: _trustKey(email));

  Future<void> saveTrust(String email, String trust) =>
      _storage.write(key: _trustKey(email), value: trust);

  /// Every deletion of a token goes through here and says why in the log
  /// (never the token or the e-mail).
  Future<void> clearTrust(String email, String reason) async {
    final isHeld = (await _storage.read(key: _trustKey(email))) != null;
    await _storage.delete(key: _trustKey(email));
    AppLog.d(
      'trust',
      'trust deleted ($reason): ${isHeld ? 'was stored' : 'none was stored'}',
    );
  }

  /// Every trust token of this device.
  Future<void> clearAllTrust(String reason) async {
    final all = await _storage.readAll();
    var count = 0;
    for (final key in all.keys.toList()) {
      if (!key.startsWith(_trustPrefix)) continue;
      await _storage.delete(key: key);
      count++;
    }
    AppLog.d('trust', 'trust deleted ($reason): $count on this device');
  }

  /// Called by an explicit Sign out only; see [shouldForgetDeviceOnSignOut].
  Future<void> forgetDeviceOnSignOut() async {
    if (shouldForgetDeviceOnSignOut) await clearAllTrust('sign out');
  }

  Future<String> deviceId() async {
    final existing = await _storage.read(key: 'device_id');
    if (existing != null) return existing;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _storage.write(key: 'device_id', value: id);
    return id;
  }

  Future<String?> readValue(String key) => _storage.read(key: key);

  Future<void> writeValue(String key, String value) =>
      _storage.write(key: key, value: value);

  Future<void> deleteValue(String key) => _storage.delete(key: key);
}
