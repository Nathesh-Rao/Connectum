// Every case of the web's connectum-plugins/ocr/tests/frontend/
// documentMapper.test.mjs at tag v0.2.127: same inputs, same expectations.
// All text is invented.
import 'dart:convert';

import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

DocField _f(String name, [String type = 'text', DocField extra = const {}]) {
  final words = name.replaceAll('_', ' ');
  return {
    'name': name,
    'caption': '${words[0].toUpperCase()}${words.substring(1)}',
    'type': type,
    ...extra,
  };
}

DocField _t(
  String name,
  String caption, [
  String type = 'text',
  DocField extra = const {},
]) => {'name': name, 'caption': caption, 'type': type, ...extra};

DocMapping _map(Object? text, List<DocField> fields) =>
    mapDocumentToFields(text, fields);

Object? _get(DocMapping r, String name) =>
    r.matches.where((m) => m.name == name).firstOrNull?.value;

Map<String, Object> _all(DocMapping r) => {
  for (final m in r.matches) m.name: m.value,
};

List<String> _sorted(List<String> l) => [...l]..sort();

const _card =
    'Government of India\nName: Asha Rao\nDOB: 05/03/1990\nMale\n1234 5678 9012';
const _card2 =
    'Government of India\nName: Ravi Kumar\nDOB: 17/11/1985\nMale\n9876 5432 1098';
const _pan =
    'Income Tax Department\nPermanent Account Number\nABCDE1234F\nName\nAsha Rao';

String _bilingual([String extra = '']) =>
    'Government of India\nTo\n${extra}Asha Rao\nS/O Ravi,\n12,\nMain Road,\n'
    'VTC: Kil Nagar,\nPO: Kil Post,\nPIN Code: 641002,\n'
    'Mobile: 9886012345  Aadhaar is proof\nGovernment of India\n'
    'DOB: 03/04/1999  MALE\nAddress:  .的\n12 Main Road, Kil Nagar\n'
    'PO: Kil Post\nSignature\n9876 5432 1098';

