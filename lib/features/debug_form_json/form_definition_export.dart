import 'dart:convert';

import 'package:connectum/data/models/models.dart';

/// A cached form definition as a `tstruct.get` reply that is safe to hand
/// over: the definition only. Secrets are dropped, people and organisation
/// lists are replaced by placeholders, and e-mail addresses and the query part
/// of web addresses are cut. No record value is ever read.
class FormDefinitionExport {
  FormDefinitionExport._();

  static const hiddenPerson = '<user>';
  static const hiddenEmail = '<email>';

  static final _secret = RegExp(
    r'token|secret|passw|authori[sz]ation|api_?key|cookie|headers|credential',
    caseSensitive: false,
  );
  static final _person = RegExp(
    r'^(owner|createdby|modifiedby|updatedby|user|username|email|mobile)$',
    caseSensitive: false,
  );
  static final _people = RegExp(
    r'(users|people|usernames|members|approvers)$',
    caseSensitive: false,
  );
  static final _email = RegExp(r'[^\s@"<>]+@[^\s@"<>]+\.[A-Za-z]{2,}');
  static final _query = RegExp(r'(https?://[^\s"?#]+)[?#][^\s"]*');

  static String json(FormDefinition def) =>
      const JsonEncoder.withIndent('  ').convert(reply(def));

  static Map<String, Object?> reply(FormDefinition def) => {
    'type': 'sd',
    'action': def.scope == 'user' ? 'tstruct.user.get' : 'tstruct.get',
    'ok': true,
    'data': {'tstruct': definition(def.raw), 'rev': def.rev},
  };

  static Map<String, Object?> definition(Map raw) {
    final out = _clean(raw) as Map<String, Object?>;
    final fields = out['fields'];
    if (fields is List) {
      out['fields'] = [for (final f in fields) f is Map ? _field(f) : f];
    }
    // Values never belong to a definition.
    out.remove('values');
    out.remove('submissions');
    return out;
  }

  /// A list that takes its choices from the organisation carries its names:
  /// each becomes "Option n" wherever it appears.
  static Map<String, Object?> _field(Map raw) {
    final field = raw.cast<String, Object?>();
    final isCarried =
        idText(field['source']).isNotEmpty || field['peopleQuery'] is Map;
    final options = field['options'];
    if (!isCarried || field['source'] is Map || options is! List) return field;
    final names = <String, String>{
      for (var i = 0; i < options.length; i++)
        idText(options[i]): 'Option ${i + 1}',
    };
    Map<String, Object?> keyed(Object? map, Object? Function(String n) value) {
      final out = <String, Object?>{};
      if (map is! Map) return out;
      for (final k in map.keys) {
        final name = names[idText(k)];
        if (name != null) out[name] = value(name);
      }
      return out;
    }

    return {
      ...field,
      'options': names.values.toList(),
      if (field['optionLabels'] != null)
        'optionLabels': keyed(field['optionLabels'], (n) => '$n label'),
      if (field['optionProps'] != null)
        'optionProps': keyed(field['optionProps'], (n) => '$n property'),
      if (field['optionData'] != null)
        'optionData': keyed(field['optionData'], (n) => <String, Object?>{}),
      if (field['default'] != null && names[idText(field['default'])] != null)
        'default': names[idText(field['default'])],
    };
  }

  static Object? _clean(Object? v) {
    if (v is Map) {
      final out = <String, Object?>{};
      v.forEach((k, value) {
        final key = idText(k);
        if (_secret.hasMatch(key)) return;
        if (_person.hasMatch(key) && value is String && value.isNotEmpty) {
          out[key] = hiddenPerson;
        } else if (_people.hasMatch(key) &&
            value is List &&
            value.every((e) => e is String)) {
          out[key] = [for (var i = 0; i < value.length; i++) hiddenPerson];
        } else {
          out[key] = _clean(value);
        }
      });
      return out;
    }
    if (v is List) return [for (final e in v) _clean(e)];
    if (v is String) {
      return v
          .replaceAll(_email, hiddenEmail)
          .replaceAllMapped(_query, (m) => m[1]!);
    }
    return v;
  }
}
