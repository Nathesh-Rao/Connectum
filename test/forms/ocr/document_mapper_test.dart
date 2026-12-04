// The OCR mapper against the sample of section 9 of
// docs/Connectum-OCR-Fill-From-Document-Mobile-Contract.md and against vectors
// made by running the web's own code at v0.2.127 (tool/ocr/make_vectors.mjs).
// Where that code differs from the contract's section 9, the code counts.
import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/models/ocr_template.dart';
import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/features/forms/ocr/js_compat.dart';
import 'package:flutter_test/flutter_test.dart';

const _document =
    'Government of India\n'
    'Name  Asha Rao\n'
    'Date of Birth: 04/07/1990\n'
    'Phone: 98860 12345  Email: asha@example.com\n'
    'Address\n'
    '12 MG Road, Bengaluru';

Map<String, Object?> _piece(
  String text,
  String kind,
  int row,
  int cell,
  String label,
) => {'text': text, 'kind': kind, 'row': row, 'cell': cell, 'label': label};

final _pieces = [
  _piece('Government of India', 'cell', 0, 0, ''),
  // Section 9 has no label here: the first cell under a one-cell row has one.
  _piece('Name', 'cell', 1, 0, 'Government of India'),
  _piece('Asha Rao', 'cell', 1, 1, 'Name'),
  _piece('Name Asha Rao', 'row', 1, 0, ''),
  _piece('Date of Birth: 04/07/1990', 'cell', 2, 0, ''),
  _piece('04/07/1990', 'after', 2, 0, 'Date of Birth'),
  _piece('Phone: 98860 12345', 'cell', 3, 0, ''),
  _piece('98860 12345', 'after', 3, 0, 'Phone'),
  _piece('Email: asha@example.com', 'cell', 3, 1, ''),
  _piece('asha@example.com', 'after', 3, 1, 'Email'),
  _piece('Phone: 98860 12345 Email: asha@example.com', 'row', 3, 0, ''),
  _piece('Address', 'cell', 4, 0, ''),
  _piece('12 MG Road, Bengaluru', 'cell', 5, 0, 'Address'),
];

const _fp = [
  147722168260462,
  508214603349370,
  2822222741181985,
  3956554784009697,
  5467089848907190,
  8470688861590426,
];

const _fields = <DocField>[
  {'name': 'name', 'caption': 'Name', 'type': 'text'},
  {'name': 'dob', 'caption': 'Date of Birth', 'type': 'date'},
  {'name': 'phone', 'caption': 'Phone', 'type': 'mobile'},
  {'name': 'email', 'caption': 'Email', 'type': 'email'},
  {'name': 'address', 'caption': 'Address', 'type': 'text'},
];

Map<String, Object> _match(String n, String c, String t, String v, String f) =>
    {'name': n, 'caption': c, 'type': t, 'value': v, 'sure': true, 'found': f};

Map<String, dynamic> _extra() =>
    (jsonDecode(File('test/fixtures/ocr_vectors.json').readAsStringSync())
            as Map)
        .cast<String, dynamic>();

List<DocField> _fieldList(Object? raw) => [
  for (final f in raw as List) (f as Map).cast<String, Object?>(),
];

