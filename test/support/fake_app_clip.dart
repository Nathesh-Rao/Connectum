import 'package:connectum/core/utils/utils.dart';

/// Stands in for the native App Group record: one slot, scripted failures.
class FakeAppClipInviteSource implements AppClipInviteSource {
  FakeAppClipInviteSource({AppClipRead? read}) : next = read;

  AppClipRead? next;
  Future<AppClipRead> Function()? onRead;
  Future<void> Function(String id)? onAck;
  bool isAckOk = true;
  int reads = 0;
  final acked = <String>[];

  @override
  Future<AppClipRead> read() async {
    reads++;
    final hook = onRead;
    if (hook != null) return hook();
    return next ?? const AppClipRead.none();
  }

  @override
  Future<bool> ack(String id) async {
    await onAck?.call(id);
    if (!isAckOk) return false;
    acked.add(id);
    final current = next?.record;
    if (current != null && current.id == id) next = const AppClipRead.none();
    return true;
  }
}

AppClipRead clipRecord({
  int? version = 1,
  String? id = 'h-1',
  String? url = 'https://connectum.app/connect/Y2NHGHP6',
  required int? receivedAtMs,
}) => AppClipRead.record(
  AppClipRecord(version: version, id: id, url: url, receivedAtMs: receivedAtMs),
);
