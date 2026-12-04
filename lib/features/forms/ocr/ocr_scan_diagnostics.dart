import '../../../data/models/ocr_template.dart';
import 'document_mapper.dart';

/// Debug and profile builds only: why this remembered mapping was chosen.
/// Counts, row and cell numbers, similarities, ids cut short and codes; never
/// a text, a value or a name. A field is `f<n>`, its place in the review.

/// Where the document came from and what was sent to be read.
class OcrScanInput {
  const OcrScanInput({
    required this.source,
    required this.bytes,
    required this.mime,
  });

  final String source;
  final int bytes;
  final String mime;
}

const _maxTemplates = 12;

String ocrShortId(String id) => id.length <= 6 ? id : id.substring(0, 6);

List<String> ocrScanLines({
  required OcrScanInput? input,
  required int rows,
  required List<DocPiece> pieces,
  required List<int> fingerprint,
  required List<DocTemplate> templates,
  required DocTemplate? chosen,
  required List<DocField> fields,
  required List<int> unfilled,
}) {
  String named(DocTemplate t) {
    final out = <String>[];
    for (final i in unfilled) {
      final at = t.map['${fields[i]['name']}'];
      if (at == null) continue;
      final found = locate(pieces, at);
      final code = found < 0
          ? 'gone'
          : valueFor(fields[i], pieces[found].text).error != null
          ? 'invalid'
          : fields[i]['type'] == 'text' && looksGarbled(pieces[found].text)
          ? 'unreadable'
          : 'ok';
      out.add('f${i + 1}:$code@${at.k}.r${at.r}.c${at.c}');
    }
    return out.isEmpty ? 'none' : out.join(',');
  }

  return [
    if (input != null)
      'scan source=${input.source} bytes=${input.bytes} mime=${input.mime}',
    'scan rows=$rows pieces=${pieces.where((p) => p.row != null).length} '
        'fp=${fingerprint.length}',
    'fields fillable=${fields.length} unfilled='
        '${unfilled.isEmpty ? 'none' : unfilled.map((i) => 'f${i + 1}').join(',')}',
    'templates=${templates.length}'
        '${chosen == null ? ' chosen=none' : ''}',
    for (var i = 0; i < templates.length && i < _maxTemplates; i++)
      '#${i + 1} id=${ocrShortId(templates[i].id)} '
          'sim=${similarity(templates[i].fp, fingerprint).toStringAsFixed(3)} '
          'fp=${templates[i].fp.length} map=${templates[i].map.length} '
          'names=${named(templates[i])}'
          '${identical(templates[i], chosen) ? ' CHOSEN' : ''}',
  ];
}

/// What applying the present choices would do to the mappings on the server.
String ocrSaveLine({
  required List<DocTemplate> templates,
  required DocTemplate? chosen,
  required List<int> fingerprint,
  required Map<String, DocPiece> filling,
}) {
  if (filling.isEmpty) return 'apply=nothing_filled';
  final next = templateFrom(chosen, fingerprint, filling);
  if (next.map.isEmpty) return 'apply=not_saved';
  // The server replaces by id, chosen or not.
  final old = templates.where((t) => t.id == next.id).firstOrNull;
  if (old == null) {
    return 'apply=new id=${ocrShortId(next.id)} map=${next.map.length}';
  }
  final kept = old.map.keys.where(next.map.containsKey).length;
  return 'apply=replace id=${ocrShortId(next.id)} map=${next.map.length} '
      'keeps=$kept forgets=${old.map.length - kept} '
      'adds=${next.map.length - kept}';
}
