import 'dart:convert';

import 'ids.dart';

class FormFieldDef {
  const FormFieldDef({
    required this.name,
    required this.caption,
    required this.type,
    required this.section,
    this.raw = const {},
  });

  final String name;
  final String caption;
  final String type;
  final String section;

  /// The field exactly as the server sent it: the form screen reads its
  /// rules (required, options, min, max, condition...) from here.
  final Map<String, dynamic> raw;

  /// The kinds a fill keeps as its own (`FormFieldDef.kind`).
  static const fillableKinds = {
    'text',
    'email',
    'url',
    'mobile',
    'wholenumber',
    'number',
    'date',
    'time',
  };

  /// Auto Fill: `autoFill == true` (a form saved now, the field keeps its own
  /// kind) or `type == "fill"` (a form saved before). Read only, never asked
  /// for, never checked as a date or number; the copied value is text.
  static bool isAutoFillMap(Map raw) =>
      idText(raw['type']) == 'fill' || raw['autoFill'] == true;

  bool get isAutoFill => type == 'fill';

  /// The kind the person chose: an old `fill` has none saved and shows as
  /// text.
  String get kind {
    if (!isAutoFill) return type;
    final chosen = idText(raw['type']);
    return fillableKinds.contains(chosen) ? chosen : 'text';
  }

  bool get isRequired => raw['required'] == true && !isAutoFill;
  bool get isReadOnly => raw['readOnly'] == true;
  bool get isMulti => raw['multi'] == true;
  bool get isMultiline => raw['multiline'] == true || raw['rich'] == true;
  bool get isHidden => raw['hidden'] == true;
  bool get isStatusLocked => raw['statusLocked'] == true;

  /// Never on a screen: hidden, or a status the server keeps.
  bool get isNeverDrawn => isHidden || isStatusLocked;
  Object? get condition => raw['condition'];
  Object? get requiredWhen => raw['requiredWhen'];
  Object? get defaultValue => raw['default'];
  bool get hasCalc => raw['calc'] is Map;

  /// A calculation the person may type over; their value wins.
  bool get isCalcEditable =>
      hasCalc && (raw['calc'] as Map)['editable'] == true;

  /// `inherit {from, field, lock?}`: starts from the record chosen in a drop
  /// down of the form.
  Map? get inherit {
    final i = raw['inherit'];
    return i is Map &&
            idText(i['from']).isNotEmpty &&
            idText(i['field']).isNotEmpty
        ? i
        : null;
  }

  /// The digits after the point a number takes; null when the form sets none.
  int? get decimals {
    final v = raw['decimals'];
    final n = v is num ? v : (v is String ? num.tryParse(v.trim()) : null);
    return n != null && n >= 0 && n == n.truncate() ? n.toInt() : null;
  }

  /// The fixed choices of a list; empty when it takes them from a source.
  List<String> get options => [
    for (final o in (raw['options'] as List? ?? const []))
      if (idText(o).isNotEmpty) idText(o),
  ];

  /// `branches`, `users`, `isource:<name>`...; empty for a list of fixed
  /// choices.
  String get source => raw['source'] is String ? raw['source'] as String : '';

  /// The width the form sets, `length` (the server accepts a whole number, a
  /// whole float or a numeric text). For a text field it is characters; for a
  /// number it is digits. Null when the form sets none.
  int? get length {
    final v = raw['length'];
    final n = v is num ? v : (v is String ? num.tryParse(v.trim()) : null);
    return n != null && n >= 1 && n == n.truncate() ? n.toInt() : null;
  }

  num? get min => raw['min'] is num ? raw['min'] as num : null;
  num? get max => raw['max'] is num ? raw['max'] as num : null;
  String get minText => idText(raw['min']);
  String get maxText => idText(raw['max']);
}

class FormSectionDef {
  const FormSectionDef({
    required this.name,
    required this.caption,
    required this.isGrid,
    this.condition,
  });

