import 'ids.dart';

/// One entry of `options.list`: something the person may run from the forms
/// button. Only `data_input` options are forms; the others are listed but
/// unavailable on mobile.
class FormOption {
  const FormOption({
    required this.id,
    required this.caption,
    required this.type,
    required this.target,
    required this.targetScope,
    required this.category,
    required this.order,
  });

  static const formType = 'data_input';
  static const linkType = 'link';

  final String id;
  final String caption;
  final String type;
  final String target;

  /// `user` for a form a person made, `admin` for an admin-managed one.
  final String targetScope;
  final String category;
  final int order;

  bool get isForm => type == formType && target.isNotEmpty;

  /// An option an administrator pointed at a link (`target` is the link's id).
  bool get isLink => type == linkType && id.isNotEmpty;

  factory FormOption.fromMap(Map data) {
    final target = idText(data['target']);
    final caption = idText(data['caption']);
    return FormOption(
      id: idText(data['id']),
      caption: caption.isEmpty ? target : caption,
      type: idText(data['type']),
      target: target,
      targetScope: idText(data['targetScope']),
      category: idText(data['category']),
      order: intOf(data['order']),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'caption': caption,
    'type': type,
    'target': target,
    'targetScope': targetScope,
    'category': category,
    'order': order,
  };
}

/// The icon and wiring of a category, from `options.categories`.
class FormCategory {
  const FormCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.isExecutable,
  });

  final String id;
  final String label;
  final String icon;
  final bool isExecutable;

  factory FormCategory.fromMap(Map data) => FormCategory(
    id: idText(data['id']),
    label: idText(data['label']),
    icon: idText(data['icon']),
    isExecutable: data['executable'] != false,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'label': label,
    'icon': icon,
    'executable': isExecutable,
  };
}

/// A form used lately, kept per organisation and user.
class FormRecent {
  const FormRecent({
    required this.name,
    required this.scope,
    required this.caption,
  });

  final String name;
  final String scope;
  final String caption;
}

/// One choice of a list field: the stored value and the text shown. A choice
/// read from a source also carries the row it came from (its other columns).
class FormChoice {
  const FormChoice(this.value, this.label, {this.raw});

  final String value;
  final String label;
  final Map<String, dynamic>? raw;
}

/// What `form.options` answered for one field: the choices (with the rows
/// they came from), or that it is still waiting for the fields it depends on.
class FieldRows {
  const FieldRows({
    this.choices = const [],
    this.isWaiting = false,
    this.isTruncated = false,
    this.isStale = false,
  });

  final List<FormChoice> choices;
  final bool isWaiting;
  final bool isTruncated;

  /// A kept list shown because the server could not be asked.
  final bool isStale;

  FieldRows asStale() =>
      FieldRows(choices: choices, isTruncated: isTruncated, isStale: true);

  /// The choices of a reply: `options` says what is offered; `rows` gives the
  /// columns each came from (a query's rows carry `value`; a data source's or
  /// API's carry their own columns, the value in [valueColumn], else the
  /// first).
  factory FieldRows.fromReply(
    Map data, {
    String valueColumn = '',
    String labelColumn = '',
  }) {
    if (data['waiting'] == true) return const FieldRows(isWaiting: true);
    final listed = data['columns'];
    final columns = [
      if (listed is List)
        for (final c in listed) idText(c),
    ];
    final rows = <Map<String, dynamic>>[
      if (data['rows'] is List)
        for (final r in data['rows'] as List)
          if (r is Map)
            r.cast<String, dynamic>()
          else if (r is List)
            {
              for (var i = 0; i < columns.length && i < r.length; i++)
                columns[i]: r[i],
            },
    ];
    final valueKey = columns.contains(valueColumn)
        ? valueColumn
        : columns.isEmpty || columns.contains('value')
        ? 'value'
        : columns.first;
    final labelKey = columns.contains(labelColumn)
        ? labelColumn
        : columns.isEmpty || columns.contains('label')
        ? 'label'
        : columns.length > 1
        ? columns[1]
        : columns.first;
    final rowOf = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      rowOf.putIfAbsent(idText(r[valueKey]), () => r);
    }
    final byValue = <String, FormChoice>{};
    void add(String value, String label) {
      if (value.isEmpty || byValue.containsKey(value)) return;
      byValue[value] = FormChoice(
        value,
        label.isEmpty ? value : label,
        raw: rowOf[value],
      );
    }

    final options = data['options'];
    if (options is List) {
      for (final o in options) {
        add(
          o is Map ? idText(o['value']) : idText(o),
          o is Map ? idText(o['label']) : '',
        );
      }
    }
    if (byValue.isEmpty) {
      for (final r in rows) {
        add(idText(r[valueKey]), idText(r[labelKey]));
      }
    }
    return FieldRows(
      choices: byValue.values.toList(),
      isTruncated: data['truncated'] == true,
    );
  }
}
