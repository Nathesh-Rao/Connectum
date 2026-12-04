import 'dart:async';

import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/voice/voice_player_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/voice_fakes.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeLoader loader;
  late FakePlayerGateway gateway;
  late FakeSession session;
  late VoicePlayerService player;

  setUp(() {
    loader = FakeLoader();
    gateway = FakePlayerGateway();
    session = FakeSession();
    player = fakePlayer(loader: loader, gateway: gateway, session: session)
      ..init();
    addTearDown(player.close);
  });

  test('one message sounds at a time', () async {
    final a = voiceItem('a');
    final b = voiceItem('b');
    await player.toggle(a);
    expect(player.viewOf(a).phase, VoicePhase.playing);
    await player.toggle(b);
    await _settle();
    expect(player.viewOf(a).phase, VoicePhase.idle);
    expect(player.viewOf(b).phase, VoicePhase.playing);
    expect(gateway.handles.first.isDisposed, isTrue);
    expect(loader.released, ['/uploads/a.m4a']);
  });

  test(
    'pause, resume where it was, and nothing plays next by itself',
    () async {
      final a = voiceItem('a');
      await player.toggle(a);
      final handle = gateway.handles.single;
      handle.position = const Duration(seconds: 5);
      handle.tick();
      await player.toggle(a);
      expect(player.viewOf(a).phase, VoicePhase.paused);
      await player.toggle(a);
      expect(player.viewOf(a).position, const Duration(seconds: 5));
      handle
        ..isCompleted = true
        ..isPlaying = false;
      handle.tick();
      await _settle();
      expect(player.viewOf(a).phase, VoicePhase.paused);
      expect(player.viewOf(a).position, Duration.zero);
      expect(gateway.handles, hasLength(1));
    },
  );

  test('seek, on a playing and on an idle message', () async {
    final a = voiceItem('a');
    await player.seek(a, 0.5);
    expect(player.viewOf(a).position, const Duration(seconds: 10));
    await player.seek(a, 0.25);
    expect(gateway.handles.single.position, const Duration(seconds: 5));
    await player.seek(a, 7);
    expect(gateway.handles.single.position, const Duration(seconds: 20));
  });

  test('the speed cycles and applies to the playing message', () async {
    final a = voiceItem('a');
    await player.toggle(a);
    player.cycleSpeed();
    expect(gateway.handles.single.speed, 1.5);
    player.cycleSpeed();
    player.cycleSpeed();
    expect(player.speed.value, 1);
  });

  test('leaving its chat stops it; another chat does not', () async {
    final a = voiceItem('a', chat: 'dm:ann');
    await player.toggle(a);
    player.leave('dm:bob');
    expect(player.viewOf(a).phase, VoicePhase.playing);
    player.leave('dm:ann');
    expect(player.viewOf(a).phase, VoicePhase.idle);
    await _settle();
    expect(gateway.handles.single.isDisposed, isTrue);
  });

  test('backgrounding and pulled headphones pause', () async {
    final a = voiceItem('a');
    await player.toggle(a);
    player.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(player.viewOf(a).phase, VoicePhase.paused);
    await player.toggle(a);
    session.noisy.add(null);
    expect(player.viewOf(a).phase, VoicePhase.paused);
  });

  test('a received one is unplayed until it plays; mine never is', () async {
    final theirs = voiceItem('a');
    expect(player.isUnplayed(theirs), isTrue);
    expect(player.isUnplayed(voiceItem('b', isReceived: false)), isFalse);
    await player.toggle(theirs);
    expect(player.isUnplayed(theirs), isFalse);
  });

  test('a download shows progress and can be cancelled', () async {
    final a = voiceItem('a');
    loader.gate = Completer<void>();
    final going = player.toggle(a);
    await _settle();
    expect(player.viewOf(a).phase, VoicePhase.loading);
    expect(player.viewOf(a).download, 0.5);
    await player.toggle(a);
    expect(loader.lastCancel!.isCancelled, isTrue);
    loader.gate!.complete();
    await going;
    expect(player.viewOf(a).phase, VoicePhase.idle);
    expect(gateway.handles, isEmpty);
    expect(loader.released, ['/uploads/a.m4a']);
  });

  test('a failed download says why and can be tried again', () async {
    final a = voiceItem('a');
    loader.failure = const AttachmentException('No connection.');
    await player.toggle(a);
    expect(player.viewOf(a).phase, VoicePhase.failed);
    expect(player.viewOf(a).error, 'No connection.');
    loader.failure = null;
    await player.toggle(a);
    expect(player.viewOf(a).phase, VoicePhase.playing);
  });

  test('a file the phone cannot play fails without throwing', () async {
    gateway.failure = StateError('bad');
    final a = voiceItem('a');
    await player.toggle(a);
    expect(player.viewOf(a).phase, VoicePhase.failed);
  });
}
