import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/voice/voice_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/voice_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMic mic;
  late List<PendingUpload> sent;
  late List<String> said;
  late DateTime now;
  String? refusal;

  VoiceRecorder make() => VoiceRecorder(
    gateway: mic,
    conversationId: 'dm:ann',
    now: () => now,
    send: (u) async {
      sent.add(u);
      return refusal;
    },
    say: said.add,
  );

  setUp(() {
    mic = FakeMic();
    sent = [];
    said = [];
    now = DateTime(2026);
    refusal = null;
  });

  Future<void> pass(WidgetTester t, Duration d) async {
    now = now.add(d);
    await t.pump(d);
  }

  void run(
    String name,
    Future<void> Function(WidgetTester, VoiceRecorder) body,
  ) => testWidgets(name, (t) async {
    final r = make();
    await body(t, r);
    r.close();
    await t.pump();
  });

  run('hold and release sends the take', (t, r) async {
    await r.press();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.holding);
    mic.level.add(-10);
    await pass(t, const Duration(milliseconds: 3400));
    await r.release();
    await t.pump();
    expect(sent.single.file.durationSeconds, 3);
    expect(sent.single.file.name, 'Voice note (0:03)');
    expect(sent.single.file.mime, 'audio/mp4');
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(mic.deleted, isNotEmpty);
  });

  run('too short is dropped with a hint', (t, r) async {
    await r.press();
    await t.pump();
    await pass(t, const Duration(milliseconds: 500));
    await r.release();
    await t.pump();
    expect(sent, isEmpty);
    expect(said, [VoiceTexts.holdHint]);
    expect(mic.calls, contains('cancel'));
    expect(r.phase.value, VoiceRecPhase.idle);
  });

  run('released while the microphone still opens: dropped, not stuck', (
    t,
    r,
  ) async {
    final press = r.press();
    await r.release();
    await press;
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(sent, isEmpty);
  });

  run('sliding to the start cancels; sliding up locks', (t, r) async {
    await r.press();
    await t.pump();
    r.drag(toStart: 40, up: 0);
    expect(r.cancelDrag.value, closeTo(0.41, 0.01));
    r.drag(toStart: 100, up: 0);
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(mic.deleted, isNotEmpty);

    await r.press();
    await t.pump();
    r.drag(toStart: 0, up: 80);
    expect(r.phase.value, VoiceRecPhase.locked);
    // The finger coming up no longer sends.
    await r.release();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.locked);
    expect(sent, isEmpty);
  });

  run('locked: stop keeps a preview, then send or delete', (t, r) async {
    await r.startLocked();
    await t.pump();
    await pass(t, const Duration(seconds: 2));
    await r.stopToPreview();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.preview);
    expect(r.take!.seconds, 2);
    expect(r.take!.peaks, hasLength(VoiceNote.shapeSize));
    expect(sent, isEmpty);
    await r.delete();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(mic.deleted, [isA<String>()]);
  });

  run('a failed send keeps the take to try again', (t, r) async {
    refusal = VoiceTexts.needsConnection;
    await r.press();
    await t.pump();
    await pass(t, const Duration(seconds: 2));
    await r.release();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.preview);
    expect(said, [VoiceTexts.needsConnection]);
    expect(mic.deleted, isEmpty);
    refusal = null;
    await r.sendNow();
    await t.pump();
    expect(sent, hasLength(2));
    expect(r.phase.value, VoiceRecPhase.idle);
  });

  run('the limit stops the recording and says so', (t, r) async {
    await r.startLocked();
    await t.pump();
    await pass(t, VoiceNote.maxLength + const Duration(seconds: 3));
    expect(r.phase.value, VoiceRecPhase.preview);
    expect(r.take!.seconds, VoiceNote.maxLength.inSeconds);
    expect(said, [VoiceTexts.limitReached]);
    expect(sent, isEmpty);
  });

  run('an interruption keeps what was recorded, never sends it', (t, r) async {
    await r.press();
    await t.pump();
    await pass(t, const Duration(seconds: 4));
    mic.paused.add(null);
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.preview);
    expect(said, [VoiceTexts.interrupted]);
    expect(sent, isEmpty);
  });

  run('refused: the microphone-off bar, nothing recorded', (t, r) async {
    mic
      ..isAllowed = false
      ..isAsked = false;
    await r.press();
    await t.pump();
    expect(r.isMicOff.value, isTrue);
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(mic.calls, ['ask']);
  });

  run('allowed at the prompt: the next hold records', (t, r) async {
    mic.isAsked = false;
    await r.press();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(said, [VoiceTexts.holdHint]);
    await r.press();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.holding);
  });

  run('the microphone in use elsewhere', (t, r) async {
    mic.startFailure = StateError('busy');
    await r.press();
    await t.pump();
    expect(r.phase.value, VoiceRecPhase.idle);
    expect(said, [VoiceTexts.micBusy]);
  });

  testWidgets('closing the chat drops an unsent take and reports it', (
    t,
  ) async {
    final r = make();
    await r.startLocked();
    expect(r.close(), isTrue);
    await t.pump();
    expect(mic.isRecording, isFalse);
  });
}
