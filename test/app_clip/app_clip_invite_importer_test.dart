import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:connectum/core/routes/app_clip_invite_importer.dart';
import 'package:connectum/core/routes/deep_link_service.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_clip.dart';

class _Store extends SessionStore {
  _Store() : super(storage: const FlutterSecureStorage());

  final failingKeys = <String>{};
  final writes = <String>[];

  @override
  Future<void> writeValue(String key, String value) async {
    if (failingKeys.contains(key)) throw StateError('write failed');
    writes.add(key);
    return super.writeValue(key, value);
  }
}

class _Launch {
  _Launch(this.store, this.source) {
    links = DeepLinkService(
      AppLinks(),
      store,
      ConnectivityService(),
      const NoInstallReferrerSource(),
    );
    importer = AppClipInviteImporter(
      source,
      store,
      links,
      nativeTimeout: const Duration(milliseconds: 200),
      storageTimeout: const Duration(milliseconds: 200),
    );
    links.appClip = importer;
  }

  final _Store store;
  final FakeAppClipInviteSource source;
  late final DeepLinkService links;
  late final AppClipInviteImporter importer;
}

int _ago(Duration d) => DateTime.now().subtract(d).millisecondsSinceEpoch;

const _org = 'https://connectum.app/connect/Y2NHGHP6';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Store store;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    store = _Store();
  });

  Future<_Launch> launch(
    FakeAppClipInviteSource source, {
    bool isRestart = false,
  }) async {
    final l = _Launch(store, source);
    if (isRestart) await l.links.restoreStored();
    return l;
  }

  group('import', () {
    test(
      'a valid record becomes the pending invite, saved from its capture time',
      () async {
        final at = _ago(const Duration(hours: 1));
        final source = FakeAppClipInviteSource(
          read: clipRecord(receivedAtMs: at),
        );
        final l = await launch(source);
        await l.importer.run();
        expect(l.links.pending.value?.code, 'Y2NHGHP6');
        expect(l.links.pendingSavedAt?.millisecondsSinceEpoch, at);
        expect(await store.readValue('connect.pending'), _org);
        expect(await store.readValue('connect.pending.at'), '$at');
        expect(source.acked, ['h-1']);
        expect(
          await store.readValue('connect.import'),
          contains('"acked":true'),
        );
        expect(l.links.showScanHint.value, isFalse);
      },
    );

    test(
      'org and branch stay exact: Café & Bar+Co, %20, person link',
      () async {
        final url = ConnectLinkParser.link(
          'KVZDHDQD',
          org: 'Y2NHGHP6',
          branch: 'Café & Bar+Co',
        );
        expect(url, contains('Caf%C3%A9%20%26%20Bar%2BCo'));
        final l = await launch(
          FakeAppClipInviteSource(
            read: clipRecord(
              url: url,
              receivedAtMs: _ago(const Duration(minutes: 1)),
            ),
          ),
        );
        await l.importer.run();
        final t = l.links.pending.value;
        expect(t?.code, 'KVZDHDQD');
        expect(t?.org, 'Y2NHGHP6');
        expect(t?.branch, 'Café & Bar+Co');
        expect(await store.readValue('connect.pending'), url);
      },
    );

    test('a raw %20 branch is kept as a space', () async {
      final l = await launch(
        FakeAppClipInviteSource(
          read: clipRecord(
            url: '$_org?branch=Head%20office',
            receivedAtMs: _ago(const Duration(minutes: 1)),
          ),
        ),
      );
      await l.importer.run();
      expect(l.links.pending.value?.branch, 'Head office');
    });

    test(
      'persist comes before the receipt and the receipt before the ack',
      () async {
        final source = FakeAppClipInviteSource(
          read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
        );
        String? atAck;
        source.onAck = (id) async {
          atAck =
              [
                await store.readValue('connect.pending'),
                await store.readValue('connect.pending.at'),
                await store.readValue('connect.import'),
              ].every((v) => v != null)
              ? 'all stored'
              : 'missing';
        };
        final l = await launch(source);
        await l.importer.run();
        expect(atAck, 'all stored');
        expect(
          store.writes.indexOf('connect.pending'),
          lessThan(store.writes.indexOf('connect.import')),
        );
      },
    );

    test('runs once per process', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      final l = await launch(source);
      await l.importer.run();
      await l.importer.run();
      expect(source.reads, 1);
    });
  });

  group('precedence', () {
    test('a fresh explicit link wins and the record stays for later', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      final l = await launch(source);
      l.links.receive('https://connectum.app/connect/ABCD2345');
      await l.importer.run();
      expect(l.links.pending.value?.code, 'ABCD2345');
      expect(source.acked, isEmpty);
      expect(await store.readValue('connect.import'), isNull);
    });

    test('an unexpired pending invite wins over the record', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      final l = await launch(source);
      l.links.keep(ConnectLinkParser.parse('ABCD2345').value!);
      await l.importer.run();
      expect(l.links.pending.value?.code, 'ABCD2345');
      expect(source.acked, isEmpty);
    });

    test('an expired pending invite does not block the import', () async {
      final l1 = await launch(FakeAppClipInviteSource());
      await store.writeValue(
        'connect.pending',
        'https://connectum.app/connect/ABCD2345',
      );
      await store.writeValue(
        'connect.pending.at',
        '${_ago(const Duration(hours: 30))}',
      );
      await l1.links.restoreStored();
      expect(l1.links.pending.value, isNull);
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value?.code, 'Y2NHGHP6');
    });

    test(
      'a late native result never overwrites a newer explicit link',
      () async {
        final gate = Completer<AppClipRead>();
        final source = FakeAppClipInviteSource()..onRead = () => gate.future;
        final l = await launch(source);
        final done = l.importer.run();
        await Future<void>.delayed(Duration.zero);
        l.links.receive('https://connectum.app/connect/ABCD2345?branch=Pune');
        gate.complete(
          clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
        );
        await done;
        expect(l.links.pending.value?.code, 'ABCD2345');
        expect(l.links.pending.value?.branch, 'Pune');
        expect(
          await store.readValue('connect.pending'),
          'https://connectum.app/connect/ABCD2345?branch=Pune',
        );
        expect(source.acked, ['h-1'], reason: 'older record discarded by id');
      },
    );

    test(
      'an explicit link during the persist write keeps its own storage',
      () async {
        final l = await launch(
          FakeAppClipInviteSource(
            read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
          ),
        );
        final stamp = l.links.explicitStamp;
        final target = ConnectLinkParser.parse(_org).value!;
        final write = l.links.keepImported(
          target,
          DateTime.now(),
          stamp: stamp,
        );
        l.links.receive('https://connectum.app/connect/ABCD2345');
        expect(await write, isFalse);
        expect(l.links.pending.value?.code, 'ABCD2345');
        expect(
          await store.readValue('connect.pending'),
          'https://connectum.app/connect/ABCD2345',
        );
      },
    );
  });

  group('validation', () {
    final cases = <String, AppClipRead>{
      'expired': clipRecord(receivedAtMs: _ago(const Duration(hours: 25))),
      'just past 24 hours': clipRecord(
        receivedAtMs: _ago(const Duration(hours: 24, seconds: 1)),
      ),
      'zero time': clipRecord(receivedAtMs: 0),
      'negative time': clipRecord(receivedAtMs: -5),
      'time in the future': clipRecord(
        receivedAtMs: _ago(const Duration(hours: -2)),
      ),
      'missing time': clipRecord(receivedAtMs: null),
      'version 2': clipRecord(
        version: 2,
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'no version': clipRecord(
        version: null,
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'bad host': clipRecord(
        url: 'https://evil.example/connect/Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'host lookalike': clipRecord(
        url: 'https://connectum.app.evil.example/connect/Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'bad code': clipRecord(
        url: 'https://connectum.app/connect/SHORT',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'wrong path': clipRecord(
        url: 'https://connectum.app/other/Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'http': clipRecord(
        url: 'http://connectum.app/connect/Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'custom scheme': clipRecord(
        url: 'connectum:Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'bare code': clipRecord(
        url: 'Y2NHGHP6',
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
      'no url': clipRecord(
        url: null,
        receivedAtMs: _ago(const Duration(minutes: 1)),
      ),
    };
    for (final entry in cases.entries) {
      test('${entry.key} is acknowledged and dropped', () async {
        final source = FakeAppClipInviteSource(read: entry.value);
        final l = await launch(source);
        await l.importer.run();
        expect(l.links.pending.value, isNull);
        expect(source.acked, ['h-1']);
        expect(await store.readValue('connect.pending'), isNull);
        expect(await store.readValue('connect.import'), isNull);
      });
    }

    test(
      'a record without a usable id cannot be acknowledged and is not imported',
      () async {
        for (final id in [null, '', 'x' * 129]) {
          final source = FakeAppClipInviteSource(
            read: clipRecord(
              id: id,
              receivedAtMs: _ago(const Duration(minutes: 1)),
            ),
          );
          final l = await launch(source);
          await l.importer.run();
          expect(l.links.pending.value, isNull);
          expect(source.acked, isEmpty);
        }
      },
    );
  });

  group('failures', () {
    test('a native failure imports nothing and acknowledges nothing', () async {
      final source = FakeAppClipInviteSource(
        read: const AppClipRead.failure('not_configured'),
      );
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value, isNull);
      expect(source.acked, isEmpty);
    });

    test('a thrown read is a failure, not a crash', () async {
      final source = FakeAppClipInviteSource()
        ..onRead = () async => throw StateError('boom');
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value, isNull);
    });

    test('a slow native read times out and startup continues', () async {
      final source = FakeAppClipInviteSource()
        ..onRead = () => Completer<AppClipRead>().future;
      final l = await launch(source);
      final watch = Stopwatch()..start();
      await l.importer.run();
      expect(watch.elapsedMilliseconds, lessThan(1500));
      expect(l.links.pending.value, isNull);
    });

    test('a failed persist leaves the native record for a retry', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      store.failingKeys.add('connect.pending');
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value, isNull);
      expect(source.acked, isEmpty);
      expect(await store.readValue('connect.import'), isNull);
      store.failingKeys.clear();
      final retry = await launch(source, isRestart: true);
      await retry.importer.run();
      expect(retry.links.pending.value?.code, 'Y2NHGHP6');
      expect(source.acked, ['h-1']);
    });

    test('a failed receipt write keeps the invite and skips the ack', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      store.failingKeys.add('connect.import');
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value?.code, 'Y2NHGHP6');
      expect(source.acked, isEmpty);
      // The next launch sees the same record next to the same stored invite.
      store.failingKeys.clear();
      final again = await launch(source, isRestart: true);
      expect(again.links.pending.value?.code, 'Y2NHGHP6');
      await again.importer.run();
      expect(source.acked, ['h-1']);
      expect(await store.readValue('connect.import'), contains('"acked":true'));
    });
  });

  group('acknowledge and replay', () {
    test('an ack failure leaves the persisted invite usable', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      )..isAckOk = false;
      final l = await launch(source);
      await l.importer.run();
      expect(l.links.pending.value?.code, 'Y2NHGHP6');
      expect(
        await store.readValue('connect.import'),
        contains('"acked":false'),
      );
    });

    test(
      'a crash after the persist and before the ack: no duplicate on the next launch',
      () async {
        final source = FakeAppClipInviteSource(
          read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
        )..onAck = (_) async => throw StateError('process died');
        final l = await launch(source);
        await l.importer.run();
        expect(source.acked, isEmpty);
        final second = FakeAppClipInviteSource(read: source.next);
        final again = await launch(second, isRestart: true);
        final before = again.links.pending.value;
        await again.importer.run();
        expect(second.acked, ['h-1']);
        expect(
          again.links.pending.value,
          same(before),
          reason: 'not shown twice',
        );
        expect(
          await store.readValue('connect.import'),
          contains('"acked":true'),
        );
      },
    );

    test('the receipt stops a replay after the invite was dismissed', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      )..isAckOk = false;
      final l = await launch(source);
      await l.importer.run();
      await l.links.clear();
      source.isAckOk = true;
      final again = await launch(source, isRestart: true);
      await again.importer.run();
      expect(again.links.pending.value, isNull);
      expect(source.acked, ['h-1']);
    });

    test(
      'the receipt is kept while the invite is pending and dropped after',
      () async {
        final source = FakeAppClipInviteSource(
          read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
        );
        final l = await launch(source);
        await l.importer.run();
        final next = await launch(source, isRestart: true);
        await next.importer.run();
        expect(await store.readValue('connect.import'), isNotNull);
        await next.links.clear();
        final last = await launch(source, isRestart: true);
        await last.importer.run();
        expect(await store.readValue('connect.import'), isNull);
      },
    );

    test('a stale ack leaves a newer record in place', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(
          id: 'old',
          receivedAtMs: _ago(const Duration(minutes: 2)),
        ),
      );
      source.onAck = (_) async {
        source.next = clipRecord(
          id: 'new',
          receivedAtMs: _ago(const Duration(minutes: 1)),
        );
      };
      final l = await launch(source);
      await l.importer.run();
      expect(source.next?.record?.id, 'new');
    });

    test('a duplicate launch finds nothing and changes nothing', () async {
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      await (await launch(source)).importer.run();
      final again = await launch(source, isRestart: true);
      final before = again.links.pending.value;
      await again.importer.run();
      expect(again.links.pending.value, same(before));
      expect(source.acked, ['h-1']);
    });

    test('runFirstStart imports on every start, not only the first', () async {
      await store.writeValue('install.first_start', 'done');
      final source = FakeAppClipInviteSource(
        read: clipRecord(receivedAtMs: _ago(const Duration(minutes: 1))),
      );
      final l = await launch(source);
      await l.links.runFirstStart();
      expect(l.links.pending.value?.code, 'Y2NHGHP6');
    });
  });
}
