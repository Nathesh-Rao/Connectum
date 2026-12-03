import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:connectum/data/repositories/sv_file_repository.dart';
import 'package:connectum/data/smart_view/sv_file.dart';
import 'studio_art.dart';
import 'studio_clock.dart';

/// The files of the Smart View samples, made in code: a spreadsheet, a PDF, a
/// picture, a Word file, a slide deck, a zip and plain text. Nothing is read
/// from an asset or a network; [fetcher] writes these bytes where the real
/// downloader would.
class StudioFiles {
  StudioFiles._();

  static const xlsxId = 'b00000000000000000000001';
  static const pdfId = 'b00000000000000000000002';
  static const imageId = 'b00000000000000000000003';
  static const docxId = 'b00000000000000000000004';
  static const pptxId = 'b00000000000000000000005';
  static const zipId = 'b00000000000000000000006';
  static const textId = 'b00000000000000000000007';
  static const csvId = 'b00000000000000000000008';

  static SvFile _file(
    String id,
    String name,
    String mime,
    int size, {
    int daysAgo = 2,
  }) => SvFile(
    id: id,
    name: name,
    mime: mime,
    size: size,
    uploadedAt: StudioClock.at(14, 20, daysAgo: daysAgo),
  );

  static final files = <SvFile>[
    _file(
      xlsxId,
      'Q4 site budget.xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      18432,
    ),
    _file(
      pdfId,
      'Inspection report.pdf',
      'application/pdf',
      184320,
      daysAgo: 1,
    ),
    _file(imageId, 'Gate 2 delivery.png', 'image/png', 96256, daysAgo: 0),
    _file(
      docxId,
      'Method statement.docx',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      41984,
      daysAgo: 4,
    ),
    _file(
      pptxId,
      'Site kickoff.pptx',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      512000,
      daysAgo: 6,
    ),
    _file(zipId, 'Photos batch 14.zip', 'application/zip', 1843200, daysAgo: 3),
    _file(textId, 'Site log.txt', 'text/plain', 3072, daysAgo: 1),
    _file(csvId, 'Delivery schedule.csv', 'text/csv', 2048, daysAgo: 5),
  ];

  static SvFile byId(String id) => files.firstWhere((f) => f.id == id);

  /// The `files` map of a row for the field values [ids] (the shape
  /// `submissions.list` sends with `fileMeta:2`).
  static List<Map<String, dynamic>> infoOf(List<String> ids) => [
    for (final id in ids)
      {
        'id': id,
        'name': byId(id).name,
        'mime': byId(id).mime,
        'size': byId(id).size,
        'ext': SvFile.extensionOf(byId(id).name),
        'uploadedAt': byId(id).uploadedAt,
        'etag': etagOf(id),
      },
  ];

  /// A bare 64-hex ETag made of the id.
  static String etagOf(String id) => (id * 3).substring(0, 64);

  static Uint8List _zip(Map<String, String> entries) {
    final zip = Archive();
    entries.forEach((n, t) => zip.addFile(ArchiveFile.string(n, t)));
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }

  static const _ns =
      'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';

  static String _cell(String ref, Object value) => value is num
      ? '<c r="$ref"><v>$value</v></c>'
      : '<c r="$ref" t="inlineStr"><is><t>${const HtmlEscape(HtmlEscapeMode.element).convert('$value')}</t></is></c>';

  static String _sheet(List<List<Object>> rows) {
    final b = StringBuffer('<worksheet $_ns><sheetData>');
    for (var r = 0; r < rows.length; r++) {
      b.write('<row r="${r + 1}">');
      for (var c = 0; c < rows[r].length; c++) {
        b.write(_cell('${String.fromCharCode(65 + c)}${r + 1}', rows[r][c]));
      }
      b.write('</row>');
    }
    return (b..write('</sheetData></worksheet>')).toString();
  }

  static Uint8List _xlsx() {
    const lines = [
      ('Site setup', 42000, 41250),
      ('Scaffolding hire', 68500, 71200),
      ('Safety equipment', 18400, 17980),
      ('Temporary power', 12600, 12600),
      ('Skip hire and waste', 9800, 11340),
      ('Signage and fencing', 7200, 6890),
      ('Welfare cabin', 15800, 15800),
      ('Site security', 21000, 20150),
    ];
    return _zip({
      'xl/workbook.xml':
          '<workbook $_ns xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
          '<sheet name="Budget" sheetId="1" r:id="rId1"/>'
          '<sheet name="Summary" sheetId="2" r:id="rId2"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="x" Target="worksheets/sheet1.xml"/>'
          '<Relationship Id="rId2" Type="x" Target="worksheets/sheet2.xml"/></Relationships>',
      'xl/worksheets/sheet1.xml': _sheet([
        ['Item', 'Budget', 'Actual', 'Variance'],
        for (final l in lines) [l.$1, l.$2, l.$3, l.$3 - l.$2],
      ]),
      'xl/worksheets/sheet2.xml': _sheet([
        ['Measure', 'Value'],
        ['Total budget', lines.fold<int>(0, (s, l) => s + l.$2)],
        ['Total actual', lines.fold<int>(0, (s, l) => s + l.$3)],
        ['Lines over budget', lines.where((l) => l.$3 > l.$2).length],
      ]),
    });
  }

