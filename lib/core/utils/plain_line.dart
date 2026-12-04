/// A message's words on one line without the formatting marks of the web's
/// small Markdown (`utils/messageFormat.js` `plainText`), for previews.
class PlainLine {
  PlainLine._();

  static const _maxFormatted = 20000;

  static final _fence = RegExp(r'^\s*```[\w+-]*\s*$', multiLine: true);
  static final _tag = RegExp(
    r'\[(?:color|size)=[a-z]{3,8}\]|\[/(?:color|size)\]',
  );
  static final _link = RegExp(
    r'\[([^\]\n]+)\]\((?:https?://|mailto:)[^)\s]+\)',
  );
  static final _pairs = [
    RegExp(r'\*\*(?=\S)(.+?)(?<=\S)\*\*'),
    RegExp(r'\+\+(?=\S)(.+?)(?<=\S)\+\+'),
    RegExp(r'==(?=\S)(.+?)(?<=\S)=='),
    RegExp(r'~~(?=\S)(.+?)(?<=\S)~~'),
    RegExp(r'`([^`\n]+)`'),
  ];
  static final _emphasis = [
    RegExp(
      r'(?<![\p{L}\p{N}*\\])\*(?=\S)([^*\n]+?)(?<=\S)\*(?![\p{L}\p{N}*])',
      unicode: true,
    ),
    RegExp(
      r'(?<![\p{L}\p{N}_\\])_(?=\S)([^_\n]+?)(?<=\S)_(?![\p{L}\p{N}_])',
      unicode: true,
    ),
  ];
  static final _quote = RegExp(r'^\s*(?:>\s?)+', multiLine: true);
  static final _bullet = RegExp(r'^\s*[-*•]\s+', multiLine: true);
  static final _escape = RegExp(r'\\([\\`*_~\[\]()>#+\-.!|=])');
  static final _space = RegExp(r'\s+');

  static String of(String text) {
    var out = text;
    if (out.length <= _maxFormatted) {
      out = out
          .replaceAll(_fence, ' ')
          .replaceAll(_tag, '')
          .replaceAllMapped(_link, (m) => m[1]!)
          .replaceAll(_quote, '')
          .replaceAll(_bullet, '');
      for (final pattern in [..._pairs, ..._emphasis]) {
        out = out.replaceAllMapped(pattern, (m) => m[1]!);
      }
      out = out.replaceAllMapped(_escape, (m) => m[1]!);
    }
    return out.replaceAll(_space, ' ').trim();
  }
}
