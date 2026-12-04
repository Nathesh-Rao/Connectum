// A list field filled from a document: choices stored as one thing and shown
// as another, choices the form has to ask for, and why a field stays empty.
// All text is invented.
import 'dart:async';
import 'dart:io';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/features/forms/ocr/ocr_fields.dart';
import 'package:connectum/features/forms/ocr/ocr_form.dart';
import 'package:connectum/features/forms/ocr/ocr_options.dart';
import 'package:connectum/features/forms/ocr/ocr_review_controller.dart';
import 'package:connectum/features/forms/ocr/widgets/ocr_review_sheet.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../support/fake_socket.dart';
import '../../support/form_harness.dart';
import '../../support/native_form_logic.dart';

const _mixed = 'issued: 01/01/2020 5/DOB:02/02/1990 /MALE 5-12345';
const _text = 'SAMPLE IDENTITY CARD\n/MALE\n$_mixed';
const _genders = [
  FormChoice('M', 'Male'),
  FormChoice('F', 'Female'),
  FormChoice('O', 'Other'),
];

FormFieldDef _gender(Map<String, Object?> more) => FormFieldDef(
  name: 'gender',
  caption: 'Gender',
  type: 'list',
  section: '',
  raw: {'name': 'gender', 'caption': 'Gender', 'type': 'list', ...more},
);

final _plain = _gender({
  'options': ['Male', 'Female', 'Other'],
});
final _coded = _gender({
  'options': ['M', 'F', 'O'],
  'optionLabels': {'M': 'Male', 'F': 'Female', 'O': 'Other'},
});
final _asked = _gender({'source': 'genders'});

/// The mapping a person made by pointing Gender at the line "/MALE".
DocTemplate _remembered() {
  final pieces = piecesOf(_text);
  return templateFrom(null, fingerprintOf(pieces), {
    'gender': pieces.firstWhere((p) => p.text == '/MALE'),
  });
}

OcrForm _form({void Function(Map<String, Object>)? apply}) => OcrForm(
  name: () => 'f',
  fillable: () async => [_coded],
  valueOf: (_) => null,
  show: (_, v) => '$v',
  apply: apply ?? (_) {},
  remember: (_, _) {},
);

OcrReviewController _read(
  FormFieldDef f, {
  OcrOptions? options,
  String text = _text,
  List<DocTemplate>? templates,
  void Function(Map<String, Object>)? apply,
}) => OcrReviewController.read(
  form: _form(apply: apply),
  text: text,
  fields: [f],
  templates: templates ?? [_remembered()],
  options: {'gender': options ?? ocrOptionsOfDefinition(f)},
);

class _Choices extends HarnessOptions {
  Future<List<FormChoice>?> Function(int call)? answer;
  int calls = 0;
  Object? Function(int call)? rows;
  int rowCalls = 0;

  @override
  Future<List<FormChoice>?> choicesFor(String source) =>
      answer == null ? Future.value(null) : answer!(++calls);

