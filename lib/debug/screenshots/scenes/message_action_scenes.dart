import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'chat_selection_scene.dart';
import 'studio_chat.dart';
import 'studio_people.dart';

/// Which message of the thread is held, and how many.
enum MessageActionKind { text, media, group, many }

/// The selection bar (and the reaction pill for one message) over the same
/// thread, for each kind of message.
class MessageActionScene extends StatelessWidget {
  const MessageActionScene(this.kind, {super.key});

  final MessageActionKind kind;

  @override
  Widget build(BuildContext context) => StudioChat(
    thread: ChatSelectionScene.thread(),
    title: StudioPeople.groupTitle,
    avatar: StudioPeople.groupAvatar(),
    status: '6 members',
    selected: switch (kind) {
      MessageActionKind.text => const ['504'],
      MessageActionKind.media => const ['504'],
      MessageActionKind.group => const ['503'],
      MessageActionKind.many => const ['502', '503', '504'],
    },
  );
}

const _names = ['Sofia', 'Daniel', 'Priya', 'Liam'];

const _kinds = <MessagePreview>[
  MessagePreview(type: PreviewType.text, words: 'Site visit on Thursday'),
  MessagePreview(type: PreviewType.photo, words: 'Floor plan'),
  MessagePreview(type: PreviewType.video),
  MessagePreview(type: PreviewType.voice),
  MessagePreview(type: PreviewType.file),
  MessagePreview(
    type: PreviewType.form,
    formTitle: 'Leave request',
    formStatus: 'returned',
  ),
  MessagePreview(type: PreviewType.unreadable),
  MessagePreview(type: PreviewType.text, words: 'Forwarded', isForwarded: true),
];

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppScaffold(
    isScrollable: false,
    padding: EdgeInsets.zero,
    body: ChatPaletteScope(
      palette: ChatPalette.forSender('operations-team'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(title, style: AppText.chatHeaderName),
          ),
          ...children,
        ],
      ),
    ),
  );
}

class PinnedVariantsScene extends StatelessWidget {
  const PinnedVariantsScene({super.key});

  @override
  Widget build(BuildContext context) => _Page(
    title: 'Pinned bar',
    children: [
      for (final (i, p) in _kinds.indexed)
        PinnedBar(
          pins: [
            PinnedEntry(msgId: '$i', preview: p, pinnedBy: 'Maya'),
            PinnedEntry(msgId: 'x$i', preview: _kinds.first, pinnedBy: 'Sofia'),
          ],
          index: 0,
          onTap: () {},
          onOpenList: () {},
        ),
    ],
  );
}

class PinnedListScene extends StatelessWidget {
  const PinnedListScene({super.key});

  @override
  Widget build(BuildContext context) => _Page(
    title: AppTexts.pinnedMessages,
    children: [
      for (final (i, p) in _kinds.indexed)
        PreviewRow(
          preview: p,
          sender: _names[i % _names.length],
          when: '4 Dec  09:${10 + i}',
          onTap: () {},
          actionIcon: Icons.close,
          actionLabel: AppTexts.unpinAction,
          onAction: () {},
        ),
    ],
  );
}

class SavedListScene extends StatelessWidget {
  const SavedListScene({super.key});

  @override
  Widget build(BuildContext context) => _Page(
    title: AppTexts.savedTitle,
    children: [
      for (final (i, p) in _kinds.indexed)
        PreviewRow(
          preview: p,
          sender: _names[i % _names.length],
          where: AppTexts.savedIn(i.isEven ? 'Operations team' : 'Daniel'),
          when: '3 Dec  16:${10 + i}',
          onTap: () {},
          actionIcon: Icons.bookmark_remove_outlined,
          actionLabel: AppTexts.unsaveAction,
          onAction: () {},
        ),
    ],
  );
}
