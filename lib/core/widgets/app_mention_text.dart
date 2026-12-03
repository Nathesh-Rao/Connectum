import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';

/// Message text with `@name` drawn as a tag, as on the web. A known person
/// is drawn as `@` and the display name (the username is the semantics
/// label); a tag of me is deeper blue, bold and underlined. No background: the blue
/// reads on both bubbles (incoming grey, outgoing blue). Anyone unknown stays the text it was typed
/// as. Used wherever message text shows: bubbles, quotes, the reply bar.
class AppMentionText extends StatelessWidget {
  const AppMentionText({
    super.key,
    required this.text,
    required this.style,
    required this.people,
    this.maxLines,
    this.overflow,
    this.mentionColor,
    this.mentionMeColor,
    this.trailing,
  });

  final String text;
  final TextStyle style;
  final MentionPeople people;
  final int? maxLines;
  final TextOverflow? overflow;

  /// The colour of a tag, and of a tag of me; null keeps the app's blues. A
  /// chat passes its palette's so a tag reads on the bubble it sits in.
  final Color? mentionColor;
  final Color? mentionMeColor;

  /// A box at the end of the last line (the room for a bubble's time).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final runs = MentionText.split(text);
    final end = trailing;
    final endSpan = end == null
        ? null
        : WidgetSpan(alignment: PlaceholderAlignment.bottom, child: end);
    if (runs.every((r) => r.user == null || !people.isKnown(r.user!))) {
      if (endSpan == null) {
        return Text(text, style: style, maxLines: maxLines, overflow: overflow);
      }
      return Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: text),
            endSpan,
          ],
        ),
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    final tag = mentionColor ?? AppColors.mention;
    final me = mentionMeColor ?? AppColors.mentionMe;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final r in runs)
            if (r.user != null && people.isKnown(r.user!))
              TextSpan(
                text: '@${people.nameOf(r.user!)}',
                semanticsLabel: '@${r.user}',
                style: people.isMe(r.user!)
                    ? style.copyWith(
                        fontWeight: FontWeight.w700,
                        color: me,
                        decoration: TextDecoration.underline,
                        decorationColor: me,
                        decorationThickness: 1,
                      )
                    : style.copyWith(fontWeight: FontWeight.w600, color: tag),
              )
            else
              TextSpan(text: r.text),
          ?endSpan,
        ],
      ),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
