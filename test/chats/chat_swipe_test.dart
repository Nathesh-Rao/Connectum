import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/core/tour/widgets/tour_gesture_hint.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/debug/screenshots/data/studio_chats.dart';
import 'package:connectum/features/chats/chats_controller.dart';
import 'package:connectum/features/chats/chats_tour.dart';
import 'package:connectum/features/chats/chats_view.dart';
import 'package:connectum/features/chats/models/chat_filter.dart';
import 'package:connectum/features/chats/widgets/conversation_tile.dart';
import 'package:connectum/features/chats/widgets/record_rename_sheet.dart';
import 'package:connectum/features/home_shell/home_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../core/tour/tour_test_support.dart';

const _daniel = 'Daniel Okafor';
const _record = 'Purchase #1042: monitors';
const _hana = 'Hana Sato';

/// A tile on its own, with counted actions.
class _Rows {
  final swipe = AppSwipeController();
  final ran = <String>[];
  var taps = 0;

  AppSwipeAction action(
    String label, {
    bool isDestructive = false,
    VoidCallback? onTap,
  }) => AppSwipeAction(
    icon: Icons.star,
    label: label,
    isDestructive: isDestructive,
    onTap: onTap ?? () => ran.add(label),
  );

  Widget host({
    List<String> actions = const ['Pin', 'Mute'],
    String? destructive,
    VoidCallback? onDestructive,
    TextDirection direction = TextDirection.ltr,
    bool isReduced = false,
    EdgeInsets gestureInsets = EdgeInsets.zero,
  }) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: isReduced,
        systemGestureInsets: gestureInsets,
      ),
      child: Directionality(textDirection: direction, child: child!),
    ),
    home: Scaffold(
      body: ListView(
        children: [
          for (final id in ['a', 'b'])
            AppSwipeTile(
              key: ValueKey(id),
              id: id,
              controller: swipe,
              inset: AppSpacing.page,
              actions: [
                for (final l in actions)
                  action(
                    l,
                    isDestructive: l == destructive,
                    onTap: l == destructive ? onDestructive : null,
                  ),
              ],
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                onLongPress: () {},
                child: SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: Text('row $id'),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

double _left(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dx;

Future<void> _drag(WidgetTester t, String text, double dx) async {
  await t.drag(find.text(text), Offset(dx, 0));
  await t.pumpAndSettle();
}

/// The painted panel of the action [label].
Finder _panel(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Material)).first;

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

const _two = 2 * AppSpacing.swipeAction + AppSpacing.divider;

Future<StudioChatsRig> _list(
  WidgetTester t, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool isReduced = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await loadAppFont();
  final rig = StudioChatsRig.create();
  Get.put<ChatsController>(rig.controller);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: isReduced,
        ),
        child: AppNoticeHost(child: child!),
      ),
      home: const ChatsView(),
    ),
  );
  await t.pumpAndSettle();
  return rig;
}

/// Closes the controller (its minute clock) and any notice before the test
/// ends.
Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await Get.delete<ChatsController>(force: true);
  await t.pump(const Duration(seconds: 10));
}

