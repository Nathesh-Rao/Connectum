import '../../core/log/app_log.dart';
import '../api/api_client.dart';
import '../models/ids.dart';
import '../models/session_info.dart';
import '../session_store.dart';

/// What `GET /session` says about the organisation session.
class OrgSession {
  const OrgSession({this.mode = '', this.username = '', this.name});

  /// `strict` or `open`; empty when not given.
  final String mode;
  final String username;
  final String? name;
}

class OrgSessionRepository {
  OrgSessionRepository(this._api, this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const refreshGap = Duration(seconds: 60);

  final ApiClient _api;
  final SessionStore _store;
  final DateTime Function() _now;
  DateTime? _askedAt;
  String? _askedToken;

  /// The one read of `GET /session`. Throws what the call throws; the own name
  /// it carries is stored on the way.
  Future<OrgSession> fetch() async {
    final token = _store.token;
    _askedAt = _now();
    _askedToken = token;
    final data = await _api.session();
    final raw = data['user'];
    final user = raw is Map ? raw : const {};
    final result = OrgSession(
      mode: idText(data['mode']),
      username: idText(user['username']),
      name: SessionInfo.nameFrom(user['name']),
    );
    if (token != null && user.containsKey('name')) {
      await _keepName(result, token);
    }
    return result;
  }

  Future<void> _keepName(OrgSession answer, String token) async {
    try {
      final me = _store.userId?.toLowerCase();
      if (answer.username.isNotEmpty && answer.username.toLowerCase() != me) {
        return;
      }
      await _store.updateUserName(answer.name, forToken: token);
    } catch (e, st) {
      AppLog.e('org_session_repository', e, st, 'store name');
    }
  }

  /// Corrects the stored name, at most once in [refreshGap] per session. Never
  /// throws: a failure keeps the stored value. A call that never reached the
  /// server does not use up the gap.
  Future<void> refresh() async {
    try {
      final token = _store.token;
      if (token == null || !_store.hasEnterpriseSession) return;
      final last = _askedAt;
      if (last != null &&
          _askedToken == token &&
          _now().difference(last) < refreshGap) {
        return;
      }
      await fetch();
    } on ApiException catch (e) {
      if (e.code == 'network') _askedAt = null;
      AppLog.w('org_session_repository', 'refresh ${e.code}');
    } catch (e, st) {
      AppLog.e('org_session_repository', e, st, 'refresh');
    }
  }
}
