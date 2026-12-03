import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/models/models.dart';

/// The picture of a field's leading tile.
class FormFieldIcon {
  const FormFieldIcon(this.icon, this.tone);

  final IconData icon;
  final AppTone tone;
}

/// Words of a field's name or caption that pick its icon.
class FormFieldIconRule {
  const FormFieldIconRule(this.keywords, this.picture);

  /// Lower-case words or phrases. The last word of a keyword also matches a
  /// longer word that starts with it, from 4 letters ("branch" finds
  /// "branches").
  final List<String> keywords;
  final FormFieldIcon picture;
}

/// The one place that picks the icon of a form field. A form definition
/// carries no icons, so they are worked out here, in this order:
///
/// 1. the two kinds the system fills ([_madeByType]);
/// 2. [referenceRules] and [rankedRules]: the captions of the web Ticket form
///    design;
/// 3. the organisation list a `list` takes its choices from ([_listSources]);
/// 4. [keywordRules], read from the name and the caption;
/// 5. a drop down that reads a form, a data source or an API;
/// 6. the field type ([_byType], the web's own type catalogue,
///    `form-studio/src/core/fieldTypes.js`);
/// 7. [fallback].
///
/// To add an icon, add a rule to one of the tables; order is priority.
class FormFieldIcons {
  FormFieldIcons._();

  static const fallback = FormFieldIcon(Icons.short_text, AppTones.slate);

  /// The one tone of every read-only tile, whatever its icon's own.
  static const readOnlyTone = AppTones.indigo;

  static const _branch = FormFieldIcon(
    Icons.business_outlined,
    AppTones.indigo,
  );
  static const _department = FormFieldIcon(
    Icons.apartment_outlined,
    AppTones.violet,
  );
  static const _designation = FormFieldIcon(
    Icons.badge_outlined,
    AppTones.teal,
  );
  static const _person = FormFieldIcon(Icons.person_outline, AppTones.blue);
  static const _category = FormFieldIcon(
    Icons.category_outlined,
    AppTones.purple,
  );
  static const _subcategory = FormFieldIcon(
    Icons.folder_outlined,
    AppTones.indigo,
  );
  static const _affiliate = FormFieldIcon(
    Icons.handshake_outlined,
    AppTones.teal,
  );
  static const _role = FormFieldIcon(Icons.shield_outlined, AppTones.indigo);
  static const _database = FormFieldIcon(
    Icons.storage_outlined,
    AppTones.slate,
  );
  static const _search = FormFieldIcon(Icons.manage_search, AppTones.blue);
  static const _priority = FormFieldIcon(Icons.flag_outlined, AppTones.red);
  static const _status = FormFieldIcon(
    Icons.radio_button_checked,
    AppTones.blue,
  );
  static const _date = FormFieldIcon(
    Icons.calendar_today_outlined,
    AppTones.amber,
  );
  static const _time = FormFieldIcon(Icons.schedule, AppTones.amber);
  static const _email = FormFieldIcon(Icons.mail_outline, AppTones.blue);
  static const _phone = FormFieldIcon(
    Icons.smartphone_outlined,
    AppTones.green,
  );
  static const _link = FormFieldIcon(Icons.link, AppTones.blue);
  static const _place = FormFieldIcon(Icons.place_outlined, AppTones.red);
  static const _money = FormFieldIcon(Icons.payments_outlined, AppTones.green);
  static const _notes = FormFieldIcon(Icons.notes, AppTones.green);
  static const _code = FormFieldIcon(Icons.tag, AppTones.indigo);
  static const _generated = FormFieldIcon(
    Icons.auto_awesome_outlined,
    AppTones.violet,
  );
  static const _filled = FormFieldIcon(Icons.auto_fix_high, AppTones.violet);

  /// From the web Ticket form design: a building on Ticket Category, a folder
  /// on Subtype, a person on Assigned To, a dot on Priority.
  static const referenceRules = <FormFieldIconRule>[
    FormFieldIconRule(['ticket category'], _branch),
    FormFieldIconRule([
      'sub type',
      'subtype',
      'sub category',
      'subcategory',
      'ticket subcategory',
    ], _subcategory),
    FormFieldIconRule(['assigned to', 'assign to', 'assignee'], _person),
  ];

  /// A drop down named like this ranks its choices (a dot on each).
  static const rankedRules = <FormFieldIconRule>[
    FormFieldIconRule(['priority', 'severity', 'urgency'], _priority),
  ];

  static const keywordRules = <FormFieldIconRule>[
    FormFieldIconRule(['status'], _status),
    FormFieldIconRule(['category', 'type'], _category),
    FormFieldIconRule(['date', 'dob', 'birthday'], _date),
    FormFieldIconRule(['time'], _time),
    FormFieldIconRule(['email', 'e mail'], _email),
    FormFieldIconRule(['mobile', 'phone', 'whatsapp'], _phone),
    FormFieldIconRule(['url', 'website', 'link'], _link),
    FormFieldIconRule(['location', 'address'], _place),
    FormFieldIconRule(['branch'], _branch),
    FormFieldIconRule(['department'], _department),
    FormFieldIconRule(['designation'], _designation),
    FormFieldIconRule([
      'employee name',
      'person',
      'manager',
      'approver',
      'owner',
      'user',
    ], _person),
    FormFieldIconRule(['affiliate', 'vendor', 'supplier'], _affiliate),
    FormFieldIconRule(['role'], _role),
    FormFieldIconRule(['amount', 'price', 'cost', 'fee', 'salary'], _money),
    FormFieldIconRule(['note', 'remarks', 'description', 'comment'], _notes),
    FormFieldIconRule(['code', 'id', 'number', 'no'], _code),
  ];

