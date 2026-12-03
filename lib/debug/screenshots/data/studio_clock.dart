/// The one clock of the studio: Tuesday 1 December 2026, 9:41 in the morning.
/// Every sample time is an offset from it, so "Today" and "Yesterday" and each
/// message time are the same on every run.
class StudioClock {
  StudioClock._();

  static final now = DateTime(2026, 12, 1, 9, 41);

  /// The moment [days] days before today at [hour]:[minute].
  static int at(int hour, int minute, {int daysAgo = 0}) => DateTime(
    now.year,
    now.month,
    now.day - daysAgo,
    hour,
    minute,
  ).millisecondsSinceEpoch;
}
