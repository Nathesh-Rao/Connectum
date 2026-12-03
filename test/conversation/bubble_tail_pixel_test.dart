import 'dart:typed_data';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/conversation/widgets/bubble_shape.dart';
import 'package:connectum/features/inbox/widgets/inbox_card_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _ratio = 4.0;
const _boundary = ValueKey('tail-boundary');

final _data = FormCardData(
  id: '215',
  caption: 'Help ticket',
  structure: 'help_ticket',
  scope: 'user',
  by: 'bruno',
  ts: DateTime(2026, 11, 20, 9).millisecondsSinceEpoch,
  entries: const [FormEntry(name: 'title', caption: 'Title', text: 'Printer')],
);

Future<void> _pump(WidgetTester t, Widget card) async {
  t.view.physicalSize = const Size(360, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: RepaintBoundary(
            key: _boundary,
            child: ColoredBox(
              color: AppColors.ink,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: SizedBox(width: 320, child: card),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// The pixels of the boundary, read by a point measured from the top outer
/// corner of the card's box: [dx] in from the tail side, [dy] down.
class _Pixels {
  _Pixels(this._bytes, this._width, this._card, this._isRight);

  final ByteData _bytes;
  final int _width;
  final Rect _card;
  final bool _isRight;

  static Future<_Pixels> of(
    WidgetTester t,
    Finder card, {
    required bool isRight,
  }) async {
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
    final origin = t.getTopLeft(find.byKey(_boundary));
    final rect = t.getRect(card).shift(-origin);
    final result = await t.runAsync(() async {
      final image = await box.toImage(pixelRatio: _ratio);
      final bytes = await image.toByteData();
      final width = image.width;
      image.dispose();
      return (bytes!, width);
    });
    return _Pixels(result!.$1, result.$2, rect, isRight);
  }

  Color at(double dx, double dy) {
    final x = _isRight ? _card.right - dx : _card.left + dx;
    final px = (x * _ratio).floor() - (_isRight ? 1 : 0);
    final py = ((_card.top + dy) * _ratio).floor();
    final i = (py * _width + px) * 4;
    return Color.fromARGB(
      _bytes.getUint8(i + 3),
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    );
  }
}

Matcher _isColor(Color want) => predicate<Color>(
  (c) =>
      (c.r - want.r).abs() < 0.01 &&
      (c.g - want.g).abs() < 0.01 &&
      (c.b - want.b).abs() < 0.01,
  'the colour $want',
);

/// Well inside the tail, clear of the stroke.
const _tailPoints = [Offset(4.5, 1.5), Offset(5.25, 2.5), Offset(5.5, 3.5)];

/// Across the join of the tail (0 to 6) and the card's body.
final _seam = [
  for (var x = 4.5; x <= 12; x += 0.25)
    for (final y in const [1.25, 2.0, 2.75]) Offset(x, y),
];

void main() {
  final sides = {
    'received, group sender': (false, ChatPalette.forSender('Bruno Ray')),
    'received, direct chat': (false, ChatPalette.forName('Priya')),
    'mine': (true, ChatPalette.forName('Priya')),
  };

  Widget formCard(
    bool isMine,
    ChatPalette side, {
    bool hasTail = true,
    VoidCallback? onEdit,
  }) => AppFormCard(
    data: _data,
    isSent: isMine,
    onTap: () {},
    onEdit: onEdit,
    palette: side,
    bubbleShape: RecordBubbleFrame.shapeOf(
      side,
      isMine: isMine,
      hasTail: hasTail,
      isRtl: false,
    ),
    bubbleGutter: RecordBubbleFrame.gutterOf(isMine: isMine),
  );

  Widget plainCard(bool isMine, ChatPalette side, {bool hasTail = true}) =>
      InboxCardFrame(
        leading: const SizedBox.square(dimension: 32),
        title: 'Leave request',
        idText: '#7',
        status: InboxCardStatus.pending,
        statusLabel: 'Pending',
        isExpanded: false,
        onToggle: () {},
        bubbleShape: RecordBubbleFrame.shapeOf(
          side,
          isMine: isMine,
          hasTail: hasTail,
          isRtl: false,
        ),
        bubbleGutter: RecordBubbleFrame.gutterOf(isMine: isMine),
      );

  final body = find.byType(AnimatedContainer);

  for (final MapEntry(key: name, value: (isMine, side)) in sides.entries) {
    for (final hasEdit in [false, true]) {
      testWidgets('$name${hasEdit ? ', with the pencil' : ''}: the tail is the '
          'header band, with no seam', (t) async {
        await _pump(t, formCard(isMine, side, onEdit: hasEdit ? () {} : null));
        expect(t.takeException(), isNull);
        final card = body.first;
        final px = await _Pixels.of(t, card, isRight: isMine);
        final band = side.strongFor(isMine: isMine);
        for (final p in [..._tailPoints, ..._seam]) {
          expect(px.at(p.dx, p.dy), _isColor(band), reason: '$p');
        }
        // Down the join, under the tail's height the side stroke takes over.
        for (var y = 1.0; y < 30; y += 0.25) {
          expect(
            px.at(6.25, y),
            anyOf(
              _isColor(band),
              _isColor(side.recordBorderFor(isMine: isMine)),
            ),
            reason: 'y $y',
          );
        }
        // Below the band the gutter is outside the body again.
        expect(px.at(10, 45), _isColor(AppColors.white));
        if (hasEdit) {
          final edit = t.getRect(
            find
                .ancestor(
                  of: find.byIcon(Icons.edit_outlined),
                  matching: find.byType(GestureDetector),
                )
                .first,
          );
          final outer = t.getRect(card);
          expect(
            outer.right - edit.right,
            6 + (isMine ? AppSpacing.bubbleTailWidth : 0),
          );
        }
      });
    }

    testWidgets('$name: a card with no band has a solid tail in the border '
        'colour', (t) async {
      await _pump(t, plainCard(isMine, side));
      final px = await _Pixels.of(
        t,
        find.byType(InboxCardFrame),
        isRight: isMine,
      );
      final border = side.recordBorderFor(isMine: isMine);
      for (final p in [
        ..._tailPoints,
        const Offset(6.25, 2),
        const Offset(6.25, 6),
      ]) {
        expect(px.at(p.dx, p.dy), _isColor(border), reason: '$p');
      }
      expect(px.at(9, 4), isNot(_isColor(border)));
      expect(px.at(3, 20), _isColor(AppColors.ink));
    });

    testWidgets('$name: no tail on a later card of a run', (t) async {
      for (final (card, finder) in [
        (formCard(isMine, side, hasTail: false), body),
        (plainCard(isMine, side, hasTail: false), find.byType(InboxCardFrame)),
      ]) {
        await _pump(t, card);
        final px = await _Pixels.of(t, finder.first, isRight: isMine);
        for (final p in _tailPoints) {
          final c = px.at(p.dx, p.dy);
          expect(c, isNot(_isColor(side.strongFor(isMine: isMine))));
          expect(c, isNot(_isColor(side.recordBorderFor(isMine: isMine))));
        }
      }
    });
  }
}
