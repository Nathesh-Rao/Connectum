import 'dart:async';

import 'package:get/get.dart';

import '../../core/debug/seed_ui.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../session_store.dart';
import 'people_repository.dart';

/// My connections, kept for the whole session: the chat list lists them, a
/// refused direct message offers to ask for one, and a chat's info page ends
/// one. In memory only. `assoc.list` goes through the shared [ReadGate];
/// `assoc.invite` and `assoc.remove` are sent once and never replayed.
class ConnectionsRepository extends GetxService {
  ConnectionsRepository(
    this._socket,
    this._store,
    this._gate,
    this._people, {
    this.debounce = const Duration(milliseconds: 300),
  });

  static const _tag = 'connections';

  final SocketService _socket;
  final SessionStore _store;
  final ReadGate _gate;
  final PeopleRepository _people;

  /// The server tells both people with `associations_changed`; several in a
  /// row are read once.
  final Duration debounce;

  final list = <Connection>[].obs;

  /// People asked to connect from this phone in this session (lower case).
  final invited = <String>{}.obs;

  /// `membership_added` arrived: a new connection of the person's own account.
  Stream<void> get memberships => _memberships.stream;
  final _memberships = StreamController<void>.broadcast();

  Timer? _burst;
  int _seq = 0;
  String? _scope;
  StreamSubscription<Map<String, dynamic>>? _events;
  StreamSubscription<void>? _online;

  String get _now => '${_store.orgId}/${_store.userId}';

  @override
  void onInit() {
    super.onInit();
    _scope = _now;
    _events = _socket.events.listen(
      (e) => fireAndLog(_tag, () async => onEvent(e)),
      onError: streamOnError(_tag),
    );
    _online = _socket.listenOnline(_tag, refresh);
    ever(_store.current, (_) => _onSession());
  }

  @override
  void onClose() {
    _burst?.cancel();
    _events?.cancel();
    _online?.cancel();
    _memberships.close();
    super.onClose();
  }

  void _onSession() {
    if (_scope == _now) return;
    _scope = _now;
    _seq++;
    _burst?.cancel();
    list.clear();
    invited.clear();
    if (_socket.isOnline) fireAndLog(_tag, refresh);
  }

  /// Public so tests can feed it events. Both events carry no data to trust:
  /// the list is read again.
  void onEvent(Map<String, dynamic> e) {
    if (e['type'] != SdEvents.frame) return;
    final name = e['event'];
    if (name == SdEvents.associationsChanged) {
      scheduleRefresh();
    } else if (name == SdEvents.membershipAdded) {
      _memberships.add(null);
      scheduleRefresh();
    }
  }

  void scheduleRefresh() {
    _burst?.cancel();
    _burst = Timer(debounce, () => fireAndLog(_tag, refresh));
  }

  /// Reads `assoc.list`. A failure keeps what was read before.
  Future<void> refresh() async {
    if (SeedUi.isActive || !_store.hasSession) return;
    final seq = ++_seq;
    try {
      final data = await _gate.run(
        () => _socket.sdCall(WsActions.assocList, {}),
      );
      if (seq != _seq) return;
      list.assignAll(Connection.parseList(data));
      invited.removeWhere(isConnected);
    } on SocketCallError catch (e) {
      AppLog.w(_tag, 'assoc.list failed code=${e.code}');
    }
  }

  /// Reads an Rx value.
  bool isConnected(String username) {
    final who = username.toLowerCase();
    return list.any((c) => c.username == who);
  }

  /// Asks [username] to connect: shown as sent at once, put back when the
  /// server refuses. Null when sent (or already waiting); else the words.
  Future<String?> invite(String username) async {
    final who = username.toLowerCase();
    if (!invited.add(who)) return null;
    try {
      await _people.invite(who);
      return null;
    } on SocketCallError catch (e) {
      AppLog.w(_tag, 'assoc.invite failed code=${e.code}');
      final fix = PeopleRepository.explain(e).fix;
      if (fix == InviteFix.isRequested) return null;
      invited.remove(who);
      if (fix == InviteFix.isConnected) scheduleRefresh();
      return e.message.isNotEmpty ? e.message : ConnectionTexts.couldNotSend;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      invited.remove(who);
      return ConnectionTexts.couldNotSend;
    }
  }

  /// Ends a connection (`assoc.remove {user}`): gone at once, put back when
  /// the server refuses. Null when done; else the words.
  Future<String?> disconnect(String username) async {
    final who = username.toLowerCase();
    final i = list.indexWhere((c) => c.username == who);
    final old = i < 0 ? null : list.removeAt(i);
    _seq++;
    void restore() {
      if (old == null || isConnected(who)) return;
      list.insert(i.clamp(0, list.length), old);
    }

    try {
      await _socket.sdCall(WsActions.assocRemove, {'user': who});
      invited.remove(who);
      return null;
    } on SocketCallError catch (e) {
      AppLog.w(_tag, 'assoc.remove failed code=${e.code}');
      restore();
      return e.message.isNotEmpty
          ? e.message
          : ConnectionTexts.couldNotDisconnect;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      restore();
      return ConnectionTexts.couldNotDisconnect;
    }
  }
}
