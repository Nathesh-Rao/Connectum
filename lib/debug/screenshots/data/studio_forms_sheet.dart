import 'package:get/get.dart';

import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/forms/forms.dart';
import 'studio_fakes.dart';

/// The forms sheet's real controller on nine sample forms, three used lately.
class StudioFormsSheet {
  StudioFormsSheet._();

  static const _forms = [
    ('punch_in', 'Punch In'),
    ('punch_out', 'Punch Out'),
    ('leave_request', 'Leave Request'),
    ('regularize_attendance', 'Regularize Attendance'),
    ('work_from_home', 'Work from Home'),
    ('ticket', 'Ticket'),
    ('expense_claim', 'Expense Claim'),
    ('travel_request', 'Travel Request'),
    ('visitor_pass', 'Visitor Pass'),
  ];

  static FormsPickerController controller() => FormsPickerController(
    options: _Options(),
    connectivity: StudioConnectivity(),
    shell: null,
  );
}

class _Options implements FormOptionsRepository {
  @override
  final options = <FormOption>[
    for (final (name, caption) in StudioFormsSheet._forms)
      FormOption(
        id: name,
        caption: caption,
        type: FormOption.formType,
        target: name,
        targetScope: 'admin',
        category: '',
        order: 0,
      ),
  ].obs;

  @override
  final categories = <String, FormCategory>{}.obs;

  @override
  final recents = <FormRecent>[
    for (final (name, caption) in [
      StudioFormsSheet._forms[0],
      StudioFormsSheet._forms[2],
      StudioFormsSheet._forms[5],
    ])
      FormRecent(name: name, scope: 'admin', caption: caption),
  ].obs;

  @override
  final isLoaded = true.obs;

  @override
  final hasError = false.obs;

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