  final String name;
  final String caption;
  final bool isGrid;
  final Object? condition;
}

/// What a form looks like, from `tstruct.get` / `tstruct.user.get` (full) or
/// from the `structures` map of `submissions.list` (captions only, no types
/// and no sections). Parsing never throws: anything unexpected is left out.
class FormDefinition {
  const FormDefinition({
    required this.name,
    required this.caption,
    required this.scope,
    required this.fields,
    required this.sections,
    required this.captions,
    required this.isFull,
    this.raw = const {},
    this.rev = '',
    this.fetchedTs = 0,
  });

  static const captionsOnlyMarker = 'captionsOnly';

  final String name;
  final String caption;

  /// `user` for a form a person made, `admin` for an admin-managed one.
  final String scope;
  final List<FormFieldDef> fields;
  final List<FormSectionDef> sections;
  final Map<String, String> captions;
  final bool isFull;
  final Map<String, dynamic> raw;

  /// The server's fingerprint of the saved form (`rev` of `tstruct.get`), and
  /// when this copy was fetched; empty / 0 when unknown.
  final String rev;
  final int fetchedTs;

  factory FormDefinition.parse(
    String name,
    String scope,
    String json, {
    String rev = '',
    int fetchedTs = 0,
  }) {
    try {
      final data = jsonDecode(json);
      if (data is Map) {
        return FormDefinition.fromMap(
          name,
          scope,
          data,
          rev: rev,
          fetchedTs: fetchedTs,
        );
      }
    } on FormatException {
      // Falls through to an empty definition.
    }
    return FormDefinition(
      name: name,
      caption: '',
      scope: scope,
      fields: const [],
      sections: const [],
      captions: const {},
      isFull: false,
    );
  }

  factory FormDefinition.fromMap(
    String name,
    String scope,
    Map data, {
    String rev = '',
    int fetchedTs = 0,
  }) {
    final rawFields = data['fields'];
    final fields = <FormFieldDef>[];
    final captions = <String, String>{};
    final named = nameSet(data['hiddenFields']);
    if (rawFields is List) {
      for (final f in rawFields) {
        if (f is! Map) continue;
        final n = idText(f['name']);
        if (n.isEmpty) continue;
        final c = idText(f['caption']);
        fields.add(
          FormFieldDef(
            name: n,
            caption: c.isEmpty ? n : c,
            type: FormFieldDef.isAutoFillMap(f) ? 'fill' : idText(f['type']),
            section: idText(f['section']),
            raw: {
              ...f.cast<String, dynamic>(),
              if (named.contains(n)) 'hidden': true,
            },
          ),
        );
        captions[n] = c.isEmpty ? n : c;
      }
    } else if (rawFields is Map) {
      rawFields.forEach((k, v) {
        final c = idText(v);
        if (c.isNotEmpty) captions[idText(k)] = c;
      });
    }
    final sections = <FormSectionDef>[];
    final rawSections = data['sections'];
    if (rawSections is List) {
      for (final s in rawSections) {
        if (s is! Map) continue;
        final n = idText(s['name']);
        if (n.isEmpty) continue;
        final c = idText(s['caption']);
        sections.add(
          FormSectionDef(
            name: n,
            caption: c.isEmpty ? n : c,
            isGrid: s['grid'] == true,
            condition: s['condition'],
          ),
        );
      }
    }
    return FormDefinition(
      name: name,
      caption: idText(data['caption']),
      scope: scope,
      fields: fields,
      sections: sections,
      captions: captions,
      isFull: data[captionsOnlyMarker] != true && fields.isNotEmpty,
      raw: data.cast<String, dynamic>(),
      rev: rev,
      fetchedTs: fetchedTs,
    );
  }