  @override
  Future<FieldRows> fieldRows({
    required String form,
    required String scope,
    required String field,
    required Map<String, dynamic> values,
    int limit = 500,
    int offset = 0,
    String search = '',
    String rev = '',
    String valueColumn = '',
    String labelColumn = '',
  }) async {
    final got = rows!(++rowCalls);
    if (got is SocketCallError) throw got;
    return got! as FieldRows;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('matching', () {
    test('a plain list takes "/MALE" and the long mixed cell', () {
      final review = _read(_plain);
      expect(review.outcome, OcrOutcome.remembered);
      expect(review.rowOf(_plain).value, 'Male');
      expect(valueFor(docFieldOf(_plain), _mixed).value, 'Male');
    });

    test(
      'choices shown by other words: matched by them, stored as the value',
      () {
        final row = _read(_coded).rowOf(_coded);
        expect(row.value, 'M');
        expect(row.shownAs, 'Male');
        expect(row.error, isNull);
        expect(valueFor(docFieldOf(_coded), _mixed).value, 'M');
      },
    );

    test('the variants, against shown words and stored values', () {
      Object? coded(String t) => valueFor(docFieldOf(_coded), t).value;
      Object? plain(String t) => valueFor(docFieldOf(_plain), t).value;
      for (final t in ['/MALE', 'MALE', 'male ', 'Mâle']) {
        expect(coded(t), 'M', reason: t);
        expect(plain(t), 'Male', reason: t);
      }
      expect(coded('M'), 'M');
      expect(coded('f'), 'F');
      expect(coded('Female'), 'F');
      // One letter is not enough for the words alone, as on the web.
      expect(plain('M'), isNull);
      expect(coded('xyz'), isNull);
    });

    test('codes of digits are never found inside a longer text', () {
      final f = _gender({
        'options': ['12', '34'],
        'optionLabels': {'12': 'Male', '34': 'Female'},
      });
      expect(valueFor(docFieldOf(f), _mixed).value, '12');
      expect(valueFor(docFieldOf(f), 'ref 3412 x').value, isNull);
      expect(valueFor(docFieldOf(f), '34').value, '34');
    });

    test('several choices at once', () {
      final f = _gender({
        'multi': true,
        'options': ['r', 'g'],
        'optionLabels': {'r': 'Red', 'g': 'Green'},
      });
      expect(valueFor(docFieldOf(f), 'red, green').value, ['r', 'g']);
    });

    test('loaded choices stand for a definition that carries none', () {
      expect(valueFor(docFieldOf(_asked), '/MALE').value, isNull);
      final row = _read(
        _asked,
        options: const OcrOptions.ready(_genders),
      ).rowOf(_asked);
      expect(row.value, 'M');
    });
  });

  group('why a field stays empty', () {
    test('the remembered text does not suit the choices: said so', () {
      final review = _read(
        _gender({
          'options': ['Yes', 'No'],
        }),
      );
      final row = review.rows.single;
      expect(row.picked, isNull);
      expect(row.note, "That does not match any of this field's options.");
      expect(review.isOthersOpen.value, isTrue);
      expect(row.diagnostics, contains('located=yes code=no_match options=2'));
      expect(row.diagnostics, isNot(contains('Yes')));
    });

    test('choices that could not be had: said so', () {
      final review = _read(_asked, options: OcrOptions.failed);
      final row = review.rows.single;
      expect(row.note, OcrTexts.optionsNotLoaded);
      expect(row.diagnostics, contains('code=options_failed'));
      expect(row.diagnostics, contains('source=source_asked'));
      review.choose('gender', 0);
      expect(review.rows.single.error, OcrTexts.optionsNotLoaded);
    });

    test('a list waiting for its parent says nothing', () {
      final row = _read(_asked, options: OcrOptions.waiting).rows.single;
      expect(row.note, isNull);
    });

    test('the mapping does not name the field', () {
      final row = _read(_plain, templates: const []).rows.single;
      expect(row.diagnostics, contains('located=no_mapping'));
    });

    test(
      'choosing "/MALE" by hand gives the value, and applying stores it',
      () async {
        Map<String, Object>? applied;
        final review = _read(
          _coded,
          templates: const [],
          apply: (v) => applied = v,
        );
        review.choose(
          'gender',
          review.pieces.indexWhere((p) => p.text == '/MALE'),
        );
        expect(review.rows.single.error, isNull);
        expect(await review.apply(), 1);
        expect(applied, {'gender': 'M'});
      },
    );

    testWidgets('the review shows the reason and the debug line', (t) async {
      addTearDown(Get.reset);
      await t.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: Material(
            child: OcrReviewSheet(
              review: _read(_asked, options: OcrOptions.failed),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(OcrTexts.optionsNotLoaded), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ocr-diagnostics-gender')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  });

  group('asking for choices', () {
    test('a few at a time, and not for ever', () async {
      var running = 0;
      var most = 0;
      final fields = [
        for (var i = 0; i < 8; i++)
          FormFieldDef(
            name: 'l$i',
            caption: 'l$i',
            type: 'list',
            section: '',
            raw: const {},
          ),
      ];
      final out = await loadOcrOptions(fields, (f) async {
        most = ++running > most ? running : most;
        if (f.name == 'l7') await Completer<void>().future;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        running--;
        return const OcrOptions.ready(_genders);
      }, timeout: const Duration(milliseconds: 300));
      expect(most, 3);
      expect(out['l0']!.state, OcrOptionsState.ready);
      expect(out['l7']!.state, OcrOptionsState.failed);
    });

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

    Future<(FormController, _Choices)> open(Map<String, Object?> field) async {
      final choices = _Choices();
      final c = await openForm(
        formOf({
          'fields': [
            {'name': 'dept', 'caption': 'Dept', 'type': 'text'},
            field,
          ],
        }),
        logic,
        options: choices,
      );
      addTearDown(c.onClose);
      await settle();
      choices.calls = 0;
      return (c, choices);
    }

    Future<OcrOptions> load(
      FormController c, {
      Duration timeout = const Duration(seconds: 4),
    }) async => (await loadOcrOptions(
      await c.documentFields(),
      c.documentOptions,
      timeout: timeout,
    ))['gender']!;

    test('waits for a slow list, then fills and applies the value', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, choices) = await open(_asked.raw);
      choices.answer = (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        return _genders;
      };
      final options = await load(c);
      expect(options.state, OcrOptionsState.ready);
      final review = _read(_asked, options: options, apply: c.applyDocument);
      expect(review.rows.single.value, 'M');
      c.applyDocument({'gender': 'M'});
      expect(c.fields['gender']!.value.value, 'M');
      expect(c.fields['gender']!.labelOf('M'), 'Male');
    });

    test('a first refusal is asked once more', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, choices) = await open(_asked.raw);
      choices.answer = (call) async => call == 1 ? null : _genders;
      expect((await load(c)).state, OcrOptionsState.ready);
      expect(choices.calls, 2);
    });

    test('no answer in time: failed, nothing thrown', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, choices) = await open(_asked.raw);
      choices.answer = (_) => Completer<List<FormChoice>?>().future;
      final options = await load(c, timeout: const Duration(milliseconds: 200));
      expect(options.state, OcrOptionsState.failed);
    });

    final people = <String, Object?>{
      'name': 'gender',
      'caption': 'Gender',
      'type': 'list',
      'peopleQuery': {
        'params': {
          'd': {'field': 'dept'},
        },
      },
    };

    test('a list whose parent is empty waits without an error', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, choices) = await open(people);
      expect((await load(c)).state, OcrOptionsState.waiting);
      expect(choices.rowCalls, 0);
    });

    test('a busy server is asked again by the loader', () async {
      if (unusable != null) return markTestSkipped(unusable!);
      final (c, choices) = await open(people);
      choices.rows = (call) => call == 1
          ? const SocketCallError('busy')
          : const FieldRows(choices: _genders);
      c.setValue(c.fields['dept']!, 'x');
      final options = await load(c);
      expect(options.state, OcrOptionsState.ready);
      expect(options.choices, hasLength(3));
    });
  });
}
