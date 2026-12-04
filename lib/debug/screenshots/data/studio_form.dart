import 'dart:convert';

import 'package:get/get.dart';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/ocr/ocr_documents.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/features/forms/forms.dart';
import 'studio_all_fields.dart';
import 'studio_fakes.dart';
import 'studio_places.dart';

/// The all-types sample form on the real form controller, with everything it
/// asks answered from memory.
class StudioForm {
  StudioForm._();

  static FormDefinition definition() {
    final data = (jsonDecode(studioAllFieldsReply) as Map)['data'] as Map;
    return FormDefinition.fromMap(
      'all_field_types',
      'admin',
      data['tstruct'] as Map,
      rev: idText(data['rev']),
    );
  }

  static FormLaunch launch() => FormLaunch(
    name: 'all_field_types',
    scope: 'admin',
    caption: 'All field types',
  );

  static FormController controller(
    FormLaunch launch, {
    FormDefinition? def,
    OcrRepository? ocrRepository,
    OcrDocuments? ocrDocuments,
  }) {
    final store = StudioStore();
    final options = _Options();
    return FormController(
      launch: launch,
      submissions: _Submissions(def ?? definition()),
      options: options,
      loader: OptionsLoader(options, store),
      store: store,
      connectivity: StudioConnectivity(),
      logic: _Logic(),
      files: _Files(),
      places: StudioPlaces.make(),
      ocrRepository: ocrRepository,
      ocrDocuments: ocrDocuments,
    );
  }

  /// Some answers, so the scene shows filled boxes next to empty ones.
  static void fill(FormController c) {
    void put(String name, Object? value) {
      final input = c.fields[name];
      if (input == null) return;
      input.apply(value);
      c.setValue(input, value);
    }

    put('title', 'New laptop for the design desk');
    put('quantity', '2');
    put('rate', '450.50');
    put('priority', 'High');
    put('tags', ['Hardware', 'Training']);
    put('ticketCategory', 'Employee');
    put('assignedTo', 'sample.asha');
    final site = c.fields['site'];
    if (site != null) c.setPlace(site, StudioPlaces.place);
  }
}

class _Submissions implements SubmissionRepository {
  /// Nothing of a sample form is sent.
  @override
  Future<SubmitOutcome> send(FormSave save) async => const SubmitOutcome(
    SubmitStatus.refused,
    message: 'A sample form: nothing is sent.',
  );

  _Submissions(this.def);

  final FormDefinition def;

  @override
  Future<FormDefinition?> definition(
    String name, {
    String scope = '',
    Duration? maxAge,
  }) async => def;

  @override
  Future<KeptAnswers?> kept(String key) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Options implements FormOptionsRepository {
  @override
  void onDropped(void Function(String? form, String? field) listener) {}

  @override
  void onBackOnline(void Function() listener) {}

  @override
  Future<void> markUsed(String name, String scope, String caption) async {}

  @override
  Future<List<FormChoice>?> choicesFor(String source) async => const [];

  @override
  Future<FieldRows> fieldRows({
    required String form,
    required String scope,
    required String field,
    required Map<String, dynamic> values,
    int limit = 500,
    int offset = 0,
    String search = '',
    String rev = '',
    String valueColumn = '',
    String labelColumn = '',
  }) async => const FieldRows(
    choices: [
      FormChoice('Sample Customer', 'Sample Customer'),
      FormChoice('Second Customer', 'Second Customer'),
    ],
  );

  @override
  Future<Map<String, dynamic>?> inherit(
    String form,
    String scope,
    Map<String, dynamic> values,
  ) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every condition met, calculations left as they are.
class _Logic implements FormLogicService {
  @override
  final personVersion = 0.obs;

  @override
  Future<void> ensurePerson() async {}

  @override
  Future<FormLogicResult<void>> setDateFormat(String format) async =>
      const FormLogicResult.ok(null);

  @override
  Future<FormLogicResult<Map<String, dynamic>>> applyFormCalcs(
    List<Map<String, dynamic>> fields,
    List<Map<String, dynamic>> grids,
    Map<String, dynamic> values, {
    Map<String, dynamic>? put,
  }) async => FormLogicResult.ok({...values, 'total': '901'});

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async => FormLogicResult.ok({for (final i in items) idText(i['k']): true});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Files implements FormFileRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
