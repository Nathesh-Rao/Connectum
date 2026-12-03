import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/inbox/inbox_controller.dart';
import 'package:connectum/features/inbox/inbox_view.dart';
import 'package:connectum/features/inbox/models/inbox_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'inbox_screen_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final switchFinder = find.byKey(const ValueKey('inbox-scope-switch'));
  final chipBar = find.byKey(const ValueKey('inbox-chip-bar'));

  Future<InboxRig> pump(
    WidgetTester t, {
    int reports = 2,
    double width = 390,
    double scale = 1,
  }) async {
    await t.pumpWidget(const SizedBox());
    Get.reset();
    final rig = InboxRig();
    addTearDown(rig.dispose);
    rig.routes['records.counts'] = (_) => countsReply(reports: reports);
    rig.routes['records.query'] = (a) => a['facets'] == true
        ? {
            'submissions': <Object>[],
            'structures': <String, Object>{},
            'total': 0,
            'formCounts': {'t': 2},
            'people': {
              'createdBy': ['me'],
            },
          }
        : (a['scope'] as List?)?.first == 'team'
        ? queryReply([record(9, holder: 'ben')])
        : queryReply([record(1)]);
    Get.put(rig.controller);
    addTearDown(Get.reset);
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const InboxView(),
      ),
    );
    await _settle(t);
    return rig;
  }

  testWidgets('the switch shows only with direct reports', (t) async {
    await pump(t, reports: 0);
    expect(switchFinder, findsNothing);
    expect(find.text('My Team'), findsNothing);
    await pump(t, width: 600);
    expect(switchFinder, findsOneWidget);
    expect(find.text('Me'), findsOneWidget);
    expect(find.text('My Team'), findsOneWidget);
    expect(
      find.descendant(
        of: switchFinder,
        matching: find.byIcon(Icons.person_outline_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: switchFinder,
        matching: find.byIcon(Icons.groups_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the switch is compact and pinned at the left', (t) async {
    await pump(t);
    final r = t.getRect(switchFinder);
    expect(r.left, 24);
    expect(r.width, lessThan(300));
    expect(r.height, 44);
  });

  testWidgets('tapping My Team reloads the list for the team, Me back', (
    t,
  ) async {
    final rig = await pump(t);
    expect(rig.controller.scope.value, InboxScope.me);
    await t.tap(find.byKey(const ValueKey('inbox-scope-team')));
    await _settle(t);
    expect(rig.controller.scope.value, InboxScope.team);
    expect(rig.argsOf('records.query').last['scope'], ['team']);
    expect(rig.ids, [9]);
    await t.tap(find.byKey(const ValueKey('inbox-scope-me')));
    await _settle(t);
    expect(rig.argsOf('records.query').last['scope'], ['me']);
    expect(rig.ids, [1]);
  });

  testWidgets('no chips: the row holds only the switch', (t) async {
    await pump(t);
    expect(chipBar, findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('chips fill the rest of the row beside the switch and scroll', (
    t,
  ) async {
    final rig = await pump(t, width: 320, scale: 1.5);
    rig.controller.applyFilter(
      const InboxFilter(
        forms: ['t'],
        createdBy: ['me'],
        sentTo: ['me'],
        status: 'closed',
      ),
    );
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(switchFinder, findsOneWidget);
    expect(chipBar, findsOneWidget);
    final s = t.getRect(switchFinder);
    final b = t.getRect(chipBar);
    expect(b.left, greaterThanOrEqualTo(s.right - 0.5));
    expect(b.right, closeTo(320, 0.5));
    final list = find.descendant(of: chipBar, matching: find.byType(ListView));
    await t.drag(list, const Offset(-200, 0));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(
      t.widget<AppSegmentedSwitch<InboxScope>>(switchFinder).value,
      InboxScope.me,
    );
    rig.controller.applyFilter(
      const InboxFilter(wheres: ['me', 'allapprovals']),
    );
    await _settle(t);
    expect(
      t.widget<AppSegmentedSwitch<InboxScope>>(switchFinder).value,
      isNull,
      reason: 'a Search in choice: no segment is chosen',
    );
  });

  testWidgets('chips without reports keep the full row', (t) async {
    final rig = await pump(t, reports: 0);
    rig.controller.applyFilter(const InboxFilter(status: 'open'));
    await _settle(t);
    expect(switchFinder, findsNothing);
    expect(chipBar, findsOneWidget);
    expect(t.getRect(chipBar).left, 0);
  });
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
