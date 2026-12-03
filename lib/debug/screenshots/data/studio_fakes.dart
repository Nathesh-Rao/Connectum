import 'dart:async';

import 'package:connectum/data/api/api_client.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket.dart';

/// The signed-in person of every studio scene. Nothing is read from the
/// device: the session is made in memory.
class StudioStore extends SessionStore {
  StudioStore({String user = 'maya'}) {
    current.value = SessionInfo(orgId: 'northwind', userId: user);
  }

  @override
  String? get token => 'studio';

  @override
  bool get hasSession => true;

  @override
  bool get hasEnterpriseSession => true;

  @override
  bool get isSignedIn => true;
}

/// Always online, never listens to the network.
class StudioConnectivity extends ConnectivityService {
  StudioConnectivity() {
    state.value = AppConnectivity.online;
  }
}

/// One scripted answer: a map, or a function of the call's arguments.
typedef StudioRoute = Map<String, dynamic> Function(Map<String, dynamic> args);

/// A socket that never opens: every `/sd` command is answered from [routes]
/// by action name. An action with no route answers `not_found`, which the
/// repositories treat as "nothing there".
class StudioSocket extends SocketService {
  StudioSocket(SessionStore store, ConnectivityService connectivity)
    : super(store, connectivity, ApiClient(store)) {
    connection.value = SocketState.online;
  }

  final routes = <String, StudioRoute>{};

  @override
  Future<Map<String, dynamic>> sdCall(
    String action,
    Map<String, dynamic> args, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final route = routes[action];
    if (route == null) throw const SocketCallError('not_found');
    return route(args);
  }
}

/// The read gate with no waiting: the studio has no budget to protect.
ReadGate studioGate() => ReadGate(delay: (_) async {});
