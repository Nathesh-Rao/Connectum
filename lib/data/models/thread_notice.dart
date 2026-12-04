/// A live line of a group thread ("A added B to the group"), from a
/// `group_system` frame. Not a message: it is kept for this session only, as
/// the web keeps it.
class ThreadNotice {
  const ThreadNotice({required this.id, required this.text, required this.ts});

  final String id;
  final String text;
  final int ts;
}
