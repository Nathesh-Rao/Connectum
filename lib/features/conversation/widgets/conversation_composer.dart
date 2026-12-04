import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/forms.dart';
import '../../../data/e2e/e2e_texts.dart';
import '../conversation_controller.dart';
import 'attach_sheet.dart';
import 'attachment_carousel.dart';
import 'commands_panel.dart';
import '../emoji/composer_emoji.dart';
import '../emoji/emoji_button.dart';
import '../emoji/emoji_panel_slot.dart';
import 'composer_context_cards.dart';
import 'composer_surface.dart';
import 'key_change_sheet.dart';
import 'mention_panel.dart';
import '../models/forward.dart';
import '../voice/voice_composer.dart';

/// The composer: an emoji button, a field that grows to five lines, then the
/// attach button for photos, the forms button and a send button that wakes
/// as text appears. In an
/// encrypted thread the hint is "Message"; where a send can never work (the peer has no encryption set
/// up, a security key changed) the field is replaced by a note saying why, and
/// the forms button stays.
class ConversationComposer extends StatelessWidget {
  const ConversationComposer({super.key, required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      if (c.isBlocked.value) return _Blocked(controller: c);
      final column = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Obx(() {
            final note = c.notice.value;
            final n = c.length.value;
            final text = n > ConversationController.maxLength
                ? 'Messages can be up to ${ConversationController.maxLength} characters.'
                : note;
            if (text == null && n < 1800) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xxs,
                AppSpacing.md,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text ?? '',
                      style: n > ConversationController.maxLength
                          ? AppText.error
                          : AppText.caption,
                    ),
                  ),
                  if (n >= 1800)
                    Text(
                      '$n/${ConversationController.maxLength}',
                      style: n > ConversationController.maxLength
                          ? AppText.error
                          : AppText.caption,
                    ),
                ],
              ),
            );
          }),
          CommandsPanel(
            prompt: c.prompt,
            onPick: c.pickCommand,
            onPickItem: c.pickCommandItem,
            onPickName: c.renameCommand,
            isOnline: () => c.commands.isOnline,
            panelKey: c.commandsTour?.panelKey,
            rowKeyOf: c.commandsTour?.rowKeyOf,
          ),
          MentionPanel(
            rows: c.mentionRows,
            onPick: c.pickMention,
            onClose: c.closeMentions,
            pictureOf: c.pictureOf,
          ),
          Obx(() {
            final edited = c.editing.value;
            final quoted = c.reply.value;
            // An edit changes the words only: its files stay as they are, and
            // the tray (if any) waits, out of sight.
            final hasTray = edited == null && c.tray.isNotEmpty;
            final surface = ComposerSurface(
              contextCard: edited != null
                  ? ComposerEditCard(
                      words: AttachmentMessage.parse(edited.text).words,
                      files: AttachmentMessage.parse(edited.text).files,
                      onClose: c.cancelEdit,
                    )
                  : quoted != null
                  ? ComposerReplyCard(
                      message: quoted,
                      quote: AttachmentMessage.quoteOf(
                        ForwardedText.parse(quoted.text).text,
                      ),
                      people: c.mentionPeople,
                      thumbnail: _pictureOf(c, quoted),
                      onClose: c.clearReply,
                    )
                  : null,
              carousel: hasTray ? AttachmentCarousel(controller: c) : null,
              input: _InputRow(controller: c),
            );
            return switch (c.voice) {
              final recorder? => VoiceComposerArea(
                recorder: recorder,
                child: surface,
              ),
              null => surface,
            };
          }),
          if (c.voice case final recorder?)
            VoiceMicOffBar(
              recorder: recorder,
              onOpenSettings: c.openAppSettings,
            ),
          EmojiPanelSlot(emoji: c.emoji),
        ],
      );
      return EmojiBackGuard(emoji: c.emoji, child: column);
    });
  }
}

/// The picture a reply quotes, when the quoted message has one that is ready.
ImageProvider? _pictureOf(ConversationController c, Message m) {
  final files = Forward.filesOf(m);
  for (final f in files) {
    if (f.isImage) return c.imageOf(f);
  }
  return null;
}

class _InputRow extends StatelessWidget {
  const _InputRow({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final hasFiles = c.editing.value == null && c.tray.isNotEmpty;
      final isActive =
          (c.length.value > 0 || hasFiles) &&
          c.canSend &&
          !c.runner.isRunning.value;
      final recorder = c.voice;
      final row = ComposerInputRow(
        mic: recorder != null && c.offersVoice
            ? VoiceMicButton(recorder: recorder)
            : null,
        textController: c.text,
        focusNode: c.focus,
        attachReason: c.attachBlock ?? c.trayFullReason,
        onAttach: () {
          if (c.tapAttach()) AttachSheet.show(context, c);
        },
        onForms: () => FormsPickerSheet.show(context, c.picker),
        onChanged: c.onChanged,
        emoji: c.emoji,
        isSendActive: isActive,
        isSending: c.tray.isSending.value,
        onSend: c.send,
        sendKey: c.commandsTour?.sendKey,
      );
      return row;
    });
  }
}

