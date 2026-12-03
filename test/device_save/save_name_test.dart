import 'dart:convert';

import 'package:connectum/data/device_save/save_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names are made safe, the extension kept', () {
    const table = [
      ('report.pdf', 'report.pdf'),
      ('Quarterly report (final).XLSX', 'Quarterly report (final).XLSX'),
      ('../../etc/passwd', 'passwd'),
      (r'..\..\windows\evil.dll', 'evil.dll'),
      ('/absolute/path/photo.jpg', 'photo.jpg'),
      ('.hidden', 'hidden'),
      ('...a.txt', 'a.txt'),
      ('trailing. . ', 'trailing'),
      ('a<b>c:d"e|f?g*.png', 'a_b_c_d_e_f_g_.png'),
      ('line\nbreak\u0000.pdf', 'line_break_.pdf'),
      ('invoice\u202Egpj.exe', 'invoice_gpj.exe'),
      ('', 'file'),
      ('   ', 'file'),
      ('..', 'file'),
      ('photos/', 'file'),
      ('मेरी रिपोर्ट.pdf', 'मेरी रिपोर्ट.pdf'),
    ];
    for (final (raw, want) in table) {
      expect(SaveName.clean(raw), want, reason: jsonEncode(raw));
    }
  });

  test('a missing extension comes from the stored copy', () {
    expect(SaveName.clean('photo', fallbackExtension: 'jpg'), 'photo.jpg');
    expect(SaveName.clean('a.png', fallbackExtension: 'jpg'), 'a.png');
    expect(SaveName.clean('', fallbackExtension: 'pdf'), 'file.pdf');
    expect(SaveName.clean('x', fallbackExtension: '../x'), 'x');
  });

  test('long names are cut, in characters and in bytes', () {
    final long = SaveName.clean('${'a' * 400}.pdf');
    expect(long.length, SaveName.maxLength);
    expect(long, endsWith('.pdf'));
    final wide = SaveName.clean('${'📎' * 200}.docx');
    expect(utf8.encode(wide).length, lessThanOrEqualTo(SaveName.maxBytes));
    expect(wide, endsWith('.docx'));
    expect(() => utf8.encode(wide), returnsNormally);
  });

  test('a taken name gets a number, whatever its case', () {
    const table = [
      ('a.pdf', <String>[], 'a.pdf'),
      ('a.pdf', ['a.pdf'], 'a (1).pdf'),
      ('a.pdf', ['A.PDF', 'a (1).pdf'], 'a (2).pdf'),
      ('notes', ['notes'], 'notes (1)'),
      ('a.tar.gz', ['a.tar.gz'], 'a.tar (1).gz'),
    ];
    for (final (name, taken, want) in table) {
      expect(SaveName.unique(name, taken), want, reason: '$name $taken');
    }
    final long = SaveName.clean('${'b' * 200}.pdf');
    final next = SaveName.unique(long, [long]);
    expect(next.length, lessThanOrEqualTo(SaveName.maxLength));
    expect(next, endsWith(' (1).pdf'));
  });
}
