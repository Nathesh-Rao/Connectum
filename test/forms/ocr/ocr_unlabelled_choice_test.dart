// A choice with no label in the document ("/MALE" and no "Gender"), through
// the review: the web's Gender field over invented cards.
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/features/forms/ocr/ocr_fields.dart';
import 'package:connectum/features/forms/ocr/ocr_form.dart';
import 'package:connectum/features/forms/ocr/ocr_options.dart';
import 'package:connectum/features/forms/ocr/ocr_review_controller.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter_test/flutter_test.dart';

FormFieldDef _field(String name, String type, Map<String, Object?> more) =>
    FormFieldDef(
      name: name,
      caption: name,
      type: type,
      section: '',
      raw: {'name': name, 'caption': name, 'type': type, ...more},
    );

const _options = ['Male', 'Female', 'Transgender'];
final _gender = _field('gender', 'list', {'multi': false, 'options': _options});

const _card = 'SAMPLE CARD\nKalpit Vyakti\nDOB: 03/04/1999\n/MALE';

OcrReviewController _read(
  FormFieldDef f,
  String text, {
  OcrOptions? options,
  List<DocTemplate> templates = const [],
  void Function(Map<String, Object>)? apply,
  void Function(DocTemplate)? remember,
}) => OcrReviewController.read(
  form: OcrForm(
    name: () => 'f',
    fillable: () async => [f],
    valueOf: (_) => null,
    show: (_, v) => '$v',
    apply: apply ?? (_) {},
    remember: (_, t) => remember?.call(t),
  ),
  text: text,
  fields: [f],
  templates: templates,
  options: {if (f.type == 'list') f.name: options ?? ocrOptionsOfDefinition(f)},
);

void main() {
  test('"/MALE" with no Gender label fills Male, as a guess', () async {
    final mapping = mapDocumentToFields(_card, [automaticFieldOf(_gender)]);
    expect(mapping.matches.single.value, 'Male');
    expect(mapping.matches.single.sure, isFalse);
    expect(mapping.matches.single.found, 'Male');
    Map<String, Object>? applied;
    final review = _read(_gender, _card, apply: (v) => applied = v);
    final row = review.rowOf(_gender);
    expect(row.value, 'Male');
    expect(row.isGuess, isTrue);
    expect(review.outcome, OcrOutcome.automatic);
    expect(
      row.diagnostics,
      contains('auto=found template=not_named located=no_mapping'),
    );
    expect(row.diagnostics, endsWith('value=ok'));
    expect(row.diagnostics, isNot(contains('Male')));
    expect(await review.apply(), 1);
    expect(applied, {'gender': 'Male'});
  });

  test('"/MALE" and "Female" somewhere fills nothing', () {
    final review = _read(_gender, '$_card\nHostel for Female students');
    final row = review.rowOf(_gender);
    expect(row.picked, isNull);
    expect(row.diagnostics, contains('auto=none'));
    expect(row.diagnostics, endsWith('value=none'));
  });

  test('a multi choice is not guessed', () {
    final f = _field('g', 'list', {'multi': true, 'options': _options});
    expect(_read(f, _card).rowOf(f).picked, isNull);
  });

  test('a template that does not name it leaves the automatic match', () {
    final pieces = piecesOf(_card);
    final dobOnly = templateFrom(null, fingerprintOf(pieces), {
      'dob': pieces.firstWhere((p) => p.text == '03/04/1999'),
    });
    final row = _read(_gender, _card, templates: [dobOnly]).rowOf(_gender);
    expect(row.value, 'Male');
    expect(row.hint, isNull);
    expect(
      row.diagnostics,
      contains('auto=found template=not_named located=not_in_mapping'),
    );
  });

  test('a static list is matched on its stored options only', () {
    final coded = _field('gender', 'list', {
      'options': ['M', 'F'],
      'optionLabels': {'M': 'Male', 'F': 'Female'},
    });
    final review = _read(coded, _card);
    expect(review.rowOf(coded).picked, isNull);
    // The person's own choice still counts the shown words.
    review.choose('gender', review.pieces.indexWhere((p) => p.text == '/MALE'));
    expect(review.rowOf(coded).value, 'M');
  });

  test('a list with no stored choices takes the loaded ones', () {
    final asked = _field('gender', 'list', {'source': 'genders'});
    final row = _read(
      asked,
      _card,
      options: const OcrOptions.ready([
        FormChoice('M', 'Male'),
        FormChoice('F', 'Female'),
      ]),
    ).rowOf(asked);
    expect(row.value, 'M');
    expect(row.isGuess, isTrue);
  });

  group('unreadable text', () {
    final address = _field('address', 'text', const {});
    const text = 'SAMPLE CARD\nHeading\n6QRuGML)';

    DocTemplate pointing() {
      final pieces = piecesOf(text);
      return templateFrom(null, fingerprintOf(pieces), {
        'address': pieces.firstWhere((p) => p.text == '6QRuGML)'),
      });
    }

    test('a remembered mapping never points at it', () {
      final row = _read(address, text, templates: [pointing()]).rowOf(address);
      expect(row.picked, isNull);
      expect(row.note, OcrTexts.unreadableText);
      expect(row.diagnostics, contains('code=unreadable'));
    });

    test('chosen by hand it is filled, never remembered', () async {
      Map<String, Object>? applied;
      DocTemplate? saved;
      final review = _read(
        address,
        text,
        apply: (v) => applied = v,
        remember: (t) => saved = t,
      );
      review.choose(
        'address',
        review.pieces.indexWhere((p) => p.text == '6QRuGML)'),
      );
      expect(await review.apply(), 1);
      expect(applied, {'address': '6QRuGML)'});
      expect(saved?.map, isEmpty);
    });
  });

  test('a long piece is cut as the web cuts it', () {
    expect(OcrTexts.clip('a' * 71), '${'a' * 67}…');
    expect(OcrTexts.clip('a\nb'), 'a b');
  });
}
