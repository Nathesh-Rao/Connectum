// Which remembered mapping a scan takes, what the review says about it, and
// what a save would keep. All text is invented.
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/features/forms/ocr/ocr_fields.dart';
import 'package:connectum/features/forms/ocr/ocr_form.dart';
import 'package:connectum/features/forms/ocr/ocr_review_controller.dart';
import 'package:connectum/features/forms/ocr/ocr_scan_diagnostics.dart';
import 'package:connectum/features/forms/ocr/widgets/ocr_review_sheet.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

// Two options are words of it, so nothing is guessed for the Gender field.
const _text =
    'SAMPLE IDENTITY CARD\nKalpit Vyakti\nDOB: 01/01/1990\n/ MALE\nFemale Footer';

final _def = FormDefinition.fromMap('card_form', 'user', {
  'name': 'card_form',
  'fields': [
    {'name': 'dob', 'caption': 'DOB', 'type': 'date'},
    {
      'name': 'sex',
      'caption': 'Gender',
      'type': 'list',
      'options': ['Male', 'Female', 'Transgender'],
    },
  ],
});

DocPiece _piece(String text) =>
    piecesOf(_text).firstWhere((p) => p.text == text);
final _fp = fingerprintOf(piecesOf(_text));

DocTemplate _saved(String id, Map<String, String> picks, {List<int>? fp}) =>
    templateFrom(DocTemplate(id: id, fp: const [], map: const {}), fp ?? _fp, {
      for (final e in picks.entries) e.key: _piece(e.value),
    });

DocTemplate _dobOnly([String id = '111111222']) =>
    _saved(id, {'dob': '01/01/1990'});
DocTemplate _both([String id = '333333444']) =>
    _saved(id, {'dob': '01/01/1990', 'sex': '/ MALE'});

OcrReviewController _read(
  List<DocTemplate> templates, {
  void Function(DocTemplate)? remember,
}) => OcrReviewController.read(
  form: OcrForm(
    name: () => _def.name,
    fillable: () async => _def.fields,
    valueOf: (_) => null,
    show: (_, v) => '$v',
    apply: (_) {},
    remember: (_, t) => remember?.call(t),
  ),
  text: _text,
  fields: _def.fields,
  templates: templates,
  input: const OcrScanInput(source: 'file', bytes: 1234, mime: 'image/jpeg'),
);

void main() {
  final sex = _def.fields[1];

  group('which mapping', () {
    test('a tie goes to the later one in the server\'s order', () {
      final first = _both(), later = _dobOnly();
      expect(_read([first, later]).template, same(later));
      expect(_read([later, first]).template, same(first));
      expect(_read([later, first]).rowOf(sex).value, 'Male');
    });

    test('a closer one wins wherever it stands', () {
      final far = _saved('5', {'dob': '01/01/1990'}, fp: [..._fp, 1, 2]);
      expect(_read([_both(), far]).template?.id, '333333444');
    });
  });

  test('the definition\'s aliases reach the mapper', () {
    final def = FormDefinition.parse(
      'f',
      'user',
      '{"name":"f","fields":[{"name":"born","caption":"Birth","type":"date",'
          '"aliases":["DOB"]}]}',
    );
    final doc = docFieldOf(def.fields.single);
    expect(doc['aliases'], ['DOB']);
    expect(
      mapDocumentToFields(_text, [doc]).matches.single.value,
      '1990-01-01',
    );
  });

  test('mappings are kept under the definition\'s own name', () {
    expect(ocrFormName(_def, 'Card Form'), 'card_form');
    final other = FormDefinition.fromMap('typed', 'user', {'name': 'own'});
    expect(ocrFormName(other, 'typed'), 'own');
    expect(
      ocrFormName(FormDefinition.fromMap('typed', 'user', {}), 'x'),
      'typed',
    );
    expect(ocrFormName(null, 'asked'), 'asked');
  });

  group('not remembered yet', () {
    test('said for a field the used mapping does not name', () {
      final review = _read([_dobOnly()]);
      expect(review.outcome, OcrOutcome.remembered);
      expect(review.rowOf(sex).hint, OcrTexts.notRemembered);
      expect(review.rowOf(sex).note, isNull);
      review.choose('sex', 0);
      expect(review.rowOf(sex).hint, isNull);
    });

    test('not said without a mapping, or when it names the field', () {
      expect(_read(const []).rowOf(sex).hint, isNull);
      final gone = _saved('7', {'dob': '01/01/1990', 'sex': 'Kalpit Vyakti'});
      final row = _read([gone]).rowOf(sex);
      expect(row.hint, isNull);
      expect(row.note, isNotNull);
    });

    testWidgets('shown in the review, under the debug block', (t) async {
      addTearDown(Get.reset);
      final review = _read([_dobOnly()])..isOthersOpen.value = true;
      await t.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: Material(child: OcrReviewSheet(review: review)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(OcrTexts.notRemembered), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ocr-scan-diagnostics')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('ocr-scan-diagnostics')));
      await t.pump();
      expect(find.textContaining('templates=1'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('diagnostics', () {
    test('each mapping: id cut short, similarity, what it names', () {
      final lines = _read([_both(), _dobOnly()]).scanDiagnostics;
      expect(lines, contains('scan source=file bytes=1234 mime=image/jpeg'));
      expect(lines, contains('scan rows=5 pieces=6 fp=${_fp.length}'));
      expect(lines, contains('fields fillable=2 unfilled=f2'));
      expect(lines, contains('templates=2'));
      expect(
        lines,
        contains(
          '#1 id=333333 sim=1.000 fp=${_fp.length} map=2 '
          'names=f2:ok@cell.r3.c0',
        ),
      );
      expect(
        lines,
        contains(
          '#2 id=111111 sim=1.000 fp=${_fp.length} map=1 names=none CHOSEN',
        ),
      );
      expect(
        lines.last,
        'apply=replace id=111111 map=1 keeps=1 forgets=0 adds=0',
      );
    });

    test('no text, value or name in them', () {
      final all = _read([_both(), _dobOnly()]).scanDiagnostics.join('\n');
      for (final secret in ['Kalpit', '1990', 'MALE', 'Male', 'IDENTITY']) {
        expect(all, isNot(contains(secret)));
      }
    });

    test('at most twelve mappings are listed', () {
      final many = [for (var i = 0; i < 20; i++) _dobOnly('$i')];
      final lines = _read(many).scanDiagnostics;
      expect(lines.where((l) => l.startsWith('#')), hasLength(12));
    });
  });

  group('what a save keeps', () {
    test('the chosen id is reused and unfilled fields are forgotten', () async {
      final old = _both();
      DocTemplate? saved;
      final review = _read([old], remember: (t) => saved = t)
        ..choose('sex', null);
      expect(
        review.saveDiagnostics,
        'apply=replace id=333333 map=1 keeps=1 forgets=1 adds=0',
      );
      await review.apply();
      expect(saved?.id, old.id);
      expect(saved?.fp, _fp);
      expect(saved?.map.keys, ['dob']);
    });

    test('without a mapping a new id is made from the fingerprint', () async {
      DocTemplate? saved;
      final review = _read(const [], remember: (t) => saved = t)
        ..choose('sex', piecesOf(_text).indexWhere((p) => p.text == '/ MALE'));
      expect(review.saveDiagnostics, startsWith('apply=new id='));
      await review.apply();
      expect(saved?.id, '${hash53(_fp.join(','))}');
    });
  });
}
