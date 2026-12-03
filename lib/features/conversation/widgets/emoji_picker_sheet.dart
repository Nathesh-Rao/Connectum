import 'package:flutter/material.dart';

import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../emoji/emoji_panel.dart';

/// The "+" of the reaction bar: the same emoji panel as the composer's (with
/// its recents and skin tones), without the backspace key. Pops with the
/// chosen emoji.
class EmojiPickerSheet extends StatelessWidget {
  const EmojiPickerSheet({super.key, required this.mine, this.recents});

  final Set<String> mine;

  /// What the panel remembers; null keeps recents for this sheet only.
  final EmojiRecentsRepository? recents;

  static Future<String?> show(
    BuildContext context, {
    Set<String>? mine,
    EmojiRecentsRepository? recents,
  }) => AppBottomSheet.show<String>(
    context,
    title: 'React',
    contentPaddingX: 0,
    child: EmojiPickerSheet(mine: mine ?? const {}, recents: recents),
  );

  @override
  Widget build(BuildContext context) {
    final memory = recents ?? EmojiRecentsRepository.memory();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.5,
      child: EmojiPanel(
        recents: memory,
        mine: mine,
        onPick: (emoji) {
          memory.use(emoji);
          Navigator.of(context).pop(emoji);
        },
      ),
    );
  }
}
