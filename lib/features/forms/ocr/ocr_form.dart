import 'package:connectum/data/models/models.dart';
import 'ocr_options.dart';

/// What a scan needs of the open form.
class OcrForm {
  const OcrForm({
    required this.name,
    required this.fillable,
    required this.valueOf,
    required this.show,
    required this.apply,
    required this.remember,
    this.optionsOf,
  });

  /// The choices of a list field, loaded the way the form loads them; null
  /// uses what the definition carries.
  final Future<OcrOptions> Function(FormFieldDef f)? optionsOf;

  /// The form's name: what its mappings are kept under.
  final String Function() name;

  /// The fields a document may fill now.
  final Future<List<FormFieldDef>> Function() fillable;
  final Object? Function(String field) valueOf;

  /// A value of a field in words.
  final String Function(FormFieldDef f, Object value) show;

  /// Puts the values in as if the person had entered them.
  final void Function(Map<String, Object> values) apply;

  /// Saves the mapping, silently.
  final void Function(String scope, DocTemplate template) remember;
}
