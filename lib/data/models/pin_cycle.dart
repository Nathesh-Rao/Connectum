/// Which pin the bar shows. It starts at the newest; each tap shows the one
/// on the bar in the thread and moves to the next older one, around again at
/// the end. A new pin takes the bar; an unpinned current one gives it to its
/// neighbour.
class PinCycle {
  List<String> _ids = const [];
  String? _current;

  /// The position of the shown pin in [ids] (newest first); 0 when empty.
  int indexIn(List<String> ids) {
    _sync(ids);
    final at = _current == null ? -1 : _ids.indexOf(_current!);
    return at < 0 ? 0 : at;
  }

  /// The pin to show in the thread now; the bar moves on to the next.
  String? advance(List<String> ids) {
    if (ids.isEmpty) return null;
    final at = indexIn(ids);
    _current = ids[(at + 1) % ids.length];
    return ids[at];
  }

  void _sync(List<String> ids) {
    final before = _ids;
    _ids = List.of(ids);
    if (ids.isEmpty) {
      _current = null;
      return;
    }
    final isNew = before.isNotEmpty && ids.any((i) => !before.contains(i));
    if (_current == null || isNew) {
      _current = ids.first;
    } else if (!ids.contains(_current)) {
      final was = before.indexOf(_current!);
      _current = ids[was.clamp(0, ids.length - 1)];
    }
  }
}
