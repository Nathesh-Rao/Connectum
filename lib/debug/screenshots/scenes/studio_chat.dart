import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/selection/message_selection.dart';
import 'package:connectum/core/selection/selection_rules.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/tickets/tickets.dart';
import '../../../data/voice/voice_player_service.dart';
import '../../../features/conversation/voice/voice_composer.dart';
import '../../../features/conversation/voice/voice_recorder.dart';
import '../data/studio_art.dart';
import '../data/studio_clock.dart';
import 'studio_thread.dart';

/// The emoji state a studio composer shows.
enum StudioEmojiState { none, panel, suggestion }

/// What the composer of a studio chat holds.
class StudioComposer {
  const StudioComposer({
    this.text = '',
    this.reply,
    this.edit,
    this.tray = const [],
    this.emoji = StudioEmojiState.none,
    this.voice,
  });

  /// The recording side, fixed in one state.
  final VoiceRecorder? voice;

  final StudioEmojiState emoji;
  final String text;
  final Message? reply;
  final Message? edit;
  final List<PendingUpload> tray;
}

/// The real conversation screen's widgets (header, bubbles, cards, dividers,
/// selection bar, reaction bar, composer) put together from a [StudioThread]
/// instead of a controller. Nothing here reads a repository or the network.
class StudioChat extends StatefulWidget {
  const StudioChat({
    super.key,
    required this.thread,
    required this.title,
    required this.avatar,
    this.status,
    this.isEncrypted = false,
    this.typingLabel,
    this.composer = const StudioComposer(),
    this.selected = const [],
    this.player,
  });

  /// Draws voice messages in the thread.
  final VoicePlayerService? player;

  final StudioThread thread;
  final String title;
  final Widget avatar;
  final String? status;
  final bool isEncrypted;
  final String? typingLabel;
  final StudioComposer composer;

  /// Message ids shown as selected (one id also shows the reaction bar).
  final List<String> selected;

  @override
  State<StudioChat> createState() => _StudioChatState();
}

class _StudioChatState extends State<StudioChat> {
  final _selection = MessageSelection();
  final _scroll = ScrollController();
  late final _text = TextEditingController(text: widget.composer.text);
  final _focus = FocusNode();
  late final _emoji = ComposerEmoji(
    text: _text,
    focus: _focus,
    onEdited: (_) {},
  );

  @override
  void initState() {
    super.initState();
    _selection.ids.addAll(widget.selected);
    switch (widget.composer.emoji) {
      case StudioEmojiState.none:
        break;
      case StudioEmojiState.panel:
        _emoji.isPanelOpen.value = true;
      case StudioEmojiState.suggestion:
        _text.selection = TextSelection.collapsed(offset: _text.text.length);
        EmojiData.load().then((data) {
          if (!mounted) return;
          _emoji.suggestion.value = EmojiSuggester(
            data,
          ).suggest(_text.text, _text.text.length);
        });
    }
  }

