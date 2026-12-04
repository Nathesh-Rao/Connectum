import 'ids.dart';

/// One row of `assoc.list`: `{user:{username,name,...}, relation, online,
/// careThread?, threadOnly?}`.
class Connection {
  const Connection({
    required this.username,
    required this.name,
    this.designation = '',
    this.status = '',
    this.avatar,
    this.isThreadOnly = false,
  });

  /// Lower case.
  final String username;
  final String name;
  final String designation;
  final String status;
  final String? avatar;

  /// This person talks in their shared thread only: no private chat.
  final bool isThreadOnly;

  /// The line under a connection with no chat yet (empty: the caller says its
  /// own words).
  String get detail => designation.isNotEmpty ? designation : status;

  static Connection? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final user = raw['user'] is Map ? raw['user'] as Map : raw;
    final username = idText(user['username']).trim().toLowerCase();
    if (username.isEmpty) return null;
    String text(Object? v) => v is String ? v : '';
    final avatar = text(user['avatar']);
    return Connection(
      username: username,
      name: text(user['name']).isEmpty ? username : text(user['name']),
      designation: text(user['designation']),
      status: text(user['status']),
      avatar: avatar.isEmpty ? null : avatar,
      isThreadOnly: raw['threadOnly'] == true,
    );
  }

  /// The `associates` of an `assoc.list` answer; a bad row is skipped.
  static List<Connection> parseList(Map<String, dynamic> data) {
    final raw = data['associates'];
    if (raw is! List) return const [];
    return [for (final a in raw) ?tryParse(a)];
  }
}
