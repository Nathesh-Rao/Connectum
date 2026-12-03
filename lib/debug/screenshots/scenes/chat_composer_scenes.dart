import 'package:flutter/material.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import '../data/studio_art.dart';
import 'studio_chat.dart';
import 'studio_people.dart';
import 'studio_thread.dart';

enum ComposerMode { tray, reply, edit, emojiPanel, emojiSuggestion }

/// The composer in its three richer states: staged files, a reply card, an
/// edit card. The tray reads thumbnails from files, so the pictures are made
/// into temp files first (once).
class ChatComposerScene extends StatefulWidget {
  const ChatComposerScene({super.key, required this.mode});

  final ComposerMode mode;

  static Future<List<PendingUpload>> _tray() async {
    PickedAttachment image(int seed, String name, int bytes) =>
        PickedAttachment(
          kind: 'image',
          path: '',
          name: name,
          mime: 'image/jpeg',
          bytes: bytes,
        );
    final images = [
      for (final (i, bytes) in [2300000, 1800000, 2900000, 1500000].indexed)
        image(i + 1, 'site-${i + 1}.jpg', bytes),
    ];
    final uploads = <PendingUpload>[];
    for (final (i, img) in images.indexed) {
      final path = await StudioArt.file(i + 1);
      uploads.add(
        PendingUpload(
          id: 'tray-$i',
          file: PickedAttachment(
            kind: img.kind,
            path: path,
            name: img.name,
            mime: img.mime,
            bytes: img.bytes,
          ),
        ),
      );
    }
    uploads.add(
      PendingUpload(
        id: 'tray-doc',
        file: const PickedAttachment(
          kind: 'file',
          path: '',
          name: 'Site safety brief.docx',
          mime: StudioText.docx,
          bytes: 88000,
        ),
      ),
    );
    return uploads;
  }

  @override
  State<ChatComposerScene> createState() => _ChatComposerSceneState();
}

class _ChatComposerSceneState extends State<ChatComposerScene> {
  late final Future<List<PendingUpload>> _tray =
      widget.mode == ComposerMode.tray
      ? ChatComposerScene._tray()
      : Future.value(const []);

  static StudioThread _thread() {
    const me = StudioPeople.me;
    final b = ThreadBuilder(
      convId: 'group:operations-team',
      me: me,
      people: StudioPeople.people,
    );
    b.day(0);
    b.msg(
      '401',
      StudioPeople.sofia,
      'Site visit confirmed for Thursday, 10:00. Hard hats are at reception.',
      9,
      30,
    );
    b.msg(
      '402',
      StudioPeople.daniel,
      'Can someone send the photos from level 2 for the supplier?',
      9,
      34,
    );
    b.msg(
      '403',
      me,
      'Booking the visit for Thursday at 10:00. I will bring the printed plan.',
      9,
      38,
      status: MessageStatus.sent,
    );
    return b.build();
  }

  @override
  Widget build(BuildContext context) {
    final thread = _thread();
    return FutureBuilder<List<PendingUpload>>(
      future: _tray,
      builder: (context, snap) {
        final tray = snap.data;
        if (tray == null) return const SizedBox.shrink();
        final composer = switch (widget.mode) {
          ComposerMode.tray => StudioComposer(
            tray: tray,
            text: 'Level 2, before the fit-out',
          ),
          ComposerMode.reply => StudioComposer(
            reply: thread.message('402'),
            text: 'Sending them now',
          ),
          ComposerMode.edit => StudioComposer(
            edit: thread.message('403'),
            text: 'Booking the visit for Thursday at 10:00. Meet at reception.',
          ),
          ComposerMode.emojiPanel => const StudioComposer(
            text: 'Great, see you there',
            emoji: StudioEmojiState.panel,
          ),
          ComposerMode.emojiSuggestion => const StudioComposer(
            text: 'Photos are on their way, thanks',
            emoji: StudioEmojiState.suggestion,
          ),
        };
        return StudioChat(
          thread: thread,
          title: StudioPeople.groupTitle,
          avatar: StudioPeople.groupAvatar(),
          status: '6 members',
          composer: composer,
        );
      },
    );
  }
}
