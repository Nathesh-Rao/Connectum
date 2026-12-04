/// Where a chosen piece of a scanned document sat, as numbers only: its kind,
/// the hash of its label (0 = none), its row and its cell.
class DocLocator {
  const DocLocator({
    required this.k,
    required this.l,
    required this.r,
    required this.c,
  });

  static const kinds = {'cell', 'after', 'row'};

  final String k;
  final int l;
  final int r;
  final int c;

  static DocLocator? fromJson(Object? json) {
    if (json is! Map) return null;
    final k = json['k'];
    final l = json['l'];
    final r = json['r'];
    final c = json['c'];
    if (k is! String || r is! num || c is! num) return null;
    return DocLocator(
      k: k,
      l: l is num ? l.toInt() : 0,
      r: r.toInt(),
      c: c.toInt(),
    );
  }

  Map<String, Object> toJson() => {'k': k, 'l': l, 'r': r, 'c': c};
}

/// A remembered mapping of one kind of document for one form, shared by the
/// organisation. It holds no text of any document.
class DocTemplate {
  const DocTemplate({required this.id, required this.fp, required this.map});

  final String id;
  final List<int> fp;
  final Map<String, DocLocator> map;

  static DocTemplate? fromJson(Object? json) {
    if (json is! Map) return null;
    final fp = json['fp'];
    final map = json['map'];
    if (fp is! List || map is! Map) return null;
    final id = json['id'];
    return DocTemplate(
      id: id is String || id is num ? '$id' : '',
      fp: [
        for (final n in fp)
          if (n is num) n.toInt(),
      ],
      map: {
        for (final e in map.entries)
          if (DocLocator.fromJson(e.value) case final DocLocator at)
            '${e.key}': at,
      },
    );
  }

  Map<String, Object> toJson() => {
    'id': id,
    'fp': fp,
    'map': {for (final e in map.entries) e.key: e.value.toJson()},
  };
}