void main() {
  test('dates', () {
    const cases = <(String, String?)>[
      ('31/12/2024', '2024-12-31'),
      ('01-02-2024', '2024-02-01'),
      ('12/31/2024', '2024-12-31'),
      ('2024-03-09', '2024-03-09'),
      ('5 Mar 2023', '2023-03-05'),
      ('5th March, 2023', '2023-03-05'),
      ('March 5, 2023', '2023-03-05'),
      ('05.03.99', '1999-03-05'),
      ('29/02/2023', null),
      ('31/04/2024', null),
      ('hello', null),
      ('', null),
      ('99/99/9999', null),
    ];
    for (final (text, want) in cases) {
      expect(parseDate(text), want, reason: text);
    }
  });

  test('times', () {
    const cases = <(String, String?)>[
      ('14:30', '14:30'),
      ('2:30 PM', '14:30'),
      ('12:05 am', '00:05'),
      ('12:05 pm', '12:05'),
      ('25:00', null),
      ('10:75', null),
      ('13:00 pm', null),
      ('noon', null),
    ];
    for (final (text, want) in cases) {
      expect(parseTime(text), want, reason: text);
    }
  });

  test('numbers', () {
    expect(parseNumber('Rs. 1,25,000.50'), '125000.5');
    expect(parseNumber('₹ 4,500/-'), '4500');
    expect(parseNumber('12 kg'), '12');
    expect(parseNumber('(250)'), '-250');
    expect(parseNumber('-3.5'), '-3.5');
    expect(parseNumber('abc'), isNull);
    expect(parseNumber('12.5', true), isNull);
    expect(parseNumber('12', true), '12');
    expect(parseNumber(''), isNull);
  });

  test('mobile and options', () {
    expect(parseMobile('+91 98860 00000'), '9886000000');
    expect(parseMobile('98860 00000'), '9886000000');
    expect(parseMobile('98860 00000', true), '+919886000000');
    expect(parseMobile('+44 7911 123456', true), '+447911123456');
    expect(parseMobile('12345'), isNull);
    Object? m(String t, List<String> o) => matchOption(t, o)?.toJson();
    const two = ['Male', 'Female'];
    expect(m('Mal e', two), {'value': 'Male', 'sure': true});
    expect(m('Femle', two), {'value': 'Female', 'sure': false});
    expect(m('FEMALE', two), {'value': 'Female', 'sure': true});
    expect(matchOption('Male', two)?.value, 'Male');
    expect(m('xyz', two), isNull);
    expect(m('', ['a']), isNull);
    expect(m('a', []), isNull);
  });

  test('same cell, beside, and below a label', () {
    final r = _map('Full name: Asha Rao\nAge   31\nCity\nMysuru', [
      _f('full_name'),
      _f('age', 'wholenumber'),
      _f('city'),
    ]);
    expect(_all(r), {'full_name': 'Asha Rao', 'age': '31', 'city': 'Mysuru'});
    expect(r.unmatched, isEmpty);
  });

  test('a table: several pairs per row', () {
    final r = _map('First name  Asha  Last name  Rao\nAge  31', [
      _f('first_name'),
      _f('last_name'),
      _f('age', 'number'),
    ]);
    expect(_all(r), {'first_name': 'Asha', 'last_name': 'Rao', 'age': '31'});
  });

  test('a label is never taken as another field\'s value', () {
    final r = _map('Name:\nPhone: 98860 00000\nEmail:', [
      _f('name'),
      _f('phone', 'mobile'),
      _f('email', 'email'),
    ]);
    expect(_get(r, 'name'), isNull);
    expect(_get(r, 'phone'), '+919886000000');
    expect(_sorted(r.unmatched), ['email', 'name']);
  });

  test('longest label wins', () {
    final r = _map('Date of birth: 05/03/1990\nDate: 01/10/2024', [
      _f('date', 'date'),
      _f('date_of_birth', 'date'),
    ]);
    expect(_get(r, 'date_of_birth'), '1990-03-05');
    expect(_get(r, 'date'), '2024-10-01');
  });

  test('separators and case', () {
    final fields = [_f('company'), _f('role')];
    for (final sep in [':', ' -', '=', ' |', ' –', '：']) {
      final r = _map('COMPANY$sep Acme Ltd\nrole$sep   Analyst', fields);
      expect(_get(r, 'company'), 'Acme Ltd', reason: sep);
      expect(_get(r, 'role'), 'Analyst', reason: sep);
    }
  });

  test('choices come from the options, near spellings are unsure', () {
    final fields = [
      _f('gender', 'list', {
        'options': ['Male', 'Female', 'Other'],
      }),
      _f('dept', 'list', {
        'options': ['Finance', 'Operations'],
      }),
    ];
    final r = _map('Gender: female\nDept: Operatons', fields);
    expect(_get(r, 'gender'), 'Female');
    expect(r.matches.firstWhere((m) => m.name == 'gender').sure, isTrue);
    expect(_get(r, 'dept'), 'Operations');
    expect(r.matches.firstWhere((m) => m.name == 'dept').sure, isFalse);
    expect(_get(_map('Gender: martian', fields), 'gender'), isNull);
  });

  test('a multi choice takes several', () {
    final r = _map('Skills: Erlang, react and SQL', [
      _f('skills', 'list', {
        'multi': true,
        'options': ['Erlang', 'React', 'SQL'],
      }),
    ]);
    expect(_get(r, 'skills'), ['Erlang', 'React', 'SQL']);
  });

  test('min and max are respected', () {
    final r = _map('Days: 45\nFrom date: 05/03/2019\nAge: thirty', [
      _f('days', 'wholenumber', {'min': 1, 'max': 30}),
      _f('from_date', 'date', {'min': '2024-01-01'}),
      _f('age', 'wholenumber'),
    ]);
    expect(r.matches, isEmpty);
    expect(_sorted(r.unmatched), ['age', 'days', 'from_date']);
  });

  test('a lone email or web address goes to the one field of its kind', () {
    final r = _map('Name: Asha\nreach me on asha@example.com or www.asha.dev', [
      _f('contact', 'email'),
      _f('site', 'url'),
      _f('name'),
    ]);
    expect(_get(r, 'contact'), 'asha@example.com');
    expect(_get(r, 'site'), 'https://www.asha.dev');
    expect(_map('a@x.com b@y.com', [_f('contact', 'email')]).matches, isEmpty);
    expect(
      _map('a@x.com', [_f('e1', 'email'), _f('e2', 'email')]).matches,
      isEmpty,
    );
  });

  test('fields a document cannot fill are left out', () {
    final r = _map('Photo: x\nName: Asha', [
      _f('photo', 'file'),
      _f('pay', 'payment'),
      _f('where', 'location'),
      _f('code', 'autogenerate'),
      _f('name'),
    ]);
    expect(r.matches, hasLength(1));
    expect(r.unmatched, isEmpty);
  });

  test('aliases are searched', () {
    final r = _map('Contact number: 98860 00000', [
      _f('mobile_no', 'mobile', {
        'aliases': ['Cell', 'Contact number'],
      }),
    ]);
    expect(_get(r, 'mobile_no'), '+919886000000');
  });

  test('edge input', () {
    final empty = {
      'matches': <Object>[],
      'unmatched': ['a'],
    };
    expect(_map('', [_f('a')]).toJson(), empty);
    expect(_map(null, [_f('a')]).toJson(), empty);
    expect(_map('x', []).toJson(), {'matches': [], 'unmatched': []});
    _map('\u0000￿ Name:\t\t\n\n\n::::', [_f('name')]);
    final big =
        '${[for (var i = 0; i < 5000; i++) 'Row $i  value $i'].join('\n')}'
        '\nName: Zed';
    final watch = Stopwatch()..start();
    expect(_get(_map(big, [_f('name')]), 'name'), 'Zed');
    expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
    expect(
      _get(_map('Qty (kg): 12', [_t('q', 'Qty (kg)', 'number')]), 'q'),
      '12',
    );
    expect(_get(_map('नाम: आशा', [_t('n', 'नाम')]), 'n'), 'आशा');
  });

  test('one value is not used for two fields', () {
    final r = _map('Phone: 98860 00000', [
      _f('phone', 'mobile'),
      _f('alt_phone', 'mobile'),
    ]);
    expect(_get(r, 'phone'), '+919886000000');
    expect(_get(r, 'alt_phone'), isNull);
  });

  test('rowsOf splits cells on two spaces or a tab', () {
    expect(rowsOf('a  b\tc\n\n d '), [
      ['a', 'b', 'c'],
      ['d'],
    ]);
  });

  test('coerce: text is trimmed and capped', () {
    expect(coerce({'type': 'text'}, '  hi ')?.value, 'hi');
    expect(coerce({'type': 'text'}, 'x' * 900)?.value, hasLength(500));
    expect(
      coerce({'type': 'text', 'multiline': true}, 'x' * 9000)?.value,
      hasLength(4000),
    );
    expect(coerce({'type': 'weird'}, 'x'), isNull);
  });

  test('OCR drops the space after the colon', () {
    final r = _map(
      'EMPLOYEEONBOARDINGFORM\nMobile:9886000000\nDate of birth:05/03/1990',
      [_f('mobile', 'mobile'), _f('date_of_birth', 'date')],
    );
    expect(_get(r, 'mobile'), '+919886000000');
    expect(_get(r, 'date_of_birth'), '1990-03-05');
    expect(
      _get(_map('Dates: 05/03/1990', [_f('date', 'date')]), 'date'),
      isNull,
    );
  });

  test('real OCR output of a labelled list and of a table', () {
    final r1 = _map(
      'EMPLOYEEONBOARDINGFORM\nFull name: Asha Rao\nDate of birth: 05/03/1990\n'
      'Mobile:9886000000\nEmail: asha.rao@example.com\nDepartment: Finance\n'
      'Joining date: 12 Jan 2024\nSalary: Rs. 1,25,000',
      [
        _f('full_name'),
        _f('date_of_birth', 'date'),
        _f('mobile', 'mobile'),
        _f('email', 'email'),
        _f('department', 'list', {
          'options': ['Finance', 'Operations'],
        }),
        _f('joining_date', 'date'),
        _f('salary', 'number'),
      ],
    );
    expect(_all(r1), {
      'full_name': 'Asha Rao',
      'date_of_birth': '1990-03-05',
      'mobile': '+919886000000',
      'email': 'asha.rao@example.com',
      'department': 'Finance',
      'joining_date': '2024-01-12',
      'salary': '125000',
    });
    final r2 = _map(
      'VISITRECORD\nPatient name  Ravi Kumar\nAge  47\n'
      'Visit date  2024-11-02\nGender  Male\nPhone  +91 99000 11111',
      [
        _f('patient_name'),
        _f('age', 'wholenumber'),
        _f('visit_date', 'date'),
        _f('gender', 'list', {
          'options': ['Male', 'Female'],
        }),
        _f('phone', 'mobile', {'withCountryCode': true}),
      ],
    );
    expect(_all(r2), {
      'patient_name': 'Ravi Kumar',
      'age': '47',
      'visit_date': '2024-11-02',
      'gender': 'Male',
      'phone': '+919900011111',
    });
  });

  test('OCR runs the words of a label together', () {
    final r = _map('Fullname:Asha Rao\nDateofbirth:05/03/1990', [
      _f('full_name'),
      _f('date_of_birth', 'date'),
    ]);
    expect(_get(r, 'full_name'), 'Asha Rao');
    expect(_get(r, 'date_of_birth'), '1990-03-05');
    expect(_get(_map('Username: x', [_f('name')]), 'name'), isNull);
    expect(_get(_map('Ideal: x', [_f('id')]), 'id'), isNull);
  });

  test('pieces know their place and their label', () {
    final p = piecesOf('Name: Asha Rao\nCity  Pune  India');
    final after = p.firstWhere((x) => x.text == 'Asha Rao');
    expect(
      (after.kind, after.row, after.cell, after.label),
      ('after', 0, 0, 'Name'),
    );
    final pune = p.firstWhere((x) => x.text == 'Pune');
    expect((pune.kind, pune.cell, pune.label), ('cell', 1, 'City'));
    expect(
      p.any((x) => x.kind == 'row' && x.text == 'City Pune India'),
      isTrue,
    );
    expect([for (final x in piecesOf('a  b')) x.text], ['a', 'b', 'a b']);
    expect(piecesOf(''), isEmpty);
    expect(piecesOf('x' * 400), isEmpty);
  });

  test('a label on the line above names the value under it', () {
    expect(
      piecesOf(_pan).firstWhere((x) => x.text == 'Asha Rao').label,
      'Name',
    );
  });

  test('fingerprint: stable between documents of one kind', () {
    final a = fingerprintOf(piecesOf(_card));
    final b = fingerprintOf(piecesOf(_card2));
    final pan = fingerprintOf(piecesOf(_pan));
    expect(similarity(a, b), greaterThanOrEqualTo(0.4));
    expect(similarity(a, pan), lessThan(0.2));
    expect(a.every((n) => n >= 0 && n <= 9007199254740991), isTrue);
    expect(a.length, lessThanOrEqualTo(60));
    expect(similarity([], a), 0);
  });

  test('a mapping applies to the same kind of card, not another', () {
    final first = piecesOf(_card);
    final choice = {
      'full_name': first.firstWhere((p) => p.text == 'Asha Rao'),
      'dob': first.firstWhere((p) => p.text == '05/03/1990'),
    };
    final t = templateFrom(null, fingerprintOf(first), choice);
    expect(t.id, matches(r'^\d{1,24}$'));
    expect(t.map, hasLength(2));
    expect(jsonEncode(t.toJson()), isNot(contains('Asha')));
    final second = piecesOf(_card2);
    final fp2 = fingerprintOf(second);
    expect(bestTemplate([t], fp2), same(t));
    expect(second[locate(second, t.map['full_name']!)].text, 'Ravi Kumar');
    expect(
      valueFor(
        _f('dob', 'date'),
        second[locate(second, t.map['dob']!)].text,
      ).value,
      '1985-11-17',
    );
    expect(bestTemplate([t], fingerprintOf(piecesOf(_pan))), isNull);
    expect(bestTemplate([], fp2), isNull);
    expect(templateFrom(t, fp2, choice).id, t.id);
  });

  test('locate: by label first, then by place', () {
    final p = piecesOf('Name: Asha\nCity: Pune');
    final city = p.firstWhere((x) => x.text == 'Pune');
    expect(p[locate(p, locatorOf(city))].text, 'Pune');
    final moved = piecesOf('City: Goa\nName: Asha');
    expect(moved[locate(moved, locatorOf(city))].text, 'Goa');
    final nowhere = locatorOf(
      const DocPiece(text: 'x', kind: 'cell', row: 99, cell: 99),
    );
    // The web's garbage cases are no DocLocator here; a place that does not
    // exist with a look that does not either points nowhere.
    expect(locate([], nowhere), -1);
  });

  test('a piece without a place is never remembered', () {
    final t = templateFrom(
      null,
      [1, 2],
      {
        'a': const DocPiece(text: 'found by the machine', kind: 'cell'),
        'b': piecesOf('x  y')[1],
      },
    );
    expect(t.map.keys, ['b']);
  });

  test('the text chosen by hand is checked against the field', () {
    const two = {
      'options': ['Male', 'Female'],
    };
    expect(
      valueFor(_f('dob', 'date'), 'Asha Rao').error,
      'That is not a date this field accepts.',
    );
    expect(
      valueFor(_f('n', 'wholenumber'), '12.5').error,
      'That is not a whole number this field accepts.',
    );
    expect(
      valueFor(_f('c', 'list', two), 'Zebra').error,
      "That does not match any of this field's options.",
    );
    expect(valueFor(_f('c', 'list', two), 'Male').value, 'Male');
    expect(
      valueFor(_f('e', 'email'), 'mail asha@x.com now').value,
      'asha@x.com',
    );
    expect(valueFor(_f('t'), 'anything at all').value, 'anything at all');
  });

  group('regional languages and bilingual documents', () {
    test('a Tamil or Hindi caption keeps its vowel signs', () {
      expect(
        _all(
          _map('பெயர்: குமார்\nபிறந்த தேதி: 03/04/1999', [
            _t('n', 'பெயர்'),
            _t('d', 'பிறந்த தேதி', 'date'),
          ]),
        ),
        {'n': 'குமார்', 'd': '1999-04-03'},
      );
      expect(
        _all(
          _map('नाम: राम कुमार\nजन्म तिथि: 03/04/1999', [
            _t('n', 'नाम'),
            _t('d', 'जन्म तिथि', 'date'),
          ]),
        ),
        {'n': 'राम कुमार', 'd': '1999-04-03'},
      );
    });

    test('a label after another script in the same cell is found', () {
      expect(
        _all(
          _map(
            'பதிவேட்டு எண்/ Enrolment No.: 2726/11108/97256\n'
            'நாள்/DOB: 03/04/1999\nm 9iGT/DOB: 01/01/2000',
            [_t('e', 'Enrolment No.'), _t('d', 'DOB', 'date')],
          ),
        ),
        {'e': '2726/11108/97256', 'd': '1999-04-03'},
      );
    });

    test('not inside a longer label of the same script', () {
      final fields = [_t('n', 'Name')];
      expect(_all(_map("Father's Name: Ravi", fields)), isEmpty);
      expect(_all(_map("Father's Name: Ravi\nName: Asha", fields)), {
        'n': 'Asha',
      });
    });

    test('digits of other scripts', () {
      expect(latinDigits('०३/०४/१९९९ ௧௨ ٣٤ ০১'), '03/04/1999 12 34 01');
      expect(
        _all(
          _map('Mobile: ९८८६०१२३४५\nDOB: ०३/०४/१९९९\nAmount: ௧௨௫௦', [
            _t('m', 'Mobile', 'mobile'),
            _t('d', 'DOB', 'date'),
            _t('a', 'Amount', 'number'),
          ]),
        ),
        {'m': '+919886012345', 'd': '1999-04-03', 'a': '1250'},
      );
      expect(_map('Name: ९८', [_t('n', 'Name')]).matches.first.value, '९८');
    });

    test('a caption ending in a full stop, options in another script', () {
      expect(
        _all(_map('Enrolment No.: 55\nNo. 7', [_t('e', 'Enrolment No.')])),
        {'e': '55'},
      );
      expect(matchOption('பெண்', ['ஆண்', 'பெண்'])?.value, 'பெண்');
      expect(matchOption('ஆண்/ MALE', ['ஆண்', 'பெண்', 'MALE'])?.value, 'MALE');
    });
  });

  group('a scan of a bilingual card', () {
    test('trailing marks go, one stray mark is no value', () {
      final r = _map(_bilingual(), [_t('vtc', 'VTC'), _t('po', 'PO')]);
      expect([_get(r, 'vtc'), _get(r, 'po')], ['Kil Nagar', 'Kil Post']);
      expect(coerce(_t('x', 'X'), '.的'), isNull);
      expect(coerce(_t('x', 'X'), 'A.'), isNull);
      expect(
        coerce(
          _t('x', 'X', 'text', {'multiline': true}),
          'Line one,\nline two,',
        )?.value,
        'Line one,\nline two,',
      );
    });

    test('a multi-line field takes the rows under its label', () {
      final r = _map(_bilingual(), [
        _t('address', 'Address', 'text', {'multiline': true}),
        _t('po', 'PO'),
      ]);
      expect(_get(r, 'address'), '12 Main Road, Kil Nagar');
    });

    test('a choice with no label is the one option that is a word', () {
      final g = _t('gender', 'Gender', 'list', {
        'options': [
          {'value': 'm', 'label': 'Male'},
          {'value': 'f', 'label': 'Female'},
        ],
      });
      expect(_get(_map(_bilingual(), [g]), 'gender'), 'm');
      expect(_get(_map('MALE and FEMALE', [g]), 'gender'), isNull);
    });

    test('a remembered position survives junk rows and a junk label', () {
      final pieces = piecesOf(_bilingual());
      final t = templateFrom(null, fingerprintOf(pieces), {
        'aadhaar': pieces.firstWhere(
          (p) =>
              p.kind == 'cell' &&
              RegExp(r'^\d{4} \d{4} \d{4}$').hasMatch(p.text),
        ),
        'dob': pieces.firstWhere(
          (p) => p.kind == 'after' && p.text.startsWith('03/04'),
        ),
      });
      final other = piecesOf(
        'junk row\nmore junk\n${_bilingual()}'.replaceFirst(
          'DOB:',
          'ms9mem/DOB:',
        ),
      );
      String at(String n) => other[locate(other, t.map[n]!)].text;
      expect(at('aadhaar'), '9876 5432 1098');
      expect(at('dob'), '03/04/1999');
      expect(jsonEncode(t.toJson()), isNot(contains('Asha')));
    });
  });

  group('junk beside a heading, and unreadable text', () {
    test('the first cell under a one-cell row is named by it', () {
      expect(
        piecesOf(
          'To\nAsha Rao  IT  99\nS/O Ravi,',
        ).firstWhere((x) => x.kind == 'cell' && x.text == 'Asha Rao').label,
        'To',
      );
    });

    test('garbled text is never proposed, but can be chosen', () {
      for (final bad in [
        '6QRuGML)',
        'S/Onandan/1MBazzarManr',
        '.的',
        '.的 S/Onandan/1MBazzarManr',
      ]) {
        expect(looksGarbled(bad), isTrue, reason: bad);
      }
      for (final ok in [
        'S/O Anandan, 9/9, Mel Bazzar Manjoor,',
        '12 Main Road, Kil Nagar',
        'Plot 12B, MG Road',
        'Tamil Nadu',
        '9886012345',
      ]) {
        expect(looksGarbled(ok), isFalse, reason: ok);
      }
      final r = _map('Address:  .的\n6QRuGML)\nName: Asha Rao', [
        _t('address', 'Address', 'text', {'multiline': true}),
        _t('name', 'Name'),
      ]);
      expect(_get(r, 'address'), isNull);
      expect(_get(r, 'name'), 'Asha Rao');
      expect(valueFor(_t('address', 'Address'), '6QRuGML)').value, '6QRuGML)');
    });
  });

  test('a mobile number is filled with its country code', () {
    expect(withCountry('+44 7911 123456', '7911123456'), '+447911123456');
    expect(withCountry('+1 650 253 0000', '6502530000'), '+16502530000');
    expect(withCountry('Mobile 98860 12345', '9886012345'), '+919886012345');
    expect(withCountry('919886012345', '919886012345'), '+919886012345');
    expect(withCountry('12345 678', '12345678'), '12345678');
    expect(withCountry('no number here', 'x'), 'x');
    expect(
      _get(_map('Mobile: +44 7911 123456', [_f('mobile', 'mobile')]), 'mobile'),
      '+447911123456',
    );
  });

  group('an address', () {
    final form = [
      _t('address', 'Address', 'text', {'multiline': true}),
      _t('po', 'PO'),
      _t('vtc', 'VTC'),
      _t('name', 'Name'),
    ];

    test('keeps all its rows, even naming another field mid row', () {
      final r = _map(
        'Address:\nS/O Anandan, 3/1, Mel Bazzar Manjoor,\n'
        'Kundah Palam Post, Kil Kundah, PO: Kundah\n'
        'Bridge, DIST: The Nilgiris,\nTamil Nadu - 643219',
        form,
      );
      expect(
        _get(r, 'address'),
        'S/O Anandan, 3/1, Mel Bazzar Manjoor,\n'
        'Kundah Palam Post, Kil Kundah, PO: Kundah\n'
        'Bridge, DIST: The Nilgiris,\nTamil Nadu - 643219',
      );
      expect(_get(r, 'po'), 'Kundah');
    });

    test('ends at the first row beginning with another label', () {
      final r = _map(
        'Address:\n12 Main Road,\nKil Nagar\nVTC: Kundah\nName: Asha Rao',
        form,
      );
      expect(_get(r, 'address'), '12 Main Road,\nKil Nagar');
      expect(_get(r, 'vtc'), 'Kundah');
      expect(_get(r, 'name'), 'Asha Rao');
    });

    test('on the label\'s own row, or one line under it', () {
      for (final text in [
        'Address: 12 Main Road, Kil Nagar',
        'Address:\n12 Main Road, Kil Nagar',
      ]) {
        expect(_get(_map(text, form), 'address'), '12 Main Road, Kil Nagar');
      }
    });
  });
}
