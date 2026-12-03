import 'package:connectum/core/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppSegment<int> _seg(
  int i, {
  String? label,
  bool hasIcon = true,
  int count = 0,
}) => AppSegment<int>(
  key: ValueKey('seg-$i'),
  value: i,
  label: label ?? 'Option $i',
  icon: hasIcon ? Icons.circle_outlined : null,
  count: count,
);

void main() {
  final switchFinder = find.byType(AppSegmentedSwitch<int>);
  final thumb = find.byKey(const ValueKey('segmented-thumb'));

  Future<List<int>> pump(
    WidgetTester t, {
    required List<AppSegment<int>> segments,
    int? value = 0,
    double width = 390,
    double scale = 1,
    bool isStill = false,
    TextDirection dir = TextDirection.ltr,
    List<int>? changes,
  }) async {
    final log = changes ?? <int>[];
    t.view.physicalSize = Size(width, 400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    int? shown = value;
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(
          textDirection: dir,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: isStill,
            ),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => Align(
              alignment: Alignment.topLeft,
              child: AppSegmentedSwitch<int>(
                segments: segments,
                value: shown,
                semanticLabel: 'Choice',
                onChanged: (v) {
                  log.add(v);
                  set(() => shown = v);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    return log;
  }

  testWidgets('two segments: compact, equal widths, thumb on the value', (
    t,
  ) async {
    await pump(
      t,
      segments: [
        _seg(0, label: 'Me'),
        _seg(1, label: 'My Team'),
      ],
    );
    final a = t.getRect(find.byKey(const ValueKey('seg-0')));
    final b = t.getRect(find.byKey(const ValueKey('seg-1')));
    expect(a.width, closeTo(b.width, 0.5));
    expect(t.getSize(switchFinder).width, lessThan(300));
    expect(t.getSize(switchFinder).height, 44);
    expect(a.height, 44);
    expect(find.text('Me'), findsOneWidget);
    expect(find.text('My Team'), findsOneWidget);
    expect(t.getRect(thumb).left, closeTo(a.left, 0.5));
    expect(t.getRect(thumb).height, lessThan(36));
  });

  testWidgets('a tap selects, the thumb slides in about 220 ms', (t) async {
    final log = await pump(t, segments: [_seg(0), _seg(1), _seg(2)]);
    final start = t.getRect(thumb).left;
    await t.tap(find.byKey(const ValueKey('seg-2')));
    expect(log, [2]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    final mid = t.getRect(thumb).left;
    expect(mid, greaterThan(start));
    expect(mid, lessThan(t.getRect(find.byKey(const ValueKey('seg-2'))).left));
    await t.pump(const Duration(milliseconds: 200));
    expect(
      t.getRect(thumb).left,
      closeTo(t.getRect(find.byKey(const ValueKey('seg-2'))).left, 0.5),
    );
    await t.tap(find.byKey(const ValueKey('seg-2')));
    expect(log, [2], reason: 'the chosen one is not sent again');
  });

  testWidgets('reduce motion: the thumb jumps', (t) async {
    await pump(t, segments: [_seg(0), _seg(1), _seg(2)], isStill: true);
    await t.tap(find.byKey(const ValueKey('seg-1')));
    await t.pump();
    expect(
      t.getRect(thumb).left,
      closeTo(t.getRect(find.byKey(const ValueKey('seg-1'))).left, 0.5),
    );
  });

  testWidgets('no value: no thumb', (t) async {
    await pump(t, segments: [_seg(0), _seg(1)], value: null);
    expect(thumb, findsNothing);
  });

  testWidgets('a drag moves the thumb and selects where it ends', (t) async {
    final log = await pump(t, segments: [_seg(0), _seg(1), _seg(2)]);
    final from = t.getCenter(find.byKey(const ValueKey('seg-0')));
    final to = t.getCenter(find.byKey(const ValueKey('seg-2')));
    final g = await t.startGesture(from);
    await g.moveTo(to);
    await t.pump();
    expect(log, isEmpty, reason: 'chosen on release');
    await t.pump(const Duration(milliseconds: 300));
    expect(
      t.getRect(thumb).left,
      closeTo(t.getRect(find.byKey(const ValueKey('seg-2'))).left, 0.5),
    );
    await g.up();
    await t.pump();
    expect(log, [2]);
  });

  testWidgets('five segments with short labels fit at 320 px', (t) async {
    await pump(
      t,
      width: 320,
      segments: [
        for (var i = 0; i < 5; i++) _seg(i, label: 'L$i', hasIcon: false),
      ],
    );
    expect(t.takeException(), isNull);
    expect(find.text('L3'), findsOneWidget);
    expect(t.getSize(switchFinder).width, lessThanOrEqualTo(320));
    expect(find.byType(SingleChildScrollView), findsNothing);
  });

  testWidgets('labels that do not fit become icons with tooltips', (t) async {
    await pump(
      t,
      width: 320,
      segments: [for (var i = 0; i < 5; i++) _seg(i, label: 'Long option $i')],
    );
    expect(t.takeException(), isNull);
    expect(find.text('Long option 0'), findsNothing);
    expect(find.byType(Icon), findsNWidgets(5));
    expect(find.byTooltip('Long option 3'), findsOneWidget);
    expect(t.getSize(switchFinder).width, lessThanOrEqualTo(320));
    final r = t.getRect(find.byKey(const ValueKey('seg-0')));
    expect(r.height, greaterThanOrEqualTo(44));
    expect(r.width, greaterThanOrEqualTo(44));
  });

  testWidgets('icons that do not fit scroll sideways, taps still work', (
    t,
  ) async {
    final log = await pump(
      t,
      width: 320,
      scale: 1.5,
      segments: [for (var i = 0; i < 9; i++) _seg(i, label: 'Long option $i')],
    );
    expect(t.takeException(), isNull);
    final scroll = find.byType(SingleChildScrollView);
    expect(scroll, findsOneWidget);
    expect(t.getSize(scroll).width, 320);
    await t.drag(scroll, const Offset(-300, 0));
    await t.pump();
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('seg-8')));
    expect(log, [8]);
  });

  testWidgets('labels without icons that do not fit scroll at 1.5x text', (
    t,
  ) async {
    await pump(
      t,
      width: 320,
      scale: 1.5,
      segments: [
        for (var i = 0; i < 5; i++)
          _seg(i, label: 'Wide label $i', hasIcon: false),
      ],
    );
    expect(t.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('Wide label 0'), findsOneWidget);
  });

  testWidgets('a count shows as a badge', (t) async {
    await pump(t, segments: [_seg(0, count: 3), _seg(1, count: 120)]);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('semantics: a radio group with the chosen one checked', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await pump(
      t,
      segments: [
        _seg(0, label: 'Me'),
        _seg(1, label: 'My Team'),
      ],
    );
    expect(
      t.getSemantics(find.byKey(const ValueKey('seg-0'))),
      containsSemantics(
        label: 'Me',
        isButton: true,
        hasCheckedState: true,
        isChecked: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      t.getSemantics(find.byKey(const ValueKey('seg-1'))),
      containsSemantics(
        label: 'My Team',
        hasCheckedState: true,
        isChecked: false,
        isSelected: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    expect(find.bySemanticsLabel('Choice'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('seg-1')));
    await t.pump(const Duration(milliseconds: 300));
    expect(
      t.getSemantics(find.byKey(const ValueKey('seg-1'))),
      containsSemantics(isChecked: true, isSelected: true),
    );
    handle.dispose();
  });

  testWidgets('right to left: the first segment is on the right', (t) async {
    await pump(
      t,
      dir: TextDirection.rtl,
      segments: [_seg(0), _seg(1), _seg(2)],
    );
    expect(
      t.getCenter(find.byKey(const ValueKey('seg-0'))).dx,
      greaterThan(t.getCenter(find.byKey(const ValueKey('seg-2'))).dx),
    );
    expect(
      t.getRect(thumb).center.dx,
      closeTo(t.getRect(find.byKey(const ValueKey('seg-0'))).center.dx, 0.5),
    );
  });
}
