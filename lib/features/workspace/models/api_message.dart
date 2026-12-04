import 'dart:convert';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/features/notifications/notifications.dart';

/// A message another system put in My Work Space through the published API
/// (a feed item of category `api`), as the web's `apiMessageCards.js` draws
/// it. Pure.
class ApiMessage {
  ApiMessage._();

  static const category = 'api';

  /// The newest messages that show; every one stays in Notifications.
  static const shown = 30;

  /// Characters of the answer drawn on a card.
  static const maxAnswer = 4000;

  static bool isOne(FeedItem n) => n.category == category;

  static bool isResolved(FeedItem n) =>
      n.isResolved || n.priority == 'resolved';

  /// The cards of [items], oldest first.
  static List<FeedItem> cards(Iterable<FeedItem> items) {
    final all = items.where(isOne).toList()
      ..sort((a, b) => a.ts.compareTo(b.ts));
    return all.length <= shown ? all : all.sublist(all.length - shown);
  }

  /// "Succeeded · HTTP 200", or "Resolved".
  static String tag(FeedItem n) {
    if (isResolved(n)) return ConnectionTexts.apiResolved;
    final word = switch (n.outcome) {
      'success' => ConnectionTexts.apiSucceeded,
      'error' => ConnectionTexts.apiFailed,
      _ => ConnectionTexts.apiInfo,
    };
    final status = n.httpStatus;
    return status == null ? word : '$word · HTTP $status';
  }

  /// The API's own answer as text, or null.
  static String? answer(FeedItem n) {
    final data = n.data;
    if (data == null) return null;
    String text;
    if (data is String) {
      text = data;
    } else {
      try {
        text = const JsonEncoder.withIndent('  ').convert(data);
      } on JsonUnsupportedObjectError {
        return null;
      }
    }
    if (text.length <= maxAnswer) return text;
    return '${text.substring(0, maxAnswer)}\n'
        '${ConnectionTexts.moreCharacters(text.length - maxAnswer)}';
  }
}