  /// Kinds whose control says what they are: a caption never changes them.
  static const _fixedTypes = {
    'location',
    'file',
    'barcode',
    'payment',
    'slot',
    'toggle',
    'date',
    'time',
    'email',
    'url',
    'mobile',
  };

  static const _listSources = {
    'branches': _branch,
    'departments': _department,
    'designations': _designation,
    'users': _person,
    'people': _person,
    'categories': _category,
    'affiliates': _affiliate,
    'roles': _role,
  };

  static const _madeByType = {'autogenerate': _generated, 'fill': _filled};

  static const _byType = {
    'text': FormFieldIcon(Icons.title, AppTones.green),
    'wholenumber': FormFieldIcon(Icons.pin_outlined, AppTones.blue),
    'number': FormFieldIcon(Icons.calculate_outlined, AppTones.blue),
    'date': _date,
    'time': _time,
    'toggle': FormFieldIcon(Icons.toggle_on_outlined, AppTones.blue),
    'list': FormFieldIcon(Icons.filter_list, AppTones.green),
    'selection': _search,
    'mobile': _phone,
    'email': _email,
    'url': _link,
    'location': _place,
    'slot': FormFieldIcon(Icons.event_outlined, AppTones.blue),
    'payment': FormFieldIcon(Icons.credit_card_outlined, AppTones.green),
    'file': FormFieldIcon(Icons.attach_file, AppTones.blue),
    'barcode': FormFieldIcon(Icons.qr_code_2, AppTones.red),
  };

  static const _multiList = FormFieldIcon(Icons.checklist, AppTones.green);
  static const _longText = FormFieldIcon(Icons.notes, AppTones.green);

  static FormFieldIcon of(FormFieldDef f) {
    final made = _madeByType[f.type];
    if (made != null) return made;
    final words = _words('${_spaced(f.name)} ${f.caption}');
    final isFixed = _fixedTypes.contains(f.type);
    if (!isFixed) {
      final reference =
          _match(referenceRules, words) ?? (isRanked(f) ? _priority : null);
      if (reference != null) return reference;
      if (f.source.isNotEmpty) {
        return _listSources[f.source] ??
            (f.source.startsWith('isource:') ? _database : _search);
      }
      if (f.raw['peopleQuery'] is Map) return _person;
      final named = _match(keywordRules, words);
      if (named != null) return named;
      if (f.type == 'selection' || f.raw['source'] is Map) return _search;
    }
    if (f.type == 'list' && f.isMulti) return _multiList;
    if (f.type == 'text' && f.isMultiline) return _longText;
    return _byType[f.type] ?? fallback;
  }

  /// A drop down whose choices rank (priority, severity): each carries a
  /// coloured dot.
  static bool isRanked(FormFieldDef f) =>
      (f.type == 'list' || f.type == 'selection') &&
      _match(rankedRules, _words('${_spaced(f.name)} ${f.caption}')) != null;

  static const _redWords = [
    'high',
    'highest',
    'urgent',
    'critical',
    'blocker',
    'severe',
  ];
  static const _amberWords = ['medium', 'moderate'];
  static const _greenWords = ['low', 'lowest', 'minor'];

  /// The tone of an option's dot, read from its words.
  static AppTone dotTone(String option) {
    final words = _words(option);
    bool has(List<String> list) => words.any(list.contains);
    if (has(_redWords)) return AppTones.red;
    if (has(_amberWords)) return AppTones.amber;
    if (has(_greenWords)) return AppTones.green;
    return AppTones.slate;
  }

  /// "assignedTo" and "assigned_to" as "assigned To".
  static String _spaced(String name) => name.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m[1]} ${m[2]}',
  );

  static List<String> _words(String text) => [
    for (final w in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
      if (w.isNotEmpty) w,
  ];

  static bool _has(List<String> words, String keyword) {
    final k = _words(keyword);
    for (var i = 0; i + k.length <= words.length; i++) {
      var isHit = true;
      for (var j = 0; j < k.length && isHit; j++) {
        final w = words[i + j];
        isHit =
            w == k[j] ||
            j == k.length - 1 && k[j].length >= 4 && w.startsWith(k[j]);
      }
      if (isHit) return true;
    }
    return false;
  }

  static FormFieldIcon? _match(
    List<FormFieldIconRule> rules,
    List<String> words,
  ) {
    for (final rule in rules) {
      for (final keyword in rule.keywords) {
        if (_has(words, keyword)) return rule.picture;
      }
    }
    return null;
  }
}
