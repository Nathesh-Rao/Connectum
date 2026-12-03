// Bug 5: when a person changes their picture, the open chat shows it at once.
import 'dart:async';
import 'dart:io';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/attachment_cache.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/conversation_repository.dart';
import 'package:connectum/data/repositories/people_avatars.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_socket.dart';

class _Socket extends Fake implements SocketService {
  final controller = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get events => controller.stream;

  @override
  bool isCurrent(Map<String, dynamic> event) => true;
}

class _Conversations extends Fake implements ConversationRepository {
  final set = <(String, String?)>[];

  @override
  Future<void> setPeerAvatar(String username, String? url) async =>
      set.add((username, url));
}

/// Nothing cached; every download is counted and held until [done].
class _Cache extends Fake implements AttachmentCache {
  int fetches = 0;
  final done = Completer<File>();

  @override
  Future<File?> cached(AttachmentTag tag) async => null;

  @override
  Future<File> fetch(
    AttachmentTag tag, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) {
    fetches++;
    return done.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('a profile event changes the avatar of an open chat', (
    tester,
  ) async {
    final socket = _Socket();
    final conversations = _Conversations();
    late PeopleAvatars avatars;
    await tester.runAsync(() async {
      final raw = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onCreate: (d, _) =>
              AppDatabase.migrate(d, 0, AppDatabase.schemaVersion),
        ),
      );
      avatars = PeopleAvatars(
        AppDatabase.withDatabase(raw),
        FakeStore(),
        socket,
        conversations,
      )..onInit();
    });
    // The stored row of this chat has no picture yet.
    const chat = Conversation(convId: 'dm:ana', kind: 'dm', title: 'ana');
    await tester.pumpWidget(
      MaterialApp(
        home: Obx(
          () => conversationAvatarFor(chat, learned: avatars.urlOf(chat.peer)),
        ),
      ),
    );
    String? picture() =>
        tester.widget<AppAvatar>(find.byType(AppAvatar)).picture;
    expect(picture(), isNull);

    Future<void> push(String? url) async {
      await tester.runAsync(() async {
        socket.controller.add({
          'type': 'profile',
          'user': 'Ana',
          'avatar': url,
        });
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    }

    await push('/uploads/first.png');
    expect(picture(), '/uploads/first.png');
    await push('/uploads/second.png');
    expect(picture(), '/uploads/second.png');
    expect(conversations.set.last, ('ana', '/uploads/second.png'));
    await push(null);
    expect(picture(), isNull);
  });

  test('a new picture is a new key in memory and on disk', () {
    final cache = _Cache();
    expect(
      CachedAvatarImage('/uploads/a.png', cache),
      isNot(CachedAvatarImage('/uploads/b.png', cache)),
    );
    expect(
      CachedAvatarImage('/uploads/a.png', cache),
      CachedAvatarImage('/uploads/a.png', cache),
    );
    AttachmentTag tag(String url) => AttachmentTag(
      kind: 'image',
      name: 'avatar',
      size: '',
      url: url,
      type: 'image/png',
    );
    expect(
      AttachmentCache.keyFor(tag('/uploads/a.png')),
      isNot(AttachmentCache.keyFor(tag('/uploads/b.png'))),
    );
  });

  testWidgets('the list, the header and a bubble share one download', (
    tester,
  ) async {
    final cache = _Cache();
    AvatarImages.cache = cache;
    addTearDown(() => AvatarImages.cache = null);
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            AppAvatar(name: 'Ana', picture: '/uploads/new.png', size: 28),
            AppAvatar(name: 'Ana', picture: '/uploads/new.png', size: 40),
            AppAvatar(name: 'Ana', picture: '/uploads/new.png', size: 56),
          ],
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    expect(cache.fetches, 1);
    cache.done.completeError(StateError('end of test'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    tester.takeException();
  });
}
