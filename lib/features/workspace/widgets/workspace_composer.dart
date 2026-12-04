import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/forms/forms.dart';
import '../workspace_controller.dart';

/// The workspace composer: `#` opens the commands list, `@name text` messages
/// that person, and any other text is a note of mine (kept on the server, sent
/// again by the outbox until it is acknowledged). The forms button works as
/// everywhere else. There is no attach button: a file note is not built.
class WorkspaceComposer extends StatelessWidget {
  const WorkspaceComposer({super.key, required this.controller});

  final WorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CommandsPanel(
          prompt: c.prompt,
          onPick: c.pickCommand,
          onPickItem: c.pickCommandItem,
          onPickName: c.renameCommand,
          isOnline: () => c.commands.isOnline,
          panelKey: c.commandsTour?.panelKey,
          rowKeyOf: c.commandsTour?.rowKeyOf,
        ),
        Obx(() {
          final edited = c.editing.value;
          final quoted = c.replying.value;
          final surface = ComposerSurface(
            contextCard: edited != null
                ? ComposerEditCard(
                    label: 'Edit note',
                    words: AttachmentMessage.shortOf(edited.text),
                    onClose: c.cancelEdit,
                  )
                : quoted != null
                ? ComposerReplyCard(
                    message: quoted,
                    quote: AttachmentMessage.quoteOf(quoted.text),
                    onClose: c.cancelReply,
                  )
                : null,
            input: Obx(
              () => ComposerInputRow(
                textController: c.text,
                focusNode: c.focus,
                emoji: c.emoji,
                hint: WorkspaceController.placeholder,
                onForms: () => FormsPickerSheet.show(context, c.picker),
                onChanged: c.onChanged,
                isSendActive: c.length.value > 0 && !c.runner.isRunning.value,
                onSend: c.send,
                sendKey: c.commandsTour?.sendKey,
              ),
            ),
          );
          return surface;
        }),
        EmojiPanelSlot(emoji: c.emoji),
        Obx(() {
          final hint = c.nudge.value;
          if (hint == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Text(hint, style: AppText.wsMeta),
          );
        }),
      ],
    );
    return EmojiBackGuard(emoji: c.emoji, child: column);
  }
}
