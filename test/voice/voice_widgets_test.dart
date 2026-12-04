import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/voice/voice_player_service.dart';
import 'package:connectum/features/conversation/conversation.dart';
import 'package:connectum/features/conversation/voice/voice_composer.dart';
import 'package:connectum/features/conversation/voice/voice_recorder.dart';
import 'package:connectum/features/conversation/voice/voice_waveform.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/voice_fakes.dart';

Future<void> _pump(
  WidgetTester t,
  Widget child, {
  double width = 400,
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  t.view.physicalSize = Size(width, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(textDirection: direction, child: c!),
      ),
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );
}

const _sizes = [(400.0, 1.0), (320.0, 1.3)];

class _Row extends StatefulWidget {
  const _Row(this.recorder);

  final VoiceRecorder recorder;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  final text = TextEditingController();
  final focus = FocusNode();
  late final emoji = ComposerEmoji(text: text, focus: focus, onEdited: (_) {});

  @override
  void dispose() {
    emoji.dispose();
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VoiceComposerArea(
    recorder: widget.recorder,
    child: ComposerInputRow(
      textController: text,
      focusNode: focus,
      emoji: emoji,
      onAttach: () {},
      onForms: () {},
      isSendActive: false,
      onSend: () {},
      mic: VoiceMicButton(recorder: widget.recorder),
    ),
  );
}

void main() {
  late FakeMic mic;
  late List<PendingUpload> sent;
  late List<String> said;
  late DateTime now;

  VoiceRecorder recorder() => VoiceRecorder(
    gateway: mic,
    conversationId: 'dm:ann',
    player: fakePlayer(),
    now: () => now,
    send: (u) async {
      sent.add(u);
      return null;
    },
    say: said.add,
  );

  setUp(() {
    mic = FakeMic();
    sent = [];
    said = [];
    now = DateTime(2026);
  });

  Future<void> pass(WidgetTester t, Duration d) async {
    now = now.add(d);
    await t.pump(d);
  }

  testWidgets('the mic stands where Send is', (t) async {
    final r = recorder();
    await _pump(t, _Row(r));
    expect(find.byType(VoiceMicButton), findsOneWidget);
    expect(find.byType(ComposerSendButton), findsNothing);
    expect(find.bySemanticsLabel(VoiceTexts.record), findsOneWidget);
    expect(t.getSize(find.byType(VoiceMicButton)), const Size(44, 44));
  });

  for (final (width, scale) in _sizes) {
    for (final direction in TextDirection.values) {
      testWidgets('recording bar states at $width/$scale ${direction.name}', (
        t,
      ) async {
        final r = recorder();
        await _pump(
          t,
          _Row(r),
          width: width,
          scale: scale,
          direction: direction,
        );
        final towardStart = direction == TextDirection.ltr ? -1.0 : 1.0;
        final g = await t.startGesture(
          t.getCenter(find.byType(VoiceMicButton)),
        );
        await t.pump();
        await t.pump();
        expect(r.phase.value, VoiceRecPhase.holding);
        expect(find.text(VoiceTexts.slideToCancel), findsOneWidget);
        expect(find.text(VoiceTexts.slideToLock), findsOneWidget);
        // The composer gives way to the panel; nothing is painted over it.
        expect(find.byType(ComposerInputRow).hitTestable(), findsNothing);
        await pass(t, const Duration(seconds: 2));
        expect(find.text('0:02'), findsOneWidget);
        // Cancel hint near the threshold.
        await g.moveBy(Offset(towardStart * 70, 0));
        await t.pump();
        expect(find.text(VoiceTexts.releaseToCancel), findsOneWidget);
        // Slide up to lock.
        await g.moveBy(Offset(-towardStart * 70, -90));
        await t.pump();
        await g.up();
        await t.pump();
        expect(r.phase.value, VoiceRecPhase.locked);
        expect(find.text(VoiceTexts.handsFree), findsOneWidget);
        for (final label in [
          VoiceTexts.delete,
          VoiceTexts.stop,
          VoiceTexts.send,
        ]) {
          expect(find.byTooltip(label), findsOneWidget);
        }
        await t.tap(find.byTooltip(VoiceTexts.stop));
        await t.pump();
        await t.pump();
        expect(r.phase.value, VoiceRecPhase.preview);
        expect(find.byTooltip(VoiceTexts.play), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip(VoiceTexts.send));
        await t.pumpAndSettle();
        expect(sent, hasLength(1));
        expect(r.phase.value, VoiceRecPhase.idle);
      });
    }
  }

  testWidgets('release sends; a quick tap only hints', (t) async {
    final r = recorder();
    await _pump(t, _Row(r));
    await t.tap(find.byType(VoiceMicButton));
    await t.pumpAndSettle();
    expect(said, [VoiceTexts.holdHint]);
    final g = await t.startGesture(t.getCenter(find.byType(VoiceMicButton)));
    await t.pump();
    await pass(t, const Duration(seconds: 2));
    await g.up();
    await t.pumpAndSettle();
    expect(sent, hasLength(1));
  });

  testWidgets('the limit, and permission denied with a Settings button', (
    t,
  ) async {
    final r = recorder();
    var opened = 0;
    await _pump(
      t,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VoiceMicOffBar(recorder: r, onOpenSettings: () => opened++),
          _Row(r),
        ],
      ),
      width: 320,
      scale: 1.3,
    );
    await r.startLocked();
    await t.pump();
    await pass(t, VoiceNote.maxLength + const Duration(seconds: 1));
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.preview);
    expect(said, [VoiceTexts.limitReached]);
    expect(find.text('15:00'), findsOneWidget);
    await r.delete();
    mic.isAllowed = false;
    await r.press();
    await t.pump();
    expect(find.text(VoiceTexts.micOff), findsOneWidget);
    await t.tap(find.byTooltip(VoiceTexts.openSettings));
    expect(opened, 1);
    expect(t.takeException(), isNull);
  });

  Widget bubble(
    VoicePlayerService player,
    VoiceItem item, {
    bool isMine = false,
    ChatPalette? palette,
  }) {
    final child = VoiceBubble(
      player: player,
      item: item,
      isMine: isMine,
      sender: 'Priya',
    );
    return Builder(
      builder: (context) => ColoredBox(
        color: (palette ?? ChatPalette.of(context)).fillFor(isMine: isMine),
        child: palette == null
            ? child
            : ChatPaletteScope(palette: palette, child: child),
      ),
    );
  }

  for (final (width, scale) in _sizes) {
    testWidgets('bubble states at $width/$scale', (t) async {
      final loader = FakeLoader();
      final player = fakePlayer(loader: loader);
      final idle = voiceItem('idle', seconds: 3599);
      final playing = voiceItem('playing', isReceived: false);
      final loading = voiceItem('loading');
      await _pump(
        t,
        SizedBox(
          width: width * 0.8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              bubble(player, idle, palette: ChatPalette.forSender('Daniel')),
              bubble(player, playing, isMine: true),
              bubble(player, loading),
            ],
          ),
        ),
        width: width,
        scale: scale,
      );
      expect(find.text('59:59'), findsOneWidget);
      expect(find.byKey(const ValueKey('voice-unplayed')), findsNWidgets(2));
      expect(
        find.bySemanticsLabel(
          'Voice message, 0:23, sent by Priya, button to play',
        ),
        findsNWidgets(2),
      );
      player.show(
        playing,
        const VoiceView(
          phase: VoicePhase.playing,
          position: Duration(seconds: 4),
          duration: Duration(seconds: 23),
        ),
      );
      await t.pump();
      expect(find.text('0:04'), findsOneWidget);
      // Only the playing bubble has the speed button, before its play button.
      expect(find.byType(VoiceSpeedButton), findsOneWidget);
      expect(
        t.getCenter(find.byType(VoiceSpeedButton)).dx,
        lessThan(t.getCenter(find.byTooltip(VoiceTexts.pause)).dx),
      );
      expect(find.text('Voice note'), findsNothing);
      await t.tap(find.byType(VoiceSpeedButton));
      await t.pump();
      expect(find.text('1.5×'), findsOneWidget);
      // Finished (paused back at the start): it goes.
      player.show(
        playing,
        const VoiceView(
          phase: VoicePhase.paused,
          duration: Duration(seconds: 23),
        ),
      );
      await t.pump();
      expect(find.byType(VoiceSpeedButton), findsNothing);
      player.show(
        loading,
        const VoiceView(phase: VoicePhase.loading, download: 0.4),
      );
      await t.pump();
      expect(find.byTooltip(VoiceTexts.cancelDownload), findsOneWidget);
      player.show(
        loading,
        const VoiceView(phase: VoicePhase.failed, error: 'No connection.'),
      );
      await t.pump();
      expect(find.text('No connection.'), findsOneWidget);
      expect(find.byTooltip(VoiceTexts.retry), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the waveform is a slider with steps', (t) async {
    final handle = t.ensureSemantics();
    final player = fakePlayer();
    await _pump(t, SizedBox(width: 300, child: bubble(player, voiceItem('a'))));
    final slider = find.bySemanticsLabel(VoiceTexts.position);
    expect(
      t.getSemantics(slider),
      matchesSemantics(
        label: VoiceTexts.position,
        value: '0%',
        increasedValue: '10%',
        decreasedValue: '0%',
        isSlider: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('the speed button slides in, switches and slides out', (t) async {
    final player = fakePlayer();
    final item = voiceItem('a');
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SizedBox(width: 280, child: bubble(player, item))),
      ),
    );
    expect(find.byType(VoiceSpeedButton), findsNothing);
    const playing = VoiceView(
      phase: VoicePhase.playing,
      position: Duration(seconds: 2),
      duration: Duration(seconds: 23),
    );
    player.show(item, playing);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(find.byType(VoiceSpeedButton), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byType(VoiceSpeedButton));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    // Mid-roll both numbers are on their way.
    expect(find.text('1×'), findsOneWidget);
    expect(find.text('1.5×'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('1×'), findsNothing);
    player.show(item, const VoiceView(duration: Duration(seconds: 23)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(VoiceSpeedButton), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.byType(VoiceSpeedButton), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('in a chat bubble the length shares the line of the time', (
    t,
  ) async {
    final player = fakePlayer();
    final tag = voiceTag('a');
    final message = Message(
      msgId: '1',
      convId: 'dm:ann',
      sender: 'me',
      isMine: true,
      text: tag.build(),
      ts: DateTime(2026, 1, 1, 9, 18).millisecondsSinceEpoch,
      status: MessageStatus.sent,
    );
    for (final (width, scale) in _sizes) {
      await _pump(
        t,
        MessageBubble(
          item: ChatItem.message(message),
          isDirect: true,
          original: null,
          onLongPress: () {},
          onRetry: () {},
          reactions: const [],
          onReact: (_) {},
          onReviewKey: () {},
          people: const MentionPeople(me: 'me'),
          attachmentOf: (f) => VoiceBubble(
            player: player,
            item: voiceItem('a', isReceived: false),
            isMine: true,
          ),
        ),
        width: width,
        scale: scale,
      );
      final length = t.getRect(find.text('0:23'));
      final time = t.getRect(find.textContaining('9:18'));
      expect((length.bottom - time.bottom).abs(), lessThan(3));
      expect(length.right, lessThan(time.left));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('the waveform seeks once, where the drag ends', (t) async {
    final sought = <double>[];
    final scrubbed = <double?>[];
    await _pump(
      t,
      SizedBox(
        width: 200,
        child: VoiceWaveform(
          shape: const [0.2, 1, 0.5],
          progress: 0,
          played: const AppTone(AppColors.ink, AppColors.ink).strong,
          unplayed: AppColors.muted,
          onSeek: sought.add,
          onScrub: scrubbed.add,
        ),
      ),
    );
    final box = t.getRect(find.byType(VoiceWaveform));
    final g = await t.startGesture(box.centerLeft + const Offset(10, 0));
    await g.moveBy(const Offset(40, 0));
    await g.moveBy(const Offset(100, 0));
    await t.pump();
    expect(sought, isEmpty);
    expect(scrubbed.last, closeTo(0.75, 0.01));
    await g.up();
    await t.pump();
    expect(sought.single, closeTo(0.75, 0.01));
    expect(scrubbed.last, isNull);
  });

  testWidgets('the panels animate in and out without errors', (t) async {
    final r = recorder();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: _Row(r)),
        ),
      ),
    );
    await r.startLocked();
    await t.pump(const Duration(milliseconds: 100));
    mic.level.add(-8);
    await pass(t, const Duration(seconds: 2));
    await r.stopToPreview();
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    await r.delete();
    await t.pumpAndSettle();
    expect(find.byType(VoiceMicButton).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a reply quote carries the microphone', (t) async {
    final text = voiceTag('a').build();
    final message = Message(
      msgId: '1',
      convId: 'dm:ann',
      sender: 'ann',
      isMine: false,
      text: text,
      ts: 1,
      status: MessageStatus.sent,
    );
    await _pump(
      t,
      ComposerReplyCard(
        message: message,
        quote: AttachmentMessage.quoteOf(text),
        onClose: () {},
      ),
      width: 320,
      scale: 1.3,
    );
    expect(find.text('Voice message (0:23)'), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