/// The input row of the composer, drawn from what it is given:
/// `[emoji] [field] [attach] [add] [send]`. The conversation feeds it from its
/// controller; the screenshot studio feeds it fixed values. Where the row is
/// too narrow to keep the field at least [minFieldWidth] wide, attach and add
/// fold into the one add menu. Without [onAttach] (the workspace) there is no
/// attach button.
class ComposerInputRow extends StatelessWidget {
  const ComposerInputRow({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.emoji,
    required this.onForms,
    required this.isSendActive,
    required this.onSend,
    this.onAttach,
    this.attachReason,
    this.hint = 'Message',
    this.onChanged,
    this.isSending = false,
    this.sendKey,
    this.mic,
  });

  /// Stands in place of Send while there is nothing to send.
  final Widget? mic;

  /// The field never gets narrower than this: below it attach and forms fold
  /// into the add menu (every phone from about 375 dp wide keeps all five).
  static const minFieldWidth = 120.0;

  final TextEditingController textController;
  final FocusNode focusNode;
  final ComposerEmoji emoji;
  final String hint;

  /// Why attaching is off (the button is dimmed); null when it works.
  final String? attachReason;
  final VoidCallback? onAttach;
  final VoidCallback onForms;
  final bool isSendActive;
  final bool isSending;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final Key? sendKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final hasAttach = onAttach != null;
      final buttons = hasAttach ? 5 : 3;
      final isFolded =
          hasAttach &&
          box.maxWidth - buttons * AppSpacing.composerButton < minFieldWidth;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ComposerEmojiButton(emoji: emoji),
          Expanded(
            child: AppTextField(
              controller: textController,
              focusNode: focusNode,
              hint: hint,
              textStyle: AppText.chatInput,
              minLines: 1,
              maxLines: 5,
              minHeight: AppSpacing.composerButton,
              horizontalPadding: AppSpacing.xxs,
              fillColor: Colors.transparent,
              hasFocusRing: false,
              borderColor: Colors.transparent,
              borderRadius: BorderRadius.zero,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.newline,
              onChanged: onChanged,
              onTap: emoji.onFieldTap,
            ),
          ),
          if (hasAttach && !isFolded) ...[
            _AttachButton(reason: attachReason, onTap: onAttach!),
            FormsButton(onTap: onForms),
          ] else if (hasAttach)
            _AddMenuButton(
              attachReason: attachReason,
              onAttach: onAttach!,
              onForms: onForms,
            )
          else
            FormsButton(onTap: onForms),
          mic ??
              ComposerSendButton(
                key: sendKey,
                isActive: isSendActive,
                isBusy: isSending,
                onTap: onSend,
              ),
        ],
      );
    },
  );
}

/// The attach button. Where photos cannot be sent (an encrypted thread, a
/// team, the global room) it is dimmed and says why; a tap shows the reason.
class _AttachButton extends StatelessWidget {
  const _AttachButton({required this.reason, required this.onTap});

  final String? reason;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDisabled = reason != null;
    return _ComposerAction(
      label: isDisabled ? 'Attach, $reason' : 'Attach',
      tooltip: 'Attach',
      isEnabled: !isDisabled,
      onTap: onTap,
      child: AppPngIcon(
        asset: 'assets/icons/chat/attachements.png',
        size: 22,
        color: isDisabled
            ? AppColors.disabledInk
            : ChatPalette.of(context).accent,
      ),
    );
  }
}

/// One 44 dp button of the composer row with its label, tooltip and tap.
class _ComposerAction extends StatelessWidget {
  const _ComposerAction({
    required this.label,
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.isEnabled = true,
  });

  final String label;
  final String tooltip;
  final bool isEnabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: isEnabled,
    label: label,
    excludeSemantics: true,
    child: Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: AppSpacing.composerButton,
          height: AppSpacing.composerButton,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

/// On a narrow row: attach and forms behind one button.
class _AddMenuButton extends StatelessWidget {
  const _AddMenuButton({
    required this.attachReason,
    required this.onAttach,
    required this.onForms,
  });

  final String? attachReason;
  final VoidCallback onAttach;
  final VoidCallback onForms;

