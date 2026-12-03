import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/form_view.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart';

/// Every condition met and nothing calculated: the layout is what is tested.
class _Logic extends Fake implements FormLogicService {
  @override
  final personVersion = 0.obs;

  @override
  Future<void> ensurePerson() async {}

  @override
  Future<FormLogicResult<void>> setDateFormat(String format) async =>
      const FormLogicResult.ok(null);

  @override
  Future<FormLogicResult<Map<String, dynamic>>> applyFormCalcs(
    List<Map<String, dynamic>> fields,
    List<Map<String, dynamic>> grids,
    Map<String, dynamic> values, {
    Map<String, dynamic>? put,
  }) async => FormLogicResult.ok(values);

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async =>
      FormLogicResult.ok({for (final i in items) i['k'] as String: true});
}

const _long = 'A very long caption that has to wrap on a narrow phone screen';

void main() {
  testWidgets('the form fits 320 dp at 1.3 text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(Get.reset);
    final def = formOf({
      'sections': [
        {'name': 'g', 'caption': _long, 'grid': true},
        {'name': 'empty', 'caption': 'Nothing here'},
      ],
      'fields': [
        for (final (i, type) in [
          'text',
          'date',
          'time',
          'wholenumber',
          'number',
          'email',
          'url',
          'mobile',
          'location',
          'list',
          'selection',
          'fill',
          'barcode',
          'autogenerate',
          'slot',
          'payment',
          'file',
          'toggle',
          'hologram',
        ].indexed)
          {
            'name': 'f$i',
            'caption': '$_long $type',
            'type': type,
            'requiredWhen': {'field': 'f0', 'op': 'notempty'},
          },
        {'name': 'cell', 'caption': _long, 'type': 'text', 'section': 'g'},
        // Nothing to watch: no Obx may be made for these.
        {
          'name': 'always',
          'type': 'text',
          'required': true,
          'requiredWhen': {'field': 'f0', 'op': 'notempty'},
        },
        {
          'name': 'taken',
          'type': 'text',
          'inherit': {'from': 'f10', 'field': 'a'},
        },
        {
          'name': 'switched',
          'type': 'text',
          'inherit': {'from': 'f10', 'field': 'b', 'lock': 'f17'},
        },
        {
          'name': 'fixed',
          'type': 'text',
          'readOnly': true,
          'inherit': {'from': 'f10', 'field': 'c', 'lock': 'f17'},
        },
        {'name': 'h', 'caption': 'Hidden one', 'type': 'text', 'hidden': true},
        {
          'name': 'locked',
          'caption': 'Locked status',
          'type': 'text',
          'statusLocked': true,
        },
        {
          'name': 'he',
          'caption': 'Hidden in empty',
          'type': 'text',
          'section': 'empty',
          'hidden': true,
        },
      ],
    });
    final launch = FormLaunch(name: 'f', scope: 'user', caption: _long);
    Get.put(
      FormController(
        launch: launch,
        submissions: HarnessSubmissions(def),
        options: HarnessOptions(),
        loader: idleLoader(),
        store: FakeStore(),
        connectivity: FakeConnectivity(),
        logic: _Logic(),
        files: FakeFiles(),
      ),
      tag: launch.tag,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: FormView(launch: launch),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.textContaining('text', findRichText: true), findsWidgets);
    expect(find.textContaining('Hidden one', findRichText: true), findsNothing);
    expect(
      find.textContaining('Locked status', findRichText: true),
      findsNothing,
    );
    expect(find.text('NOTHING HERE'), findsNothing);
    expect(
      find.text('Generated when you submit', findRichText: true),
      findsOneWidget,
    );
  });
}
