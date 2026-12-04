import 'package:connectum/data/models/models.dart';
import 'document_mapper.dart';
import 'ocr_options.dart';

/// What the open form says about its fields, and where it was opened.
class OcrFillContext {
  const OcrFillContext({
    required this.isVisible,
    required this.isOutOfReach,
    this.convId,
    this.isEdit = false,
    this.savedValues,
  });

  /// The form's own visibility: not hidden or status locked, and its own and
  /// its section's condition hold.
  final bool Function(FormFieldDef f) isVisible;

  /// The form's own "the person cannot type here": read only, a calculation
  /// nobody types over, an inherited value that is locked, an auto fill or a
  /// number the server makes.
  final bool Function(FormFieldDef f) isOutOfReach;

  final String? convId;
  final bool isEdit;
  final Map<String, dynamic>? savedValues;

  /// The person whose shared thread (`care-<username>`) the form was opened
  /// in.
  String? get person {
    final name = convId == null ? null : ChatThread.groupName(convId!);
    if (name == null || !name.startsWith('care-')) return null;
    return name.substring(5).toLowerCase();
  }

  /// Who a record is about, fixed by where the form was opened: a `subject`
  /// list offering the thread's person, or one already saved on a record.
  bool isFixedSubject(FormFieldDef f) {
    if (f.type != 'list' || f.raw['subject'] != true) return false;
    if (isEdit) return idText(savedValues?[f.name]).isNotEmpty;
    final about = person;
    return about != null && f.options.contains(about);
  }
}

/// The fields a document may fill: only those the person could type into.
/// Asked when the review is built and again when it is applied.
List<FormFieldDef> ocrFillableFields(
  FormDefinition def,
  OcrFillContext context,
) => [
  for (final f in def.fields)
    if (mappableTypes.contains(f.type) &&
        context.isVisible(f) &&
        !def.isGridSection(f.section) &&
        !context.isOutOfReach(f) &&
        !context.isFixedSubject(f))
      f,
];

/// The form id its mappings are kept under, as on the web: the definition's
/// own `name`, not the words it was asked for with.
String ocrFormName(FormDefinition? def, String asked) {
  final own = idText(def?.raw['name']);
  return own.isNotEmpty ? own : def?.name ?? asked;
}

/// A field as the automatic match reads it: exactly what the web gives its
/// mapper, the definition's own stored `options`. Only a list the definition
/// carries no choices for takes the loaded ones, shown words and all.
DocField automaticFieldOf(FormFieldDef f, [OcrOptions? options]) {
  final own = f.raw['options'];
  if (f.type == 'list' && (own is! List || own.isEmpty)) {
    return docFieldOf(f, options);
  }
  return {...f.raw, 'name': f.name, 'caption': f.caption, 'type': f.type};
}

/// A field as the person's own choice is read; [options] are the choices
/// loaded for a list, which then stand for the definition's own. The shown
/// words of a choice count too.
DocField docFieldOf(FormFieldDef f, [OcrOptions? options]) => {
  ...f.raw,
  'name': f.name,
  'caption': f.caption,
  'type': f.type,
  if (f.type == 'list') byLabels: true,
  if (f.type == 'list' && options != null) ...{
    'options': [for (final c in options.choices) c.value],
    'optionLabels': {for (final c in options.choices) c.value: c.label},
  },
};
