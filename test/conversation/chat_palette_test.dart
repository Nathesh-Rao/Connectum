import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Conversation _conv(String id, String kind, String title) =>
    Conversation(convId: id, kind: kind, title: title);

void main() {
  group('roles read at 4.5:1 for every hue', () {
    for (final p in ChatPalette.all) {
      test(p.hue.name, () {
        for (final pair in p.pairs) {
          expect(
            ChatPalette.contrast(pair.foreground, pair.background),
            greaterThanOrEqualTo(4.5),
            reason: '${p.hue.name}: ${pair.name}',
          );
        }
      });
    }

    test('many sampled names reach the same checked palettes', () {
      for (var i = 0; i < 500; i++) {
        final name = 'chat-$i-${String.fromCharCode(97 + i % 26)}';
        final p = ChatPalette.forName(name);
        expect(identical(p, ChatPalette.forName(name)), isTrue);
        expect(ChatPalette.all.contains(p), isTrue);
      }
    });
  });

  group('ticks', () {
    test('sent and read differ clearly on every hue', () {
      for (final p in ChatPalette.all) {
        final a = p.tickSent;
        final b = p.tickRead;
        final dist = (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
        expect(dist, greaterThan(0.2), reason: p.hue.name);
      }
    });
  });

  group('same colour as the chat list avatar', () {
    final chats = [
      _conv('dm:priya', 'dm', 'Priya Nair'),
      _conv('dm:li', 'dm', 'Li'),
      _conv('group:billing', 'group', 'Billing team'),
      _conv('group:rec-42', 'group', 'Ticket 42'),
      _conv('group:care-sam', 'group', 'Sam Care'),
      _conv('host:acme', 'host', 'Acme'),
      _conv('dm:x', 'dm', ''),
    ];
    for (final c in chats) {
      test(c.convId, () {
        final name = ConversationAvatarSpec.of(c).name;
        final palette = chatPaletteFor(c);
        final avatar = AvatarPalette.fromName(name);
        expect(palette.avatar.foreground, avatar.foreground);
        expect(palette.avatar.background, avatar.background);
        // The avatar widget is built from the same spec, with or without a
        // picture.
        expect(conversationAvatarFor(c).name, name);
        expect(
          conversationAvatarFor(
            Conversation(
              convId: c.convId,
              kind: c.kind,
              title: c.title,
              avatar: 'asset:photo',
            ),
          ).name,
          name,
        );
      });
    }

    test('the list colour output is unchanged', () {
      // Pinned values of AvatarPalette.fromName.
      for (final e in _pinned.entries) {
        final c = AvatarPalette.fromName(e.key);
        expect(c.foreground.toARGB32(), e.value.$1, reason: e.key);
        expect(c.background.toARGB32(), e.value.$2, reason: e.key);
      }
    });
  });
}

// Pinned output of AvatarPalette.fromName (the chat list colours).
const _pinned = <String, (int, int)>{
  'Priya Nair': (0xff972e9e, 0xfffae4fb),
  'Li': (0xff086391, 0xffe4f4fb),
  'Billing team': (0xff7229a3, 0xfff2e4fb),
  'Ticket 42': (0xff0e47aa, 0xffe4edfb),
  'Sam Care': (0xff495d79, 0xffe4eefb),
  'Acme': (0xff2d7674, 0xffe4fbfa),
  'Zed': (0xff0b6d8e, 0xffe4f5fb),
  'Ann': (0xff972e9e, 0xfffae4fb),
  'Bob K': (0xff0c5997, 0xffe4f1fb),
  '': (0xff4a5b7a, 0xffedf2fa),
};