  /// A captions-only definition from a `structures` entry, in the shape that
  /// is stored. `creatorCanDelete`, `creatorCanEdit` and `owner` are kept only
  /// when the form turned the author's Delete or Edit off (the server leaves
  /// the default unsaid).
  static String captionsJson(Map structure) => jsonEncode({
    'caption': structure['caption'],
    'fields': structure['fields'],
    if (structure['hiddenFields'] is List)
      'hiddenFields': structure['hiddenFields'],
    if (structure['creatorCanDelete'] == false ||
        structure['creatorCanEdit'] == false) ...{
      if (structure['creatorCanDelete'] == false) 'creatorCanDelete': false,
      if (structure['creatorCanEdit'] == false) 'creatorCanEdit': false,
      'owner': structure['owner'],
    },
    captionsOnlyMarker: true,
  });

  /// The names of a `hiddenFields` list; anything else is none.
  static Set<String> nameSet(Object? raw) => {
    if (raw is List)
      for (final n in raw)
        if (idText(n).isNotEmpty) idText(n),
  };

  /// The values a status update and the last Send keep beside their fields.
  /// Hidden on the form, shown on a record's card, as on the web
  /// (`hiddenNamesOf`).
  static Set<String> keptNames(String statusField) => {
    if (statusField.isNotEmpty)
      for (final p in const ['comments', 'completion', 'files', 'hours'])
        '${statusField}_$p',
    for (final p in const ['to', 'reason', 'remarks', 'files']) 'send_$p',
  };

  /// What a record of this form never lists: hidden fields (the field's own
  /// `hidden`, or `hiddenFields`) but for [keptNames], and a locked status.
  Set<String> get recordHidden {
    var status = '';
    for (final f in fields) {
      if (f.type == 'list' && f.raw['status'] == true) {
        status = f.name;
        break;
      }
    }
    return {
      ...{
        ...nameSet(raw['hiddenFields']),
        for (final f in fields)
          if (f.isHidden) f.name,
      }.difference(keptNames(status)),
      for (final f in fields)
        if (f.isStatusLocked) f.name,
    };
  }

  /// False only when the form says so (`creatorCanDelete: false`); a missing
  /// field, or any other value, keeps the author's Delete.
  bool get creatorCanDelete => raw['creatorCanDelete'] != false;

  /// False only when the form says so (`creatorCanEdit: false`): the person
  /// who made a record can no longer edit it, the form's owner included.
  bool get creatorCanEdit => raw['creatorCanEdit'] != false;

  /// A form an administrator made in the admin builder has no owner.
  bool isOwner(String me) =>
      me.isNotEmpty && idText(raw['owner']).toLowerCase() == me.toLowerCase();

  /// May the person [me] be offered Delete on a record of theirs? The form's
  /// owner always may; the author only while the form allows it.
  bool mayDeleteOwn(String me) => creatorCanDelete || isOwner(me);

  /// May the person [me] be offered Edit on a record they made? Only while
  /// the form allows it, the owner held like any author.
  bool get mayEditOwn => creatorCanEdit;

  /// The sections in the order they are shown, with the fields that belong to
  /// none first (an empty section name).
  List<String> get sectionOrder => [
    if (fields.any((f) => f.section.isEmpty || sectionOf(f.section) == null))
      '',
    for (final s in sections) s.name,
  ];

  /// The fields shown in [section] ('' for the ones that belong to none).
  List<FormFieldDef> fieldsOf(String section) => [
    for (final f in fields)
      if (section.isEmpty
          ? (f.section.isEmpty || sectionOf(f.section) == null)
          : f.section == section)
        f,
  ];

  bool isGridSection(String section) =>
      sections.any((s) => s.name == section && s.isGrid);

  FormSectionDef? sectionOf(String name) {
    for (final s in sections) {
      if (s.name == name) return s;
    }
    return null;
  }

  FormFieldDef? fieldOf(String name) {
    for (final f in fields) {
      if (f.name == name) return f;
    }
    return null;
  }

  /// The columns of a grid section: the fields whose section is that name.
  List<FormFieldDef> columnsOf(String section) => [
    for (final f in fields)
      if (f.section == section) f,
  ];

  String? captionOf(String field) => captions[field];
}
