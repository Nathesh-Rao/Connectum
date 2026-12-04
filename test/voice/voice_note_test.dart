import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/voice/opus_caf.dart';
import 'package:connectum/data/voice/voice_file_loader.dart';
import 'package:connectum/features/conversation/voice/voice_waveform.dart';
import 'package:flutter_test/flutter_test.dart';

/// The tag the web's `attachFile.js` writes for a voice note, letter for
/// letter (docs/voice-message-parity.md, section 3).
const _web =
    '[ATTACHMENT:{"kind":"audio","name":"Voice note (0:05)","size":"","url":"/uploads/abc.webm","type":"audio/webm"}]';

void main() {
  group('peaks', () {
    test('64 parts, the loudest reading of each', () {
      final levels = [for (var i = 0; i < 640; i++) i / 640];
      final peaks = VoiceNote.peaks(levels);
      expect(peaks, hasLength(64));
      expect(peaks.first, (9 / 640 * 100).round());
      expect(peaks.last, (639 / 640 * 100).round());
    });

    test('fewer readings than parts, none, and out of range', () {
      expect(VoiceNote.peaks([0.5]), List.filled(64, 50));
      expect(VoiceNote.peaks([]), List.filled(64, 0));
      expect(VoiceNote.peaks([4, -1]).toSet(), {100, 0});
    });

    test('a reading in dBFS becomes 0 to 1', () {
      expect(VoiceNote.level(-160), 0);
      expect(VoiceNote.level(double.nan), 0);
      expect(VoiceNote.level(-25), 0.5);
      expect(VoiceNote.level(0), 1);
    });

    test('a message has its own shape, the same every time', () {
      final a = VoiceNote.shapeOf('/uploads/a.m4a');
      expect(a, hasLength(64));
      expect(a, VoiceNote.shapeOf('/uploads/a.m4a'));
      expect(a, isNot(VoiceNote.shapeOf('/uploads/b.m4a')));
      expect(a.every((v) => v >= 0.12 && v <= 1), isTrue);
      expect(VoiceNote.shapeOf(''), hasLength(64));
    });

    test('bars are fitted to the width', () {
      expect(VoiceWaveform.fit([0.1, 0.9, 0.2, 0.3], 2), [0.9, 0.3]);
      expect(VoiceWaveform.fit([0, 1], 3), [0, 0.5, 1]);
      expect(VoiceWaveform.fit([], 2), [0, 0]);
      expect(VoiceWaveform.fit([1], 0), isEmpty);
    });
  });

  test('length text', () {
    expect(VoiceNote.clock(0), '0:00');
    expect(VoiceNote.clock(5), '0:05');
    expect(VoiceNote.clock(754), '12:34');
    expect(VoiceNote.clock(3700), '61:40');
    expect(VoiceNote.secondsOf(const Duration(milliseconds: 400)), 1);
    expect(VoiceNote.secondsOf(const Duration(milliseconds: 5900)), 5);
    expect(VoiceNote.secondsInName('Voice note (12:34)'), 754);
    expect(VoiceNote.secondsInName('holiday (2024).mp3'), isNull);
  });

  test('speeds go round', () {
    expect(VoiceNote.nextSpeed(1), 1.5);
    expect(VoiceNote.nextSpeed(1.5), 2);
    expect(VoiceNote.nextSpeed(2), 1);
    expect(VoiceNote.speedText(1), '1×');
    expect(VoiceNote.speedText(1.5), '1.5×');
  });

  group('the message', () {
    test('a web voice note reads as one, its length from the name', () {
      final tag = AttachmentMessage.voiceOf(_web)!;
      expect(tag.isVoice, isTrue);
      expect(tag.dur, isNull);
      expect(tag.seconds, 5);
      expect(tag.label, 'Voice note (0:05)');
      expect(AttachmentMessage.shortOf(_web), 'Voice note (0:05)');
      expect(AttachmentMessage.quoteOf(_web), 'Voice message (0:05)');
      // Sent again (a forward), the web tag is unchanged.
      expect(tag.build(), _web);
    });

    test('what the phone sends: the web keys and types, plus dur', () {
      final upload = PendingUpload(
        id: '1',
        file: const PickedAttachment(
          kind: 'audio',
          path: '/tmp/x.m4a',
          name: 'Voice note (0:07)',
          mime: 'audio/mp4',
          bytes: 42000,
          durationSeconds: 7,
        ),
        uploaded: const UploadedFile(url: '/uploads/n.m4a', type: 'audio/mp4'),
      );
      final text = AttachmentSender.tagOf(upload).build();
      final json = jsonDecode(text.substring(12, text.length - 1)) as Map;
      expect(json.keys.toList(), [
        'kind',
        'name',
        'size',
        'url',
        'type',
        'dur',
      ]);
      expect(json, {
        'kind': 'audio',
        'name': 'Voice note (0:07)',
        'size': '41 KB',
        'url': '/uploads/n.m4a',
        'type': 'audio/mp4',
        'dur': 7,
      });
    });

    test('a sealed one carries e2e after dur', () {
      const tag = AttachmentTag(
        kind: 'audio',
        name: 'Voice note (0:07)',
        size: '1 KB',
        url: '/uploads/n.e2e',
        type: 'audio/mp4',
        dur: 7,
        e2eKey: 'k',
        e2eIv: 'i',
      );
      final back = AttachmentMessage.voiceOf(tag.build())!;
      expect(back.isEncrypted, isTrue);
      expect(back.seconds, 7);
      expect(tag.build(), endsWith('"dur":7,"e2e":{"key":"k","iv":"i"}}]'));
    });

    test('a bad dur is ignored; words make it an ordinary line', () {
      final tag = AttachmentMessage.voiceOf(
        '[ATTACHMENT:{"kind":"audio","name":"a","url":"/uploads/a.ogg","dur":"9"}]',
      )!;
      expect(tag.seconds, isNull);
      expect(tag.label, 'Voice note');
      expect(AttachmentMessage.voiceOf('listen $_web'), isNull);
      // A forward repeats the name as the words.
      expect(AttachmentMessage.voiceOf('Voice note (0:05) $_web'), isNotNull);
    });
  });

  group('format and size', () {
    test('what is recorded is a type the server takes', () {
      expect(VoiceNote.mime, 'audio/mp4');
      expect(
        VoiceNote.uploadName(DateTime.fromMillisecondsSinceEpoch(12)),
        'voice-note-12.m4a',
      );
    });

    test('the longest take stays under the server limit', () {
      final bytes = VoiceNote.bitRate / 8 * VoiceNote.maxLength.inSeconds;
      // Room for the container.
      expect(bytes * 1.2, lessThan(AttachmentRepository.limitOf('audio')));
      expect(AttachmentRepository.limitOf('audio'), 8 * 1024 * 1024);
    });

    test('a saved copy has a usable name', () {
      expect(
        VoiceNote.saveName('Voice note (0:07)', 'audio/mp4'),
        'Voice note (0-07).m4a',
      );
      expect(
        VoiceNote.saveName('Voice note (0:07)', 'audio/webm'),
        endsWith('.webm'),
      );
    });

    test('only WebM and Ogg need repackaging on iOS', () {
      AttachmentTag t(String type, String url) => AttachmentTag(
        kind: 'audio',
        name: 'x',
        size: '',
        url: url,
        type: type,
      );
      expect(
        VoiceFileLoader.needsRepackage(t('audio/webm', '/uploads/a.webm')),
        isTrue,
      );
      expect(
        VoiceFileLoader.needsRepackage(t('audio/ogg', '/uploads/a.e2e')),
        isTrue,
      );
      expect(VoiceFileLoader.needsRepackage(t('', '/uploads/a.webm')), isTrue);
      expect(
        VoiceFileLoader.needsRepackage(t('audio/mp4', '/uploads/a.m4a')),
        isFalse,
      );
    });
  });

  group('repackaging for iOS', () {
    Uint8List read(String name) =>
        File('test/fixtures/voice/$name').readAsBytesSync();

    String chunkTypes(Uint8List caf) {
      final data = ByteData.sublistView(caf);
      final out = <String>[];
      var at = 8;
      while (at < caf.length) {
        out.add(String.fromCharCodes(caf, at, at + 4));
        at += 12 + data.getInt64(at + 4);
      }
      expect(at, caf.length);
      return out.join(' ');
    }

    // The real Chrome recording and its Ogg twin (as Firefox writes it): the
    // same 41 packets of 60 ms.
    for (final name in ['chrome.webm', 'opus.ogg']) {
      test(name, () {
        final caf = OpusCaf.convert(read(name))!;
        expect(String.fromCharCodes(caf, 0, 4), 'caff');
        expect(chunkTypes(caf), 'desc pakt data');
        final data = ByteData.sublistView(caf);
        expect(data.getFloat64(20), 48000);
        expect(String.fromCharCodes(caf, 28, 32), 'opus');
        expect(data.getUint32(40), 2880);
        expect(data.getUint32(44), 1);
        expect(data.getInt64(64), 41);
      });
    }

    test('a cut-off or foreign file never throws', () {
      final webm = read('chrome.webm');
      expect(OpusCaf.convert(webm.sublist(0, webm.length ~/ 2)), isNotNull);
      expect(OpusCaf.convert(webm.sublist(0, 40)), isNull);
      expect(OpusCaf.convert(Uint8List.fromList(List.filled(64, 7))), isNull);
      expect(OpusCaf.convert(Uint8List(0)), isNull);
      for (var i = 4; i < 400; i += 7) {
        final broken = Uint8List.fromList(webm)..[i] = 0xFF;
        OpusCaf.convert(broken);
      }
    });

    test('samples of a packet from its first byte', () {
      expect(OpusCaf.samplesOf(Uint8List.fromList([3 << 3])), 2880);
      expect(OpusCaf.samplesOf(Uint8List.fromList([(31 << 3) | 1])), 1920);
      expect(OpusCaf.samplesOf(Uint8List.fromList([(31 << 3) | 3, 3])), 2880);
    });
  });
}
