import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_field_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FormFieldDef _field(Map<String, dynamic> raw) =>
    FormDefinition.fromMap('f', 'user', {
      'fields': [
        {'name': 'x', 'caption': 'Thing', ...raw},
      ],
    }).fields.single;

void main() {
  // field definition, icon, tone
  final table = <(Map<String, dynamic>, IconData, AppTone)>[
    // made by the system: before anything its caption says
    (
      {'type': 'autogenerate', 'caption': 'Doc date'},
      Icons.auto_awesome_outlined,
      AppTones.violet,
    ),
    (
      {'type': 'fill', 'caption': 'Branch'},
      Icons.auto_fix_high,
      AppTones.violet,
    ),
    ({'type': 'text', 'autoFill': true}, Icons.auto_fix_high, AppTones.violet),
    // the web Ticket form
    (
      {'type': 'selection', 'caption': 'Ticket Category', 'source': {}},
      Icons.business_outlined,
      AppTones.indigo,
    ),
    (
      {'type': 'selection', 'caption': 'Ticket Subtype', 'source': {}},
      Icons.folder_outlined,
      AppTones.indigo,
    ),
    (
      {'type': 'list', 'name': 'subCategory', 'caption': ''},
      Icons.folder_outlined,
      AppTones.indigo,
    ),
    (
      {'type': 'list', 'caption': 'Assigned To', 'source': 'users'},
      Icons.person_outline,
      AppTones.blue,
    ),
    (
      {'type': 'list', 'caption': 'Priority'},
      Icons.flag_outlined,
      AppTones.red,
    ),
    // organisation lists
    (
      {'type': 'list', 'source': 'branches'},
      Icons.business_outlined,
      AppTones.indigo,
    ),
    (
      {'type': 'list', 'source': 'departments'},
      Icons.apartment_outlined,
      AppTones.violet,
    ),
    (
      {'type': 'list', 'source': 'designations'},
      Icons.badge_outlined,
      AppTones.teal,
    ),
    ({'type': 'list', 'source': 'users'}, Icons.person_outline, AppTones.blue),
    ({'type': 'list', 'source': 'people'}, Icons.person_outline, AppTones.blue),
    (
      {'type': 'list', 'source': 'categories'},
      Icons.category_outlined,
      AppTones.purple,
    ),
    (
      {'type': 'list', 'source': 'affiliates'},
      Icons.handshake_outlined,
      AppTones.teal,
    ),
    (
      {'type': 'list', 'source': 'roles'},
      Icons.shield_outlined,
      AppTones.indigo,
    ),
    (
      {'type': 'list', 'source': 'isource:assets'},
      Icons.storage_outlined,
      AppTones.slate,
    ),
    // the source wins over the caption
    (
      {'type': 'list', 'caption': 'Visit date', 'source': 'branches'},
      Icons.business_outlined,
      AppTones.indigo,
    ),
    // captions and names
    (
      {'type': 'list', 'caption': 'Status'},
      Icons.radio_button_checked,
      AppTones.blue,
    ),
    (
      {'type': 'list', 'caption': 'Leave type'},
      Icons.category_outlined,
      AppTones.purple,
    ),
    ({'type': 'text', 'caption': 'Employee Code'}, Icons.tag, AppTones.indigo),
    (
      {'type': 'text', 'caption': 'Employee Name'},
      Icons.person_outline,
      AppTones.blue,
    ),
    (
      {'type': 'text', 'name': 'emailAddress', 'caption': ''},
      Icons.mail_outline,
      AppTones.blue,
    ),
    ({'type': 'text', 'caption': 'Note'}, Icons.notes, AppTones.green),
    (
      {'type': 'number', 'caption': 'Total amount'},
      Icons.payments_outlined,
      AppTones.green,
    ),
    // a priority word on a typed field is not a ranked list
    (
      {'type': 'text', 'caption': 'Reason for urgency'},
      Icons.title,
      AppTones.green,
    ),
    // a control with its own meaning keeps its icon whatever it is called
    (
      {'type': 'date', 'caption': 'Ticket Category'},
      Icons.calendar_today_outlined,
      AppTones.amber,
    ),
    (
      {'type': 'location', 'caption': 'Branch'},
      Icons.place_outlined,
      AppTones.red,
    ),
    // selections that read a form or an API
    (
      {
        'type': 'selection',
        'source': {'type': 'query'},
      },
      Icons.manage_search,
      AppTones.blue,
    ),
    (
      {
        'type': 'selection',
        'source': {'type': 'api'},
      },
      Icons.manage_search,
      AppTones.blue,
    ),
    // by type
    ({'type': 'text'}, Icons.title, AppTones.green),
    ({'type': 'text', 'multiline': true}, Icons.notes, AppTones.green),
    ({'type': 'wholenumber'}, Icons.pin_outlined, AppTones.blue),
    ({'type': 'number'}, Icons.calculate_outlined, AppTones.blue),
    ({'type': 'date'}, Icons.calendar_today_outlined, AppTones.amber),
    ({'type': 'time'}, Icons.schedule, AppTones.amber),
    ({'type': 'toggle'}, Icons.toggle_on_outlined, AppTones.blue),
    ({'type': 'list'}, Icons.filter_list, AppTones.green),
    ({'type': 'list', 'multi': true}, Icons.checklist, AppTones.green),
    ({'type': 'selection'}, Icons.manage_search, AppTones.blue),
    ({'type': 'email'}, Icons.mail_outline, AppTones.blue),
    ({'type': 'url'}, Icons.link, AppTones.blue),
    ({'type': 'mobile'}, Icons.smartphone_outlined, AppTones.green),
    ({'type': 'location'}, Icons.place_outlined, AppTones.red),
    ({'type': 'file'}, Icons.attach_file, AppTones.blue),
    ({'type': 'barcode'}, Icons.qr_code_2, AppTones.red),
    ({'type': 'payment'}, Icons.credit_card_outlined, AppTones.green),
    ({'type': 'slot'}, Icons.event_outlined, AppTones.blue),
    // unknown
    ({'type': 'hologram'}, Icons.short_text, AppTones.slate),
    ({'type': ''}, Icons.short_text, AppTones.slate),
  ];

  test('the registry, field by field', () {
    for (final (raw, icon, tone) in table) {
      final got = FormFieldIcons.of(_field(raw));
      expect(got.icon, icon, reason: '$raw');
      expect(got.tone, tone, reason: '$raw');
    }
  });

  test('only drop downs named like a priority rank their choices', () {
    for (final caption in ['Priority', 'Severity', 'Urgency level']) {
      expect(
        FormFieldIcons.isRanked(_field({'type': 'list', 'caption': caption})),
        isTrue,
        reason: caption,
      );
    }
    expect(
      FormFieldIcons.isRanked(_field({'type': 'text', 'caption': 'Priority'})),
      isFalse,
    );
    expect(FormFieldIcons.isRanked(_field({'type': 'list'})), isFalse);
  });

  test('the dot of an option is read from its words', () {
    for (final (option, tone) in [
      ('High', AppTones.red),
      ('URGENT', AppTones.red),
      ('P1 - Critical', AppTones.red),
      ('Medium', AppTones.amber),
      ('Low', AppTones.green),
      ('Normal', AppTones.slate),
      ('Below target', AppTones.slate),
      ('', AppTones.slate),
    ]) {
      expect(FormFieldIcons.dotTone(option), tone, reason: option);
    }
  });
}