void main() {
  group('contract section 9', () {
    test('is what the web code gives for it now', () {
      final web = (_extra()['section9'] as Map).cast<String, dynamic>();
      final pieces = piecesOf(_document);
      expect(web['pieces'], _pieces);
      expect(web['fp'], _fp);
      expect(mapDocumentToFields(_document, _fields).toJson(), web['result']);
      expect(
        templateFrom(null, fingerprintOf(pieces), {
          'name': pieces[2],
          'dob': pieces[5],
          'address': pieces[12],
        }).toJson(),
        web['template'],
      );
      for (final pair in web['hashes'] as List) {
        expect(hashOf((pair as List)[0]), pair[1]);
      }
    });

    test('hashes', () {
      const vectors = {
        'Employee Code': 3654834809564277,
        'Date of Birth': 176437001601875,
        'Name': 508214603349370,
        'Government of India': 2822222741181985,
        // 2747859031070175 in section 9: vowel signs are kept now.
        'नाम': 790178749577693,
        'Fullname': 7085398381757619,
        'ID: 12': 1465226370749190,
        '  A-b_c  ': 5059922895146125,
        '!!!': 0,
      };
      vectors.forEach((text, hash) {
        expect(hashOf(text), hash, reason: text);
        expect(
          locatorOf(
            DocPiece(text: 'x', kind: 'cell', row: 0, cell: 0, label: text),
          ).l,
          hash,
          reason: text,
        );
      });
    });

    test('pieces, in order', () {
      expect([for (final p in piecesOf(_document)) p.toJson()], _pieces);
    });

    test('fingerprint', () {
      expect(fingerprintOf(piecesOf(_document)), _fp);
    });

    test('automatic match', () {
      expect(mapDocumentToFields(_document, _fields).toJson(), {
        'matches': [
          _match('name', 'Name', 'text', 'Asha Rao', 'Asha Rao'),
          _match('dob', 'Date of Birth', 'date', '1990-07-04', '04/07/1990'),
          // A mobile number carries its country code now.
          _match('phone', 'Phone', 'mobile', '+919886012345', '98860 12345'),
          _match(
            'email',
            'Email',
            'email',
            'asha@example.com',
            'asha@example.com',
          ),
          _match(
            'address',
            'Address',
            'text',
            '12 MG Road, Bengaluru',
            '12 MG Road, Bengaluru',
          ),
        ],
        'unmatched': <String>[],
      });
    });

    test('template, locate and similarity', () {
      final pieces = piecesOf(_document);
      final template = templateFrom(null, fingerprintOf(pieces), {
        'name': pieces[2],
        'dob': pieces[5],
      });
      expect(template.toJson(), {
        'id': '566202268082213',
        'fp': _fp,
        'map': {
          'name': {'k': 'cell', 'l': 508214603349370, 'r': 1, 'c': 1},
          'dob': {'k': 'after', 'l': 176437001601875, 'r': 2, 'c': 0},
        },
      });
      expect(
        {for (final e in template.map.entries) e.key: locate(pieces, e.value)},
        {'name': 2, 'dob': 5},
      );
      expect(similarity([1, 2, 3, 4], [3, 4, 5, 6]), closeTo(1 / 3, 1e-12));
    });

    test('parseDate', () {
      const vectors = <(String, String?)>[
        ('04/07/1990', '1990-07-04'),
        ('1990-07-04', '1990-07-04'),
        ('31/12/2020', '2020-12-31'),
        ('12/31/2020', '2020-12-31'),
        ('4th July 1990', '1990-07-04'),
        ('July 4, 1990', '1990-07-04'),
        ('04-07-90', '1990-07-04'),
        ('30/02/2020', null),
        ('15 Mar 51', '1951-03-15'),
        ('1899-01-01', null),
      ];
      for (final (text, want) in vectors) {
        expect(parseDate(text), want, reason: text);
      }
    });

    test('parseTime', () {
      const vectors = <(String, String?)>[
        ('9:30', '09:30'),
        ('09.30 pm', '21:30'),
        ('12:15 AM', '00:15'),
        ('13:00 PM', null),
        ('24:00', null),
        ('10:75', null),
      ];
      for (final (text, want) in vectors) {
        expect(parseTime(text), want, reason: text);
      }
    });

    test('parseNumber', () {
      const vectors = <(String, bool, String?)>[
        ('Rs. 1,25,000.50', false, '125000.5'),
        ('₹ 4,500/-', false, '4500'),
        ('12 kg', false, '12'),
        ('(250)', false, '-250'),
        ('-7', false, '-7'),
        ('abc', false, null),
        ('3.5', true, null),
        ('42', true, '42'),
      ];
      for (final (text, whole, want) in vectors) {
        expect(parseNumber(text, whole), want, reason: text);
      }
    });

    test('parseMobile', () {
      const vectors = <(String, bool, String?)>[
        ('+91 98860 12345', false, '9886012345'),
        ('098860 12345', false, '9886012345'),
        ('98860-12345', false, '9886012345'),
        ('+1 (415) 555-0100', false, '4155550100'),
        ('12345', false, null),
        ('9886012345', true, '+919886012345'),
        ('+44 20 7946 0958', true, '+442079460958'),
      ];
      for (final (text, code, want) in vectors) {
        expect(parseMobile(text, code), want, reason: text);
      }
    });

    test('matchOption', () {
      const vectors = <(String, List<String>, String?, bool)>[
        ('Male', ['Male', 'Female'], 'Male', true),
        ('MALE', ['Male', 'Female'], 'Male', true),
        ('Femle', ['Male', 'Female'], 'Female', false),
        ('Mr Ravi Kumar', ['Ravi', 'Ravi Kumar'], 'Ravi Kumar', true),
        ('Sin', ['Single', 'Married'], 'Single', false),
        ('xyz', ['Male', 'Female'], null, false),
      ];
      for (final (text, options, value, sure) in vectors) {
        expect(
          matchOption(text, options)?.toJson(),
          value == null ? null : {'value': value, 'sure': sure},
          reason: text,
        );
      }
    });

    test('coerce and valueFor', () {
      Object? of(DocField f, String t) => coerce(f, t)?.toJson();
      expect(of({'type': 'text'}, 'Hello'), {'value': 'Hello', 'sure': true});
      expect(of({'type': 'date', 'min': '2000-01-01'}, '04/07/1990'), isNull);
      expect(of({'type': 'number', 'min': 5}, '3'), isNull);
      expect(of({'type': 'email'}, 'Mail: A.B@X.com now'), {
        'value': 'a.b@x.com',
        'sure': true,
      });
      expect(of({'type': 'url'}, 'see www.example.com/x, ok'), {
        'value': 'https://www.example.com/x',
        'sure': true,
      });
      expect(
        of({
          'type': 'list',
          'multi': true,
          'options': ['Red', 'Green', 'Blue'],
        }, 'red, blue and pink'),
        {
          'value': ['Red', 'Blue'],
          'sure': false,
        },
      );
      expect(valueFor({'type': 'date'}, 'Asha').toJson(), {
        'error': 'That is not a date this field accepts.',
      });
    });
  });

  group('extra vectors from the web code', () {
    final v = _extra();

    test('norm, words, hash and label test', () {
      for (final s in v['strings'] as List) {
        final input = (s as Map)['in'] as String;
        final why = jsonEncode(input);
        expect(norm(input), s['norm'], reason: why);
        expect(words(input), s['words'], reason: why);
        expect(hashOf(input), s['hash'], reason: why);
        expect(looksLikeLabel(input), s['label'], reason: why);
      }
      for (final pair in v['hashRaw'] as List) {
        expect(hash53((pair as List)[0] as String), pair[1]);
      }
    });

    test('parsers and options', () {
      for (final r in v['parseNumber'] as List) {
        final text = (r as List)[0] as String;
        expect(parseNumber(text), r[1], reason: text);
        expect(parseNumber(text, true), r[2], reason: text);
      }
      for (final r in v['parseTime'] as List) {
        expect(parseTime((r as List)[0]), r[1], reason: '${r[0]}');
      }
      for (final r in v['parseDate'] as List) {
        expect(parseDate((r as List)[0]), r[1], reason: '${r[0]}');
      }
      for (final r in v['parseMobile'] as List) {
        final text = (r as List)[0] as String;
        expect(parseMobile(text), r[1], reason: text);
        expect(parseMobile(text, true), r[2], reason: text);
      }
      for (final r in v['matchOption'] as List) {
        expect(
          matchOption((r as List)[0], r[1])?.toJson(),
          r[2],
          reason: '${r[0]}',
        );
      }
    });

    test('label keys, shapes, unreadable text and digits', () {
      for (final r in v['looks'] as List) {
        final text = (r as List)[0] as String;
        final why = jsonEncode(text);
        expect(labelKey(text), r[1], reason: why);
        expect(shapeOf(text), r[2], reason: why);
        expect(looksGarbled(text), r[3], reason: why);
        expect(latinDigits(text), r[4], reason: why);
      }
    });

    test('text values and mobile numbers', () {
      for (final r in v['texts'] as List) {
        final text = (r as List)[0] as String;
        expect(
          coerce({'type': 'text', 'multiline': r[1]}, text)?.toJson(),
          r[2],
          reason: jsonEncode(text),
        );
      }
      for (final r in v['countries'] as List) {
        final text = (r as List)[0] as String;
        expect(coerce({'type': 'mobile'}, text)?.toJson(), r[1], reason: text);
      }
    });

    for (final d in v['documents'] as List) {
      final doc = (d as Map).cast<String, dynamic>();
      test('document ${doc['key']}', () {
        final text = doc['text'] as String;
        final fields = _fieldList(doc['fields']);
        expect(rowsOf(text), doc['rows']);
        final pieces = piecesOf(text);
        expect([for (final p in pieces) p.toJson()], doc['pieces']);
        final fp = fingerprintOf(pieces);
        expect(fp, doc['fp']);
        final result = mapDocumentToFields(text, fields);
        expect(result.toJson(), doc['result']);
        final choice = <String, DocPiece>{};
        for (final m in result.matches) {
          final p = pieces.where((p) => p.text == m.found).firstOrNull;
          if (p != null) choice[m.name] = p;
        }
        final template = templateFrom(null, fp, choice);
        expect(template.toJson(), doc['template']);
        final moved = piecesOf(doc['shifted']);
        expect({
          for (final e in template.map.entries) e.key: locate(moved, e.value),
        }, doc['located']);
        expect(
          similarity(fp, fingerprintOf(moved)),
          closeTo((doc['similarity'] as num).toDouble(), 1e-12),
        );
      });
    }
    for (final d in v['cards'] as List) {
      final card = (d as Map).cast<String, dynamic>();
      test('mixed script card ${card['key']}', () {
        final texts = {
          for (final doc in v['documents'] as List)
            (doc as Map)['key'] as String: doc['text'] as String,
        };
        final text = texts[card['key']]!;
        // The web maps the text trimmed; the rows are the same either way.
        expect(rowsOf(jsTrim(text)), card['trimmedRows']);
        expect(rowsOf(text), card['trimmedRows']);
        for (final s in card['texts'] as List) {
          final input = (s as Map)['in'] as String;
          final why = jsonEncode(input);
          expect(norm(input), s['norm'], reason: why);
          expect(words(input), s['words'], reason: why);
          expect(hashOf(input), s['hash'], reason: why);
          expect(looksLikeLabel(input), s['label'], reason: why);
        }
        final pieces = piecesOf(text);
        final fp = fingerprintOf(pieces);
        final locators = [for (final p in pieces) locatorOf(p)];
        expect([for (final l in locators) l.toJson()], card['locators']);
        for (final other in texts.keys) {
          final expected = (card['similar'] as Map)[other];
          if (expected == null) continue;
          final theirs = piecesOf(texts[other]);
          expect(
            similarity(fp, fingerprintOf(theirs)),
            closeTo((expected as num).toDouble(), 1e-12),
            reason: other,
          );
          expect(
            [for (final l in locators) locate(theirs, l)],
            (card['found'] as Map)[other],
            reason: other,
          );
        }
      });
    }
  });

  group('where Dart and JavaScript differ', () {
    test('lowercase: dotted I, final sigma, newer pairs', () {
      expect(jsLowerCase('İ'), 'i̇');
      expect(jsLowerCase('ΟΔΟΣ'), 'οδος');
      expect(jsLowerCase('Σ'), 'σ');
      expect(jsLowerCase('ΑΣ.Β'), 'ασ.β');
      expect(jsLowerCase('Ꭰ'), 'ꭰ');
    });

    test('trim keeps U+0085, which Dart\'s own trim removes', () {
      expect(jsTrim('\u0085a '), '\u0085a');
    });

    test('numbers are written without ".0" or a minus zero', () {
      expect(jsNumberText(100.0), '100');
      expect(jsNumberText(-0.0), '0');
      expect(jsNumberText(1e21), '1e+21');
    });

    test('equal items keep their order in a sort', () {
      final items = [for (var i = 0; i < 100; i++) (i % 2, i)];
      final sorted = jsSorted(items, (a, b) => a.$1 - b.$1);
      expect(
        [for (final s in sorted.take(50)) s.$2],
        [for (var i = 0; i < 100; i += 2) i],
      );
    });

    test('a regex \\s takes the Unicode spaces', () {
      expect(rowsOf('a  b  c'), [
        ['a', 'b', 'c'],
      ]);
    });
  });

  test('a later template wins a tie, below a half there is none', () {
    DocTemplate t(String id, List<int> fp) =>
        DocTemplate(id: id, fp: fp, map: const {});
    expect(
      bestTemplate(
        [
          t('1', [1, 2]),
          t('2', [1, 2]),
        ],
        [1, 2],
      )?.id,
      '2',
    );
    expect(
      bestTemplate(
        [
          t('1', [1, 9, 8]),
        ],
        [1, 2, 3],
      ),
      isNull,
    );
    expect(
      bestTemplate(
        [
          t('1', [1]),
        ],
        [1, 2],
      )?.id,
      '1',
    );
  });

  test('a piece with no row is not remembered; an old id is kept', () {
    const lone = DocPiece(text: 'x', kind: 'cell');
    final saved = templateFrom(
      const DocTemplate(id: '77', fp: [], map: {}),
      [1],
      {
        'a': lone,
        'b': const DocPiece(text: 'y', kind: 'cell', row: 0, cell: 0),
      },
    );
    expect(saved.id, '77');
    expect(saved.map.keys, ['b']);
  });
}
