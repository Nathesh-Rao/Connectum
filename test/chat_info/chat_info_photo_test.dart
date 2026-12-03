import 'dart:convert';
import 'dart:typed_data';

import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/conversation.dart';
import 'package:connectum/features/chat_info/models/chat_info.dart';
import 'package:connectum/features/chat_info/widgets/chat_info_body.dart';
import 'package:connectum/features/chat_info/widgets/chat_info_members.dart';
import 'package:connectum/features/tickets/models/ticket_detail_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Conversation _group(String id, String title, List<String> members) =>
    Conversation(
      convId: 'group:$id',
      kind: 'group',
      title: title,
      members: members,
      memberCount: members.length,
    );

Future<void> _small(WidgetTester t) async {
  t.view.physicalSize = const Size(320, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _app(Widget child, {double scale = 1.3}) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: c!,
  ),
  home: child,
);

Widget _opener({required String? picture}) => Scaffold(
  body: Builder(
    builder: (context) => TextButton(
      onPressed: () => AppAvatarPhotoViewer.open(
        context,
        name: 'Priya Sharma',
        picture: picture,
        heroTag: 'h',
      ),
      child: const Text('open'),
    ),
  ),
);

void main() {
  group('photo viewer', () {
    testWidgets('no photo: a large letter avatar and the words', (t) async {
      await t.pumpWidget(_app(_opener(picture: null)));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.text('No profile photo'), findsOneWidget);
      expect(find.text('Priya Sharma'), findsOneWidget);
      final big = t.widget<AppAvatar>(find.byType(AppAvatar));
      expect(big.size, greaterThan(100));
    });

    testWidgets('loading, then the picture, and the close button leaves', (
      t,
    ) async {
      final key = AvatarImages.registerMemory(_png);
      await t.pumpWidget(_app(_opener(picture: key)));
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byType(AppSpinner), findsOneWidget);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(AppSpinner), findsNothing);
      await t.tap(find.bySemanticsLabel('Close'));
      await t.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('an unreadable picture shows the error and Retry', (t) async {
      final key = AvatarImages.registerMemory(Uint8List.fromList([1, 2, 3]));
      await t.pumpWidget(_app(_opener(picture: key)));
      await t.tap(find.text('open'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(find.text("The photo can't be shown."), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pump(const Duration(milliseconds: 500));
    });

    testWidgets('double tap zooms in and again out', (t) async {
      final key = AvatarImages.registerMemory(_png);
      await t.pumpWidget(_app(_opener(picture: key)));
      await t.tap(find.text('open'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      double scale() => t
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      expect(scale(), 1);
      await t.tap(viewer);
      await t.pump(const Duration(milliseconds: 40));
      await t.tap(viewer);
      await t.pumpAndSettle();
      expect(scale(), greaterThan(1));
      await t.tap(viewer);
      await t.pump(const Duration(milliseconds: 40));
      await t.tap(viewer);
      await t.pumpAndSettle();
      expect(scale(), 1);
    });

    testWidgets('a swipe down leaves', (t) async {
      final key = AvatarImages.registerMemory(_png);
      await t.pumpWidget(_app(_opener(picture: key)));
      await t.tap(find.text('open'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      await t.fling(find.byType(InteractiveViewer), const Offset(0, 400), 1500);
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
    });
  });

  group('info page', () {
    test('groups in common: both people, plain groups only, by name', () {
      final all = [
        _group('b', 'Beta', ['me', 'ann']),
        _group('a', 'Alpha', ['ME', 'Ann', 'bob']),
        _group('c', 'Only me', ['me']),
        _group('d', 'Only ann', ['ann']),
        _group('care-ann', 'care', ['me', 'ann']),
        _group('rec-help-3', 'rec', ['me', 'ann']),
        const Conversation(convId: 'dm:ann', kind: 'dm', title: 'Ann'),
      ];
      final out = ChatInfoData.commonGroupsOf(all, me: 'me', peer: 'ann');
      expect([for (final c in out) c.title], ['Alpha', 'Beta']);
      expect(ChatInfoData.commonGroupsOf(all, me: 'me', peer: 'me'), isEmpty);
      expect(ChatInfoData.commonGroupsOf(all, me: '', peer: 'ann'), isEmpty);
    });

    ChatInfoData dm({
      List<TicketDetailRow> rows = const [],
      List<Conversation> groups = const [],
    }) => ChatInfoData(
      kind: ChatInfoKind.personal,
      conversation: const Conversation(
        convId: 'dm:ann',
        kind: 'dm',
        title: 'Ann Longname',
      ),
      subtitle: '@ann',
      rows: rows,
      commonGroups: groups,
    );

    testWidgets('only the given rows show, none when empty, text is copyable', (
      t,
    ) async {
      await _small(t);
      await t.pumpWidget(
        _app(
          Scaffold(
            body: ChatInfoBody(
              data: dm(
                rows: [
                  TicketDetailRow(
                    icon: Icons.alternate_email,
                    label: 'Username',
                    value: 'ann',
                    isCopyable: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Role'), findsNothing);
      expect(find.text('About'), findsNothing);
      expect(find.text('Email'), findsNothing);
      expect(find.text('Groups in common (0)'), findsNothing);
      expect(find.byType(SelectableText), findsOneWidget);
    });

    testWidgets('groups in common list, tap opens, no overflow at 320 / 1.3', (
      t,
    ) async {
      await _small(t);
      Conversation? opened;
      final long = 'A group with a really long name ' * 4;
      await t.pumpWidget(
        _app(
          Scaffold(
            body: ChatInfoBody(
              data: dm(
                rows: [
                  TicketDetailRow(
                    icon: Icons.badge_outlined,
                    label: 'Role',
                    value: 'Senior regional manager ' * 6,
                    isCopyable: true,
                  ),
                ],
                groups: [
                  _group('a', long, ['me', 'ann']),
                  _group('b', 'Beta', ['me', 'ann', 'bob']),
                ],
              ),
              onOpenGroup: (c) => opened = c,
            ),
          ),
        ),
      );
      expect(find.text('Groups in common (2)'), findsOneWidget);
      expect(find.text('3 members'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Beta'));
      await t.pump();
      await t.tap(find.text('Beta'));
      expect(opened?.title, 'Beta');
    });

    testWidgets(
      'a member avatar opens the photo, the row still opens the chat',
      (t) async {
        await _small(t);
        final photo = <String>[];
        final chat = <String>[];
        await t.pumpWidget(
          _app(
            Scaffold(
              body: SingleChildScrollView(
                child: ChatInfoMembers(
                  members: [
                    ChatInfoMember(
                      user: 'ann',
                      name: 'Ann with a very long name ' * 3,
                    ),
                    const ChatInfoMember(user: 'me', name: 'Me', isMe: true),
                  ],
                  hasSearch: false,
                  onOpen: (m) => chat.add(m.user),
                  onOpenPhoto: (m) => photo.add(m.user),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.byType(AppAvatar).first);
        expect(photo, ['ann']);
        expect(chat, isEmpty);
        await t.tap(find.textContaining('Ann with'));
        expect(chat, ['ann']);
        expect(find.text('You'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  });
}
