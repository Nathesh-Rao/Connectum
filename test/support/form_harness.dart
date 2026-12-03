import 'dart:convert';
import 'dart:io';

import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:connectum/data/models/form_definition.dart';
import 'package:connectum/data/models/form_option.dart';
import 'package:connectum/data/models/legacy_form.dart';
import 'package:connectum/data/repositories/form_options_repository.dart';
import 'package:connectum/data/repositories/options_loader.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/features/forms/form_controller.dart';
import 'package:connectum/features/forms/models/form_launch.dart';
import 'package:connectum/features/forms/models/form_places.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_socket.dart';

Map<String, dynamic> fixture(String name) =>
    (jsonDecode(File('test/fixtures/forms/$name.json').readAsStringSync())
            as Map)
        .cast<String, dynamic>();

class HarnessSubmissions extends Fake implements SubmissionRepository {
  HarnessSubmissions(this.def);

  final FormDefinition def;
  KeptAnswers? held;

  @override
  Future<FormDefinition?> definition(
    String name, {
    String scope = '',
    Duration? maxAge,
  }) async => def;

  @override
  Future<KeptAnswers?> kept(String key) async => held;

  @override
  Future<void> dropKept(String key) async => held = null;

  final discarded = <LegacyForm>[];

  @override
  Future<void> discardLegacy(LegacyForm item) async => discarded.add(item);
}

class HarnessOptions extends Fake implements FormOptionsRepository {
  final inheritAsked = <Map<String, dynamic>>[];
  Map<String, dynamic>? Function(Map<String, dynamic> values)? onInherit;

  @override
  Future<void> markUsed(String name, String scope, String caption) async {}

  @override
  Future<void> dropAfterSave() async {}

  @override
  Future<void> dropField(
    String form,
    String field, {
    String? org,
    String? user,
  }) async {}

  @override
  void onDropped(void Function(String? form, String? field) listener) {}

  @override
  void onBackOnline(void Function() listener) {}

  @override
  Future<Map<String, dynamic>?> inherit(
    String form,
    String scope,
    Map<String, dynamic> values,
  ) async {
    inheritAsked.add(values);
    return onInherit?.call(values);
  }

  @override
  Future<List<FormChoice>?> choicesFor(String source) async => const [];
}

/// A loader over nothing, for a controller that asks for no list.
OptionsLoader idleLoader() => OptionsLoader(HarnessOptions(), FakeStore());

FormDefinition formOf(Map<String, dynamic> raw) =>
    FormDefinition.fromMap('f', 'user', {'caption': 'F', ...raw});

/// A form controller that has loaded [def], driven by [logic].
Future<FormController> openForm(
  FormDefinition def,
  FormLogicService logic, {
  FormLaunch? launch,
  HarnessSubmissions? submissions,
  FormOptionsRepository? options,
  OptionsLoader? loader,
  FormPlaces places = const FormPlaces(),
}) async {
  final kept = options ?? HarnessOptions();
  final c = FormController(
    launch: launch ?? FormLaunch(name: 'f', scope: 'user', caption: 'F'),
    submissions: submissions ?? HarnessSubmissions(def),
    options: kept,
    loader: loader ?? OptionsLoader(kept, FakeStore()),
    store: FakeStore(),
    connectivity: FakeConnectivity(),
    logic: logic,
    files: FakeFiles(),
    places: places,
  )..onInit();
  for (var i = 0; i < 300 && c.viewState.value.name != 'content'; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(c.viewState.value.name, 'content');
  return c;
}

/// Past the debounce of the calculations, conditions and sources.
Future<void> settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));
