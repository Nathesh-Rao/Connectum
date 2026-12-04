class SessionInfo {
  const SessionInfo({
    required this.orgId,
    required this.userId,
    this.expiresTs,
    this.userName,
  });

  final String orgId;
  final String userId;
  final int? expiresTs;

  /// The person's name inside this organisation (`user.name`); null when the
  /// server gave none or the session was stored before the field existed.
  final String? userName;

  /// A server value as a [userName]: trimmed, null unless it holds text.
  static String? nameFrom(Object? raw) =>
      raw is String && raw.trim().isNotEmpty ? raw.trim() : null;

  bool get isExpired =>
      expiresTs != null && expiresTs! < DateTime.now().millisecondsSinceEpoch;
}
