/// When a record counts as done, wherever its status is drawn.
class RecordCompletionRule {
  RecordCompletionRule._();

  static const _doneWords = {'complete', 'completed', 'done'};
  static final _lost = RegExp('drop|cancel|reject|declin|withdraw|return');

  /// Done: 100 percent, a status that says completed, or a closing status.
  /// A status that says the work was dropped or sent back never is, whatever
  /// its percentage (closing sets 100 on a dropped record too).
  static bool isDone({
    String status = '',
    int? completion,
    bool isFinal = false,
  }) {
    final word = status.trim().toLowerCase();
    if (_lost.hasMatch(word)) return false;
    return isFinal || completion == 100 || _doneWords.contains(word);
  }
}