  @override
  Widget build(BuildContext context) => _ComposerAction(
    label: 'Add',
    tooltip: 'Add',
    onTap: () => AppBottomSheet.showPinned<void>(
      context,
      child: ComposerAddMenu(
        attachReason: attachReason,
        onAttach: onAttach,
        onForms: onForms,
      ),
    ),
    child: AppPngIcon(
      asset: 'assets/icons/chat/add_forms.png',
      size: 20,
      color: ChatPalette.of(context).accent,
    ),
  );
}

/// The add menu of a narrow composer: Attach (dimmed, with its reason, where
/// photos cannot be sent) and Forms.
class ComposerAddMenu extends StatelessWidget {
  const ComposerAddMenu({
    super.key,
    required this.attachReason,
    required this.onAttach,
    required this.onForms,
  });

  final String? attachReason;
  final VoidCallback onAttach;
  final VoidCallback onForms;

  @override
  Widget build(BuildContext context) {
    final isDisabled = attachReason != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSheetHeader(title: 'Add', titleSize: 18),
        _MenuRow(
          label: 'Attach',
          note: attachReason,
          isEnabled: true,
          icon: AppPngIcon(
            asset: 'assets/icons/chat/attachements.png',
            size: 22,
            color: isDisabled
                ? AppColors.disabledInk
                : ChatPalette.of(context).accent,
          ),
          onTap: () {
            Navigator.of(context).pop();
            onAttach();
          },
        ),
        _MenuRow(
          label: 'Forms',
          isEnabled: true,
          icon: AppPngIcon(
            asset: 'assets/icons/chat/add_forms.png',
            size: 20,
            color: ChatPalette.of(context).accent,
          ),
          onTap: () {
            Navigator.of(context).pop();
            onForms();
          },
        ),
        SizedBox(height: AppSpacing.md + MediaQuery.paddingOf(context).bottom),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.isEnabled,
    this.note,
  });

  final String label;
  final String? note;
  final Widget icon;
  final bool isEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: note == null ? label : '$label, $note',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              SizedBox(
                width: AppSpacing.composerButton,
                child: Center(child: icon),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppText.readableStrong),
                    if (note != null) Text(note!, style: AppText.caption),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ComposerSendButton extends StatelessWidget {
  const ComposerSendButton({
    super.key,
    required this.isActive,
    required this.onTap,
    this.isBusy = false,
  });

  final bool isActive;
  final VoidCallback onTap;

  /// Files are on their way: the arrow gives way to a spinner.
  final bool isBusy;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: isActive,
    label: 'Send',
    excludeSemantics: true,
    child: Tooltip(
      message: 'Send',
      excludeFromSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isActive ? onTap : null,
        child: SizedBox(
          width: AppSpacing.composerButton,
          height: AppSpacing.composerButton,
          child: Center(
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.out,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive
                    ? ChatPalette.of(context).accent
                    : AppColors.cardChip,
              ),
              child: isBusy
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.xs),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : Icon(
                      Icons.arrow_upward,
                      size: 18,
                      color: isActive ? AppColors.white : AppColors.cardMuted,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The forms button of every composer: it opens the forms sheet, in an
/// encrypted conversation too (forms are not end-to-end encrypted).
class FormsButton extends StatelessWidget {
  const FormsButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _ComposerAction(
    label: 'Forms',
    tooltip: 'Forms',
    onTap: onTap,
    child: AppPngIcon(
      asset: 'assets/icons/chat/add_forms.png',
      size: 20,
      color: ChatPalette.of(context).accent,
    ),
  );
}

class _Blocked extends StatelessWidget {
  const _Blocked({required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.page,
      vertical: AppSpacing.sm,
    ),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      children: [
        const AppStateImage(
          kind: AppStateImageKind.locked,
          size: AppSpacing.stateImageRow,
          isAnimated: false,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Obx(
            () => Text(
              controller.blockReason.value ??
                  "Can't send in this encrypted chat yet",
              style: AppText.readable,
            ),
          ),
        ),
        Obx(
          () => controller.isDeviceLimit.value
              ? AppButton.text(
                  label: E2eTexts.limitSeeDevices,
                  tone: AppTextButtonTone.accent,
                  onPressed: controller.openDeviceLimit,
                )
              : const SizedBox.shrink(),
        ),
        Obx(
          () => controller.isKeyChange.value
              ? AppButton.text(
                  label: 'Review key',
                  tone: AppTextButtonTone.accent,
                  isLoading: controller.isReviewing.value,
                  onPressed: () => KeyChangeSheet.open(context, controller),
                )
              : const SizedBox.shrink(),
        ),
        FormsButton(
          onTap: () => FormsPickerSheet.show(context, controller.picker),
        ),
      ],
    ),
  );
}