  /// A valid PDF with a title, a few lines and a table-like block.
  static Uint8List _pdf() {
    String page(int n) {
      final b = StringBuffer()
        ..write('BT /F2 24 Tf 56 730 Td (Site inspection report) Tj ET\n')
        ..write(
          'BT /F1 11 Tf 56 706 Td (Harbor Street depot - Block C - page $n of 2) Tj ET\n',
        )
        ..write('0.82 0.86 0.93 rg 56 640 500 36 re f 0 0 0 rg\n')
        ..write(
          'BT /F2 12 Tf 66 653 Td (Check) Tj 260 0 Td (Result) Tj 120 0 Td (Owner) Tj ET\n',
        );
      const rows = [
        ('Scaffold tags in date', 'Pass', 'S. Marin'),
        ('Edge protection fitted', 'Pass', 'S. Marin'),
        ('Fire exits clear', 'Follow up', 'O. Haddad'),
        ('First aid kit stocked', 'Pass', 'L. Brooks'),
        ('Waste segregated', 'Follow up', 'L. Brooks'),
        ('Lighting on stairs', 'Pass', 'S. Marin'),
      ];
      for (var i = 0; i < rows.length; i++) {
        final y = 620 - i * 30;
        b.write(
          'BT /F1 11 Tf 66 $y Td (${rows[i].$1}) Tj 260 0 Td (${rows[i].$2}) Tj 120 0 Td (${rows[i].$3}) Tj ET\n',
        );
        b.write('0.85 g 56 ${y - 8} 500 0.6 re f 0 g\n');
      }
      return b.toString();
    }

    final objs = <String>[
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Kids [5 0 R 7 0 R] /Count 2 >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>',
    ];
    for (var i = 1; i <= 2; i++) {
      final text = page(i);
      objs
        ..add(
          '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
          '/Contents ${5 + (i - 1) * 2 + 1} 0 R '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> >>',
        )
        ..add('<< /Length ${text.length} >>\nstream\n$text\nendstream');
    }
    final out = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    for (var i = 0; i < objs.length; i++) {
      offsets.add(out.length);
      out.write('${i + 1} 0 obj\n${objs[i]}\nendobj\n');
    }
    final xref = out.length;
    out.write('xref\n0 ${objs.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    out.write(
      'trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xref\n%%EOF',
    );
    return Uint8List.fromList(latin1.encode(out.toString()));
  }

  static Uint8List _docx() => _zip({
    '[Content_Types].xml': '<Types/>',
    'word/document.xml':
        '<w:document><w:body>'
        '<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Method statement: scaffold inspection</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>Every scaffold on the Harbor Street depot is inspected by a competent person before first use and every seven days after.</w:t></w:r></w:p>'
        '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>No one may use a scaffold without a green tag.</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Check base plates and ties</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Check edge protection and toe boards</w:t></w:r></w:p>'
        '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Record the result in the inspection form</w:t></w:r></w:p>'
        '</w:body></w:document>',
  });

  static Uint8List _pptx() => _zip({
    '[Content_Types].xml': '<Types/>',
    for (final (i, t) in [
      ('Site kickoff', 'Harbor Street depot, Block C'),
      ('Programme', 'Groundworks in December, frame in January'),
      ('Who does what', 'Site lead: Sofia Marin. Safety: Omar Haddad.'),
    ].indexed)
      'ppt/slides/slide${i + 1}.xml':
          '<p:sld><a:p><a:r><a:t>${t.$1}</a:t></a:r></a:p>'
          '<a:p><a:r><a:t>${t.$2}</a:t></a:r></a:p></p:sld>',
  });

  static Uint8List _zipFile() => _zip({
    'gate-2/delivery-001.jpg': 'x',
    'gate-2/delivery-002.jpg': 'x',
    'block-c/level-3-scaffold.jpg': 'x',
    'block-c/level-3-tag.jpg': 'x',
    'notes.txt': 'Photos taken 30 November.',
  });

  static Uint8List _text() => utf8.encode(
    [
      '2026-11-30 07:02  Gate opened, 4 operatives signed in',
      '2026-11-30 07:40  Pallets delivered to gate 2 (12)',
      '2026-11-30 09:15  Scaffold tag missing on Block C level 3',
      '2026-11-30 09:30  Area coned off, safety officer called',
      '2026-11-30 11:05  New tag fitted, area reopened',
      '2026-11-30 13:20  Skip collected',
      '2026-11-30 16:45  Gate closed, 0 injuries today',
    ].join('\n'),
  );

  static Uint8List _csv() => utf8.encode(
    [
      'Date,Supplier,Item,Quantity,Gate',
      '2026-12-02,Northgate Supply,Site tablets,12,2',
      '2026-12-03,Altus Safety,Harness sets,8,1',
      '2026-12-03,Pinewood Office,Pallet wrap,40,2',
      '2026-12-04,Harbor Concrete,Ready-mix 6 m3,3,3',
      '2026-12-07,Northgate Supply,Cable drums,5,2',
    ].join('\n'),
  );

  /// The bytes of [f]; a picture is painted when asked, so this is async.
  static Future<Uint8List> bytesOf(SvFile f) async {
    switch (f.id) {
      case xlsxId:
        return _xlsx();
      case pdfId:
        return _pdf();
      case imageId:
        return File(
          await StudioArt.file(3, width: 900, height: 600),
        ).readAsBytes();
      case docxId:
        return _docx();
      case pptxId:
        return _pptx();
      case zipId:
        return _zipFile();
      case csvId:
        return _csv();
      default:
        return _text();
    }
  }

  /// Writes the bytes where the real downloader would.
  static Future<SvFileReply> fetch(
    SvFile file,
    String targetPath,
    String? etag,
    void Function(double progress) onProgress,
    Object cancel,
  ) async {
    await File(targetPath).writeAsBytes(await bytesOf(file));
    onProgress(1);
    return SvFileReply(200, etag: etagOf(file.id));
  }
}
