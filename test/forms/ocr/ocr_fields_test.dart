// Section 4 of the OCR contract: which fields a document may fill, judged by
// the real form controller (conditions run in the real form-logic bundle),
// both when the review is built and when it is applied.
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/ocr/ocr_form.dart';
import 'package:connectum/features/forms/ocr/ocr_review_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_socket.dart';
import '../../support/form_harness.dart';
import '../../support/native_form_logic.dart';

Map<String, Object?> _text(
  String name, [
  Map<String, Object?> more = const {},
]) => {'name': name, 'caption': name, 'type': 'text', ...more};

final _form = <String, Object?>{
  'sections': [
    {
      'name': 'extra',
      'caption': 'Extra',
      'condition': {'field': 'kind', 'op': 'eq', 'value': 'More'},
    },
    {'name': 'items', 'caption': 'Items', 'grid': true},
  ],
  'fields': [
    _text('plain'),
    {
      'name': 'kind',
      'caption': 'kind',
      'type': 'list',
      'options': ['Less', 'More'],
    },
    // Rule 1: hidden, status locked, own condition, section condition.
    _text('hidden', {'hidden': true}),
    {
      'name': 'stage',
      'caption': 'stage',
      'type': 'list',
      'options': ['Open'],
      'status': true,
      'statusLocked': true,
    },
    _text('onlyMore', {
      'condition': {'field': 'kind', 'op': 'eq', 'value': 'More'},
    }),
    _text('inSection', {'section': 'extra'}),
    // Rule 2.
    _text('item', {'section': 'items'}),
    // Rule 3.
    _text('readOnly', {'readOnly': true}),
    _text('autoFill', {'autoFill': true, 'fillFrom': 'kind'}),
    {'name': 'oldFill', 'caption': 'oldFill', 'type': 'fill'},
    _text('worked', {
      'calc': {'expr': 'plain'},
    }),
    _text('typeOver', {
      'calc': {'expr': 'plain', 'editable': true},
    }),
    // Rule 4.
    {'name': 'number', 'caption': 'number', 'type': 'autogenerate'},
    // Rule 5.
    {
      'name': 'about',
      'caption': 'about',
      'type': 'list',
      'subject': true,
      'options': ['ravi', 'asha'],
    },
    // Rule 6.
    _text('inherited', {
      'inherit': {'from': 'kind', 'field': 'x'},
    }),
    {'name': 'free', 'caption': 'free', 'type': 'toggle'},
    _text('switched', {
      'inherit': {'from': 'kind', 'field': 'y', 'lock': 'free'},
    }),
    // Kinds a document never fills.
    {'name': 'proof', 'caption': 'proof', 'type': 'file'},
    {
      'name': 'place',
      'caption': 'place',
      'type': 'location',
      'defaultNow': false,
    },
    {'name': 'pay', 'caption': 'pay', 'type': 'payment'},
    {'name': 'code', 'caption': 'code', 'type': 'barcode'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Directory.current.path;
  late FormLogicService logic;
  String? unusable;

  setUpAll(() {
    unusable = useNativeFormLogic();
    logic = FormLogicService(FakeStore(), FakeSocket());
  });
  tearDownAll(() {
    logic.onClose();
    if (unusable == null) leaveNativeFormLogic(root);
  });

  Future<FormController> open([FormLaunch? launch]) async {
    final c = await openForm(formOf(_form), logic, launch: launch);
    addTearDown(c.onClose);
    await settle();
    return c;
  }

  Future<List<String>> fillable(FormController c) async => [
    for (final f in await c.documentFields()) f.name,
  ];

  test('only what the person could type into', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    expect(await fillable(c), ['plain', 'kind', 'typeOver', 'about']);
  });

  test('1: a condition that comes to hold brings its fields in', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    c.setValue(c.fields['kind']!, 'More');
    // Asked at once: the waiting calculation is worked out first.
    expect(await fillable(c), containsAll(['onlyMore', 'inSection']));
  });

  test('5: the person of a shared thread is not changed by a scan', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final care = await open(
      FormLaunch(
        name: 'f',
        scope: 'user',
        caption: 'F',
        convId: 'group:care-ravi',
      ),
    );
    expect(await fillable(care), isNot(contains('about')));
    final other = await open(
      FormLaunch(
        name: 'f',
        scope: 'user',
        caption: 'F',
        convId: 'group:care-zed',
      ),
    );
    expect(await fillable(other), contains('about'));
  });

  test('5: who a saved record is about is not changed by a scan', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    FormLaunch edit(Map<String, dynamic> saved) => FormLaunch(
      name: 'f',
      scope: 'user',
      caption: 'F',
      mode: FormMode.edit,
      submissionId: '1',
      savedValues: saved,
    );
    expect(
      await fillable(await open(edit({'about': 'asha'}))),
      isNot(contains('about')),
    );
    expect(await fillable(await open(edit({}))), contains('about'));
  });

  test('6: an inherited value is open only once its switch says Yes', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    c.setValue(c.fields['free']!, 'Yes');
    final now = await fillable(c);
    expect(now, contains('switched'));
    expect(now, isNot(contains('inherited')));
  });

  OcrForm formFor(FormController c, List<DocTemplate> saved) => OcrForm(
    name: () => 'f',
    fillable: c.documentFields,
    valueOf: (n) => c.fields[n]?.value.value,
    show: (_, v) => '$v',
    apply: c.applyDocument,
    remember: (_, t) => saved.add(t),
  );

  test('applying drops what can no longer be typed into', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    c.setValue(c.fields['free']!, 'Yes');
    final saved = <DocTemplate>[];
    final review = OcrReviewController.read(
      form: formFor(c, saved),
      text: 'plain: hello\nswitched: world\nreadOnly: never',
      fields: await c.documentFields(),
      templates: const [],
    );
    expect(review.fields.map((f) => f.name), isNot(contains('readOnly')));
    expect(review.fillCount, 2);
    c.setValue(c.fields['free']!, 'No');
    expect(await review.apply(), 1);
    await settle();
    expect(c.fields['plain']!.value.value, 'hello');
    expect(c.fields['plain']!.text.text, 'hello');
    expect(c.fields['switched']!.value.value, isNull);
    expect(c.fields['readOnly']!.value.value, isNull);
    expect(saved.single.map.keys, ['plain']);
  });

  test('applied values drive calculations and conditions', () async {
    if (unusable != null) return markTestSkipped(unusable!);
    final c = await open();
    c.applyDocument({'plain': 'seen', 'kind': 'More'});
    await settle();
    expect(c.fields['worked']!.value.value, 'seen');
    expect(c.isVisible(c.definition!.fieldOf('onlyMore')!), isTrue);
    expect(c.isDirty, isTrue);
  });
}