  @override
  void dispose() {
    _emoji.dispose();
    _scroll.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  SelectionTarget _targetOf(Message m) => SelectionTarget(
    id: m.msgId,
    canReply: true,
    canForward: m.kind != 'form',
    canCopy: m.text.trim().isNotEmpty,
    canDelete: m.isMine,
    canEdit: m.isMine && m.kind != 'form' && !m.isEncrypted,
    canStar: m.kind != 'form',
    canPin: m.kind != 'form',
    canCopyLink: m.kind != 'form',
    canUnread: !m.isMine,
  );

  List<SelectionBarItem> _barItems() {
    final list = [for (final id in _selection.ids) ?widget.thread.message(id)];
    final actions = SelectionRules.available([
      for (final m in list) _targetOf(m),
    ], isEditIcon: true);
    return [
      for (final a in actions)
        ?switch (a) {
          SelectionAction.reply => _item(a, Icons.reply, 'Reply'),
          SelectionAction.delete => _item(a, Icons.delete_outline, 'Delete'),
          SelectionAction.forward => _item(a, Icons.shortcut, 'Forward'),
          SelectionAction.copy => _item(a, Icons.copy, 'Copy'),
          SelectionAction.edit => _item(a, Icons.edit_outlined, 'Edit'),
          SelectionAction.star => _item(a, Icons.bookmark_border, 'Save'),
          SelectionAction.pin => _item(a, Icons.push_pin_outlined, 'Pin'),
          SelectionAction.copyLink => _item(a, Icons.link, 'Copy link'),
          SelectionAction.unread => _item(
            a,
            Icons.mark_chat_unread_outlined,
            'Mark as unread',
          ),
          SelectionAction.retry => _item(a, Icons.refresh, 'Retry'),
          SelectionAction.formMenu => _item(
            a,
            Icons.assignment_outlined,
            'Form actions',
          ),
          _ => null,
        },
    ];
  }

  SelectionBarItem _item(SelectionAction a, IconData icon, String label) =>
      SelectionBarItem(action: a, icon: icon, label: label, onTap: () {});

  @override
  Widget build(BuildContext context) {
    final t = widget.thread;
    return AppScaffold(
      isScrollable: false,
      padding: EdgeInsets.zero,
      body: Column(
        children: [
          SelectionHeaderSwitcher(
            isSelecting: _selection.isActive,
            selectionBar: SelectionAppBar(
              count: _selection.ids.length,
              isEditIcon: true,
              onExit: () {},
              items: _barItems(),
            ),
            header: ConversationHeader(
              title: widget.title,
              status: widget.status,
              avatar: widget.avatar,
              isEncrypted: widget.isEncrypted,
              onInfoTap: () {},
              onBack: () {},
            ),
          ),
          Expanded(
            child: ChatPaletteScope(
              palette: ChatPalette.forName(widget.title),
              child: ColoredBox(
                color: ChatPalette.forName(widget.title).background,
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ChatThreadList(
                              scrollKey: null,
                              controller: _scroll,
                              itemCount:
                                  t.items.length - (_hasNotice(t) ? 1 : 0),
                              notice: _hasNotice(t)
                                  ? E2eNotice(
                                      onTap: () => E2eNoticeSheet.show(context),
                                    )
                                  : null,
                              itemBuilder: (context, i) => _row(
                                context,
                                t.items[i],
                                ChatGaps.above(
                                  i + 1 < t.items.length
                                      ? t.items[i + 1]
                                      : null,
                                  t.items[i],
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: SelectionBarOverlay(
                              selection: _selection,
                              scroll: _scroll,
                              isShown: () => _selection.isSingle,
                              barWidth: SelectionReactionBar.idealWidth(
                                Reaction.quick.length,
                              ),
                              bar: (width) => SelectionReactionBar(
                                emojis: Reaction.quick,
                                mine: const {},
                                onPick: (_) {},
                                onMore: () {},
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.typingLabel != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xs,
                          AppSpacing.lg,
                          AppSpacing.xs,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TypingDots(label: widget.typingLabel!),
                        ),
                      ),
                    _composer(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _hasNotice(StudioThread t) =>
      t.items.isNotEmpty && t.items.last.kind == ChatItemKind.e2eNotice;

  Widget _row(BuildContext context, ChatItem item, double gap) {
    final child = switch (item.kind) {
      ChatItemKind.message => SelectableRow(
        selection: _selection,
        bleed: AppSpacing.chatSidePad,
        id: item.message?.msgId ?? '',
        child: item.message!.kind == 'form'
            ? _form(context, item, gap)
            : _bubble(item, gap),
      ),
      ChatItemKind.approval => const SizedBox.shrink(),
      ChatItemKind.day => DayDivider(label: item.label, gapAbove: gap),
      ChatItemKind.unread => UnreadDivider(label: item.label, gapAbove: gap),
      ChatItemKind.system => SystemRow(text: item.label, gapAbove: gap),
      ChatItemKind.connect => ConnectNoticeRow(
        text: item.label,
        onAsk: item.canAsk ? () {} : null,
        gapAbove: gap,
      ),
      ChatItemKind.loadingOlder => const LoadingOlderRow(),
      ChatItemKind.olderError => OlderErrorRow(onRetry: () {}),
      ChatItemKind.start => const StartRow(),
      ChatItemKind.e2eNotice => E2eNotice(
        onTap: () => E2eNoticeSheet.show(context),
      ),
    };
    return KeyedSubtree(key: ValueKey(item.key), child: child);
  }

  Widget _bubble(ChatItem item, double gap) {
    final t = widget.thread;
    final m = item.message!;
    return MessageBubble(
      gapAbove: gap,
      item: item,
      isDirect: t.isDirect,
      original: m.replyTo == null ? null : t.originals[m.replyTo],
      onLongPress: () {},
      onRetry: () {},
      onOpenOriginal: m.replyTo == null ? null : () {},
      reactions: t.reactions[m.msgId] ?? const [],
      onReact: (_) {},
      attachmentOf: (tag) => tag.isVoice && widget.player != null
          ? VoiceBubble(
              player: widget.player!,
              item: studioVoiceItem(tag, isMine: m.isMine),
              isMine: m.isMine,
              sender: m.isMine ? 'you' : m.sender,
            )
          : studioAttachment(tag, isMine: m.isMine),
      imagesOf: (images) => AttachmentGrid(
        count: images.length,
        tileOf: (i) => StudioPicture(seed: StudioText.seedOf(images[i])),
      ),
      people: t.people,
      onReviewKey: () {},
    );
  }

  Widget _form(BuildContext context, ChatItem item, double gap) {
    final t = widget.thread;
    final m = item.message!;
    final f = t.forms[m.msgId];
    if (f == null) return _bubble(item, gap);
    final side = item.isGrouped && !m.isMine
        ? ChatPalette.forSender(item.senderName)
        : ChatPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: Column(
        crossAxisAlignment: m.isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          AppFormCard(
            data: f.data,
            isSent: f.isSent,
            palette: side,
            bubbleShape: RecordBubbleFrame.shapeOf(
              side,
              isMine: m.isMine,
              hasTail: BubbleTail.hasTail(item),
              isRtl: Directionality.of(context) == TextDirection.rtl,
            ),
            bubbleGutter: RecordBubbleFrame.gutterOf(isMine: m.isMine),
            senderName: !f.isSent && item.showName ? m.sender : null,
            state: f.state,
            problem: f.problem,
            stripLabel: f.stripLabel,
            note: f.note,
            actions: f.hasRecord
                ? RecordCardActionsBody(
                    live: f.live,
                    actions: f.actions,
                    now: StudioClock.now,
                    onTap: (_) {},
                  )
                : null,
            statusMark: m.isMine
                ? MessageStatusMark(status: f.status, isDirect: t.isDirect)
                : null,
            onTap: () {},
            onEdit: f.onEdit ? () {} : null,
            onLongPress: () {},
          ),
          ReactionChips(
            reactions: t.reactions[m.msgId] ?? const [],
            onToggle: (_) {},
          ),
        ],
      ),
    );
  }

  Widget _recording(VoiceRecorder? recorder, Widget surface) => recorder == null
      ? surface
      : VoiceComposerArea(recorder: recorder, child: surface);

  Widget _composer() {
    final c = widget.composer;
    final edit = c.edit;
    final reply = c.reply;
    final hasTray = edit == null && c.tray.isNotEmpty;
    final surface = ComposerSurface(
      contextCard: edit != null
          ? ComposerEditCard(
              words: AttachmentMessage.parse(edit.text).words,
              files: AttachmentMessage.parse(edit.text).files,
              onClose: () {},
            )
          : reply != null
          ? ComposerReplyCard(
              message: reply,
              quote: AttachmentMessage.quoteOf(
                ForwardedText.parse(reply.text).text,
              ),
              people: widget.thread.people,
              onClose: () {},
            )
          : null,
      carousel: hasTray
          ? AttachmentTrayView(
              items: c.tray,
              isLocked: false.obs,
              isFull: false,
              totalBytes: [
                for (final u in c.tray) u.file.bytes,
              ].fold(0, (a, b) => a + b),
              onClear: () {},
              onMove: (_, _) {},
              onAddMore: () {},
              onRemove: (_) {},
              onRetry: () {},
              onEdit: (_) {},
            )
          : null,
      input: ComposerInputRow(
        mic: c.voice == null ? null : VoiceMicButton(recorder: c.voice!),
        textController: _text,
        focusNode: _focus,
        emoji: _emoji,
        attachReason: null,
        onAttach: () {},
        onForms: () {},
        isSendActive: c.text.isNotEmpty || hasTray,
        onSend: () {},
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _recording(c.voice, surface),
        EmojiPanelSlot(emoji: _emoji),
      ],
    );
  }
}

VoiceItem studioVoiceItem(AttachmentTag tag, {required bool isMine}) =>
    VoiceItem(
      key: tag.url,
      conversationId: 'studio',
      tag: tag,
      seconds: tag.seconds,
      isReceived: !isMine,
    );

/// A picture or file inside a bubble, drawn with the real frame and the real
/// document card; the picture is made in code.
Widget studioAttachment(AttachmentTag tag, {required bool isMine}) {
  if (tag.isImage) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SizedBox(
        width: AppSpacing.attachmentWidth,
        height: AppSpacing.attachmentHeight,
        child: StudioPicture(seed: StudioText.seedOf(tag)),
      ),
    );
  }
  return DocumentCard(
    tag: tag,
    state: isMine ? DocumentButtonState.done : DocumentButtonState.idle,
    onDownload: () {},
    onOpen: () {},
    onCancel: () {},
    onShare: () {},
  );
}