void main() {
  tearDown(Get.reset);

  group('the tile', () {
    testWidgets('a swipe to the left opens the actions in order', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      expect(find.text('Pin'), findsNothing);
      await _drag(t, 'row a', -300);
      expect(r.swipe.openId, 'a');
      expect(_left(t, 'row a'), AppSpacing.page - _two);
      expect(
        t.getCenter(find.text('Pin')).dx,
        lessThan(t.getCenter(find.text('Mute')).dx),
      );
      expect(r.ran, isEmpty);
    });

    testWidgets('a swipe to the right does nothing', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      final gesture = await t.startGesture(t.getCenter(find.text('row a')));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(30, 0));
        await t.pump();
        expect(_left(t, 'row a'), AppSpacing.page);
        expect(find.text('Pin'), findsNothing);
      }
      await gesture.up();
      await t.pumpAndSettle();
      await t.fling(find.text('row a'), const Offset(200, 0), 1500);
      await t.pumpAndSettle();
      expect(_left(t, 'row a'), AppSpacing.page);
      expect(r.swipe.openId, isNull);
      expect(r.taps, 0);
      expect(r.ran, isEmpty);
    });

    testWidgets('an open row follows a swipe back, never past its rest', (
      t,
    ) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      await _drag(t, 'row a', -300);
      await _drag(t, 'row a', 600);
      expect(r.swipe.openId, isNull);
      expect(_left(t, 'row a'), AppSpacing.page);
    });

    testWidgets('the panel is square and flush to the row and the screen', (
      t,
    ) async {
      final r = _Rows();
      await t.pumpWidget(r.host(actions: ['Pin', 'Mute', 'Rename']));
      r.swipe.open('a');
      await t.pump();
      final tile = t.getRect(find.byKey(const ValueKey('a')));
      final rects = [
        for (final l in ['Pin', 'Mute', 'Rename']) t.getRect(_panel(l)),
      ];
      for (final (i, l) in ['Pin', 'Mute', 'Rename'].indexed) {
        final material = t.widget<Material>(_panel(l));
        expect(material.borderRadius, isNull);
        expect(material.shape, isNull);
        expect(material.elevation, 0);
        expect(rects[i].top, tile.top);
        expect(rects[i].bottom, tile.bottom);
        expect(rects[i].width, closeTo(AppSpacing.swipeAction, 0.01));
      }
      expect(rects[1].left - rects[0].right, closeTo(AppSpacing.divider, 0.01));
      expect(rects[2].left - rects[1].right, closeTo(AppSpacing.divider, 0.01));
      expect(rects[2].right, closeTo(tile.right, 0.01));
      expect(tile.right, 800);
      // The slid row's right edge meets the panel.
      expect(
        _left(t, 'row a') - AppSpacing.page + tile.width,
        closeTo(rects[0].left, 0.01),
      );
    });

    testWidgets('soft tints with readable ink, destructive last and red', (
      t,
    ) async {
      final r = _Rows();
      await t.pumpWidget(
        r.host(actions: ['Delete', 'Pin', 'Mute'], destructive: 'Delete'),
      );
      r.swipe.open('a');
      await t.pump();
      expect(
        t.getCenter(find.text('Delete')).dx,
        greaterThan(t.getCenter(find.text('Mute')).dx),
      );
      for (final (label, tone) in [
        ('Pin', AppTones.slate),
        ('Mute', AppTones.slate),
        ('Delete', AppTones.red),
      ]) {
        expect(t.widget<Material>(_panel(label)).color, tone.tint);
        final ink = t.widget<InkWell>(
          find
              .ancestor(of: find.text(label), matching: find.byType(InkWell))
              .first,
        );
        expect(ink.highlightColor, tone.tintStrong);
        final text = t.widget<Text>(find.text(label));
        expect(text.style!.color, tone.strong);
        expect(text.style!.fontSize, AppText.sizeReadable);
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
        final icon = t.widget<Icon>(
          find.descendant(of: _panel(label), matching: find.byType(Icon)),
        );
        expect(icon.color, tone.strong);
        expect(icon.size, AppSpacing.swipeActionIcon);
        for (final background in [tone.tint, tone.tintStrong]) {
          expect(_contrast(tone.strong, background), greaterThan(4.5));
        }
      }
    });

    testWidgets('a destructive action keeps its own confirmation', (t) async {
      final r = _Rows();
      late BuildContext page;
      var deleted = 0;
      await t.pumpWidget(
        r.host(
          actions: ['Delete'],
          destructive: 'Delete',
          onDestructive: () => showDialog<bool>(
            context: page,
            builder: (context) => AlertDialog(
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Confirm'),
                ),
              ],
            ),
          ).then((isSure) => isSure == true ? deleted++ : null),
        ),
      );
      page = t.element(find.byType(ListView));
      await _drag(t, 'row a', -700);
      expect(find.byType(AlertDialog), findsNothing);
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(deleted, 0);
      await t.tap(find.text('Confirm'));
      await t.pumpAndSettle();
      expect(deleted, 1);
    });

    testWidgets('a slow release snaps by half, a flick by direction', (
      t,
    ) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      Future<void> slow(double dx) async {
        await t.timedDrag(
          find.text('row a'),
          Offset(dx, 0),
          const Duration(seconds: 2),
        );
        await t.pumpAndSettle();
      }

      await slow(-60);
      expect(r.swipe.openId, isNull);
      expect(_left(t, 'row a'), AppSpacing.page);
      await slow(-120);
      expect(r.swipe.openId, 'a');
      expect(_left(t, 'row a'), AppSpacing.page - _two);
      r.swipe.closeAll();
      await t.pumpAndSettle();
      await t.fling(find.text('row a'), const Offset(-60, 0), 1500);
      await t.pumpAndSettle();
      expect(r.swipe.openId, 'a');
      await t.fling(find.text('row a'), const Offset(60, 0), 1500);
      await t.pumpAndSettle();
      expect(r.swipe.openId, isNull);
      expect(_left(t, 'row a'), AppSpacing.page);
    });

    testWidgets('a full swipe runs nothing, even a destructive one', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(actions: ['Delete'], destructive: 'Delete'));
      await _drag(t, 'row a', -700);
      expect(r.ran, isEmpty);
      expect(r.swipe.openId, 'a');
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(r.ran, ['Delete']);
      expect(r.swipe.openId, isNull);
    });

    testWidgets('one tile is open at a time', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      await _drag(t, 'row a', -100);
      await _drag(t, 'row b', -100);
      expect(r.swipe.openId, 'b');
      expect(find.text('Mute'), findsOneWidget);
      expect(_left(t, 'row a'), AppSpacing.page);
    });

    testWidgets('a tap on an open tile closes it and does not open it', (
      t,
    ) async {
      final r = _Rows();
      await t.pumpWidget(r.host());
      await _drag(t, 'row a', -100);
      await t.tapAt(t.getCenter(find.text('row a')));
      await t.pumpAndSettle();
      expect(r.taps, 0);
      expect(r.swipe.openId, isNull);
      await t.tap(find.text('row a'));
      expect(r.taps, 1);
    });

    testWidgets('a row without actions does not swipe', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(actions: const []));
      await _drag(t, 'row a', -150);
      expect(_left(t, 'row a'), AppSpacing.page);
    });

    testWidgets('three actions need no More', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(actions: ['One', 'Two', 'Three']));
      await _drag(t, 'row a', -250);
      expect(find.text('Three'), findsOneWidget);
      expect(find.text(AppSwipeTile.moreLabel), findsNothing);
    });

    testWidgets('a fourth action goes under More, in a popup menu', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(actions: ['One', 'Two', 'Three', 'Four']));
      await _drag(t, 'row a', -250);
      expect(find.text('Two'), findsOneWidget);
      expect(find.text('Three'), findsNothing);
      await t.tap(find.text(AppSwipeTile.moreLabel));
      await t.pumpAndSettle();
      expect(find.byType(AppPopupMenuCard), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await t.tap(find.text('Four'));
      await t.pumpAndSettle();
      expect(r.ran, ['Four']);
      expect(r.swipe.openId, isNull);
    });

    testWidgets('right to left is mirrored', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(direction: TextDirection.rtl));
      final rest = _left(t, 'row a');
      await _drag(t, 'row a', -300);
      expect(_left(t, 'row a'), rest);
      expect(r.swipe.openId, isNull);
      await _drag(t, 'row a', 300);
      expect(r.swipe.openId, 'a');
      expect(_left(t, 'row a'), rest + _two);
      expect(t.getRect(_panel('Mute')).left, closeTo(0, 0.01));
      expect(
        t.getCenter(find.text('Mute')).dx,
        lessThan(t.getCenter(find.text('Pin')).dx),
      );
    });

    testWidgets('a drag from a system gesture edge is left alone', (t) async {
      final r = _Rows();
      await t.pumpWidget(
        r.host(gestureInsets: const EdgeInsets.symmetric(horizontal: 30)),
      );
      await t.dragFrom(const Offset(790, 30), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(r.swipe.openId, isNull);
      await t.dragFrom(const Offset(700, 30), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(r.swipe.openId, 'a');
    });

    testWidgets('opening gives one light haptic, closing none', (t) async {
      final calls = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments);
          }
          return null;
        },
      );
      final r = _Rows();
      await t.pumpWidget(r.host());
      await _drag(t, 'row a', -100);
      expect(calls, ['HapticFeedbackType.lightImpact']);
      r.swipe.closeAll();
      await t.pumpAndSettle();
      expect(calls, hasLength(1));
    });

    testWidgets('every action is a semantics action of the tile', (t) async {
      final handle = t.ensureSemantics();
      final r = _Rows();
      await t.pumpWidget(r.host(actions: ['One', 'Two', 'Three', 'Four']));
      final node = t.getSemantics(find.text('row a'));
      final ids = node.getSemanticsData().customSemanticsActionIds!;
      final byLabel = {
        for (final id in ids) CustomSemanticsAction.getAction(id)!.label!: id,
      };
      expect(byLabel.keys, containsAll(['One', 'Two', 'Three', 'Four']));
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        byLabel['Four'],
      );
      expect(r.ran, ['Four']);
      handle.dispose();
    });

    testWidgets(
      'a nudge slides one panel to the left and back, running nothing',
      (t) async {
        final r = _Rows();
        await t.pumpWidget(r.host());
        r.swipe.nudge('a');
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 20));
          expect(_left(t, 'row a'), lessThanOrEqualTo(AppSpacing.page));
        }
        await t.pump(const Duration(milliseconds: 400));
        expect(
          _left(t, 'row a'),
          closeTo(AppSpacing.page - AppSpacing.swipeAction, 1),
        );
        await t.pump(AppDurations.swipeNudgeHold);
        await t.pumpAndSettle();
        expect(_left(t, 'row a'), AppSpacing.page);
        expect(r.ran, isEmpty);
        expect(r.swipe.openId, isNull);
      },
    );

    testWidgets('with reduced motion a nudge moves nothing', (t) async {
      final r = _Rows();
      await t.pumpWidget(r.host(isReduced: true));
      r.swipe.nudge('a');
      await t.pump(const Duration(milliseconds: 400));
      expect(_left(t, 'row a'), AppSpacing.page);
      await _drag(t, 'row a', -100);
      expect(r.swipe.openId, 'a');
    });
  });

  group('the chat list', () {
    testWidgets('pin, mute, and rename where allowed', (t) async {
      await _list(t);
      await _drag(t, _hana, -200);
      expect(find.text('Pin'), findsOneWidget);
      expect(find.text('Mute'), findsOneWidget);
      expect(find.text('Rename'), findsNothing);
      await _drag(t, _record, -300);
      final x = [
        for (final l in ['Pin', 'Mute', 'Rename']) t.getCenter(find.text(l)).dx,
      ];
      expect(x, [...x]..sort());
      expect(t.getRect(_panel('Rename')).right, 390);
      expect(find.text(AppSwipeTile.moreLabel), findsNothing);
      await _end(t);
    });

    testWidgets('a swipe to the right opens nothing and the list scrolls', (
      t,
    ) async {
      final rig = await _list(t, size: const Size(390, 420));
      final rest = _left(t, _daniel);
      await _drag(t, _daniel, 200);
      expect(_left(t, _daniel), rest);
      expect(rig.controller.swipe.openId, isNull);
      expect(find.text('Unpin'), findsNothing);
      expect(rig.repo.calls, isEmpty);
      final top = t.getTopLeft(find.text(_daniel)).dy;
      await t.drag(find.text(_daniel), const Offset(10, -60));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text(_daniel)).dy, lessThan(top));
      await _end(t);
    });

    testWidgets('My Work Space does not swipe', (t) async {
      final rig = await _list(t);
      final rest = _left(t, 'My Work Space');
      await _drag(t, 'My Work Space', -150);
      expect(_left(t, 'My Work Space'), rest);
      expect(rig.controller.swipe.openId, isNull);
      await _end(t);
    });

    testWidgets('long-press does nothing', (t) async {
      final rig = await _list(t);
      await t.longPress(find.text(_hana));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Pin'), findsNothing);
      expect(rig.repo.calls, isEmpty);
      expect(t.takeException(), isNull);
      await _end(t);
    });

    testWidgets('pin and mute run the controller and close the row', (t) async {
      final rig = await _list(t);
      await _drag(t, _daniel, -200);
      await t.tap(find.text('Unpin'));
      await t.pumpAndSettle();
      expect(rig.repo.calls, ['pin dm:daniel false']);
      expect(rig.controller.swipe.openId, isNull);
      await _drag(t, _hana, -200);
      await t.tap(find.text('Mute'));
      await t.pumpAndSettle();
      expect(rig.repo.calls.last, 'mute dm:hana true');
      expect(rig.controller.swipe.openId, isNull);
      expect(find.text('Mute'), findsNothing);
      await _end(t);
    });

    testWidgets('offline, an action says it needs a connection', (t) async {
      final rig = await _list(t);
      rig.controller.connectivity.state.value = AppConnectivity.offline;
      await t.pumpAndSettle(const Duration(seconds: 3));
      await _drag(t, _hana, -200);
      await t.tap(find.text('Mute'));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text(ChatsController.needsConnection), findsOneWidget);
      expect(rig.repo.calls, isEmpty);
      await _end(t);
    });

    testWidgets('Rename opens the rename sheet', (t) async {
      await _list(t);
      await _drag(t, _record, -300);
      await t.tap(find.text('Rename'));
      await t.pumpAndSettle();
      expect(find.byType(RecordRenameSheet), findsOneWidget);
      await _end(t);
    });

    testWidgets('an open row closes on a scroll', (t) async {
      final rig = await _list(t);
      await _drag(t, _hana, -200);
      expect(rig.controller.swipe.openId, 'dm:hana');
      await t.drag(find.text(_daniel), const Offset(0, -100));
      await t.pumpAndSettle();
      expect(rig.controller.swipe.openId, isNull);
      await _end(t);
    });

    testWidgets('an open row closes on a filter, tab or list change', (
      t,
    ) async {
      final rig = await _list(t);
      final c = rig.controller;
      Future<void> openHana() async {
        await _drag(t, _hana, -200);
        expect(c.swipe.openId, 'dm:hana');
      }

      await openHana();
      c.select(ChatFilterKind.direct);
      await t.pumpAndSettle();
      expect(c.swipe.openId, isNull);

      await openHana();
      rig.shell.tab.value = HomeTab.inbox;
      await t.pumpAndSettle();
      expect(c.swipe.openId, isNull);

      await openHana();
      await c.refreshList();
      await t.pumpAndSettle();
      expect(c.swipe.openId, isNull);

      await openHana();
      rig.repo.conversations.removeWhere((r) => r.convId == 'dm:daniel');
      await t.pumpAndSettle();
      expect(c.swipe.openId, isNull);
      await _end(t);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('320 wide at $scale: an open row does not overflow', (
        t,
      ) async {
        final rig = await _list(t, size: const Size(320, 700), scale: scale);
        rig.controller.swipe.open('group:rec-purchase-1042');
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        for (final label in ['Pin', 'Mute', 'Rename']) {
          final panel = t.getRect(_panel(label));
          final text = t.getRect(find.text(label));
          expect(panel.left, greaterThanOrEqualTo(0));
          expect(panel.right, lessThanOrEqualTo(320));
          expect(text.top, greaterThanOrEqualTo(panel.top));
          expect(text.bottom, lessThanOrEqualTo(panel.bottom));
          final paragraph = t.renderObject<RenderParagraph>(find.text(label));
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
        await _end(t);
      });
    }
  });

  group('the tour', () {
    Future<StudioChatsRig> start(
      WidgetTester t, {
      required bool isReduced,
    }) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await loadAppFont();
      final service = TourService(userId: () => 'u1', store: memoryStore());
      final rig = StudioChatsRig.create(
        tour: (_) => ChatsTour(service: service, tabsKey: GlobalKey()),
      );
      Get.put<ChatsController>(rig.controller);
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: isReduced),
            child: child!,
          ),
          home: const ChatsView(),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      await pumpTour(t);
      return rig;
    }

    Future<void> toRowStep(WidgetTester t) async {
      for (var i = 0; i < 4; i++) {
        await t.tap(find.text(TourTexts.next));
        await pumpTour(t);
      }
    }

    Future<void> stop(WidgetTester t, StudioChatsRig rig) async {
      rig.controller.tour!.cancel();
      await t.pump();
      await _end(t);
    }

    testWidgets('the row step nudges the first row left once', (t) async {
      final rig = await start(t, isReduced: false);
      final rest = _left(t, _daniel);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.text(TourTexts.next));
        await pumpTour(t);
      }
      expect(_left(t, _daniel), rest);
      await t.tap(find.text(TourTexts.next));
      var furthest = 0.0;
      var rightmost = rest;
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 50));
        final moved = rest - _left(t, _daniel);
        if (moved > furthest) furthest = moved;
        if (_left(t, _daniel) > rightmost) rightmost = _left(t, _daniel);
      }
      expect(rightmost, rest);
      expect(find.text(TourTexts.chatRowBody), findsOneWidget);
      expect(find.text(TourTexts.chatRowTitle), findsOneWidget);
      expect(furthest, closeTo(AppSpacing.swipeAction, 1));
      expect(_left(t, _daniel), rest);
      expect(rig.repo.calls, isEmpty);
      await stop(t, rig);
    });

    testWidgets('with reduced motion the card shows a still hint', (t) async {
      final rig = await start(t, isReduced: true);
      final rest = _left(t, _daniel);
      await toRowStep(t);
      expect(find.text(TourTexts.chatRowTitle), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TourGestureHint),
          matching: find.byIcon(Icons.swipe_left_alt),
        ),
        findsOneWidget,
      );
      expect(_left(t, _daniel), rest);
      await stop(t, rig);
    });
  });

  testWidgets('a conversation tile has no long-press of its own', (t) async {
    final rig = StudioChatsRig.create();
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationTile(
            conversation: StudioChatsRig.sample().first,
            controller: rig.controller,
            onTap: () => taps++,
          ),
        ),
      ),
    );
    await t.longPress(find.text(_daniel));
    await t.pumpAndSettle();
    expect(taps, 0);
  });
}
