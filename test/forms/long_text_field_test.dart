import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/data/repositories/form_file_repository.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/field_input.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/widgets/form_field_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_socket.dart';
import '../support/form_harness.dart' show idleLoader;

class _Subs extends Fake implements SubmissionRepository {}

class _Options extends Fake implements FormOptionsRepository {}

class _Logic extends Fake implements FormLogicService {}

class _Files extends Fake implements FormFileRepository {}

class _Store extends Fake implements SessionStore {}

FormFieldDef _field(Map<String, dynamic> raw) =>
    FormDefinition.fromMap('f', 'user', {
      'caption': 'F',
      'fields': [
        {'name': 'x', 'caption': 'Notes', 'type': 'text', ...raw},
      ],
    }).fields.single;

void main() {
  FormController controller() => FormController(
    launch: FormLaunch(name: 'f', scope: 'user', caption: 'F'),
    submissions: _Subs(),
    options: _Options(),
    loader: idleLoader(),
    store: _Store(),
    connectivity: FakeConnectivity(),
    logic: _Logic(),
    files: _Files(),
  );

  Future<FieldInput> pump(WidgetTester tester, FormFieldDef def) async {
    final input = FieldInput(def, null);
    addTearDown(input.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FormFieldRow(controller: controller(), input: input),
          ),
        ),
      ),
    );
    return input;
  }

  Future<void> settle(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 3));

  testWidgets('pasting 50,000 characters is accepted and fast', (t) async {
    final input = await pump(t, _field({'multiline': true}));
    final text = 'The quick brown fox. ' * 2500; // 52,500
    final watch = Stopwatch()..start();
    await t.enterText(find.byType(TextField), text.substring(0, 50000));
    await t.pump();
    watch.stop();
    expect(input.text.text.length, 50000);
    expect(input.value.value, hasLength(50000));
    // A budget a device with a slow CPU still meets with room to spare.
    expect(watch.elapsedMilliseconds, lessThan(2000));
    await settle(t);
  });

  testWidgets('a paste over the limit is cut at the limit', (t) async {
    final input = await pump(t, _field({'multiline': true}));
    await t.enterText(find.byType(TextField), 'ab ' * 20000); // 60,000
    await t.pump();
    expect(input.text.text.length, 50000);
    await settle(t);
  });

  testWidgets('the field length wins over 50,000', (t) async {
    final input = await pump(t, _field({'length': 30}));
    await t.enterText(find.byType(TextField), 'x' * 100);
    await t.pump();
    expect(input.text.text.length, 30);
    await settle(t);
  });

  testWidgets('emoji count as the server counts them', (t) async {
    final input = await pump(t, _field({'length': 3}));
    await t.enterText(find.byType(TextField), '😀😀😀😀😀');
    await t.pump();
    expect(input.text.text.runes.length, 3);
    await t.enterText(
      find.byType(TextField),
      '👨‍👩‍👧‍👦👨‍👩‍👧‍👦',
    ); // 7 + 7
    await t.pump();
    expect(input.text.text.runes.length, 3);
    await settle(t);
  });

  testWidgets('the counter shows near the limit and counts code points', (
    t,
  ) async {
    await pump(t, _field({'length': 100, 'multiline': true}));
    await t.enterText(find.byType(TextField), 'a' * 50);
    await t.pump();
    expect(find.text('50 / 100'), findsNothing);
    await t.enterText(find.byType(TextField), '😀' * 95);
    await t.pump();
    expect(find.text('95 / 100'), findsOneWidget);
    await settle(t);
  });

  testWidgets('typing key by key into a long text stays cheap', (t) async {
    final input = await pump(t, _field({'multiline': true}));
    await t.enterText(find.byType(TextField), 'word ' * 9000); // 45,000
    await t.pump();
    final watch = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      await t.enterText(find.byType(TextField), '${input.text.text}k');
      await t.pump();
    }
    watch.stop();
    expect(input.text.text.length, 45020);
    expect(watch.elapsedMilliseconds, lessThan(5000));
    await settle(t);
  });
}
