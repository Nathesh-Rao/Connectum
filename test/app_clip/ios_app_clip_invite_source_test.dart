import 'package:connectum/core/utils/utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('connectum/device');
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call);
          return handler(call);
        });
  }

  setUp(calls.clear);
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('not iOS: the channel is never called', () async {
    answer((_) async => null);
    final source = IosAppClipInviteSource(isIos: false);
    expect((await source.read()).kind, AppClipReadKind.none);
    expect(await source.ack('x'), isTrue);
    expect(calls, isEmpty);
    const none = NoAppClipInviteSource();
    expect((await none.read()).kind, AppClipReadKind.none);
    expect(await none.ack('x'), isTrue);
    expect(calls, isEmpty);
  });

  test('a record maps its four fields', () async {
    answer(
      (_) async => {
        'version': 1,
        'id': 'h-9',
        'url': 'https://connectum.app/connect/Y2NHGHP6',
        'receivedAtMs': 1700000000000,
      },
    );
    final read = await IosAppClipInviteSource(isIos: true).read();
    expect(read.kind, AppClipReadKind.record);
    expect(read.record?.id, 'h-9');
    expect(read.record?.version, 1);
    expect(read.record?.receivedAtMs, 1700000000000);
    expect(calls.single.method, 'readAppClipInvite');
  });

  test(
    'null is none; wrong field types arrive as nulls for validation',
    () async {
      answer((_) async => null);
      expect(
        (await IosAppClipInviteSource(isIos: true).read()).kind,
        AppClipReadKind.none,
      );
      answer(
        (_) async => {'version': '1', 'id': 5, 'url': 7, 'receivedAtMs': 'x'},
      );
      final odd = (await IosAppClipInviteSource(isIos: true).read()).record;
      expect(odd?.version, isNull);
      expect(odd?.id, isNull);
      expect(odd?.url, isNull);
      expect(odd?.receivedAtMs, isNull);
    },
  );

  test('a native error is a failure with its code, not none', () async {
    answer((_) async => throw PlatformException(code: 'not_configured'));
    final read = await IosAppClipInviteSource(isIos: true).read();
    expect(read.kind, AppClipReadKind.failure);
    expect(read.failure, 'not_configured');
  });

  test('a missing handler is a failure', () async {
    final read = await IosAppClipInviteSource(isIos: true).read();
    expect(read.kind, AppClipReadKind.failure);
  });

  test('ack sends the id; an error is false', () async {
    answer((_) async => true);
    final source = IosAppClipInviteSource(isIos: true);
    expect(await source.ack('h-9'), isTrue);
    expect(calls.single.method, 'ackAppClipInvite');
    expect(calls.single.arguments, 'h-9');
    answer((_) async => throw PlatformException(code: 'io_failed'));
    expect(await source.ack('h-9'), isFalse);
  });
}
