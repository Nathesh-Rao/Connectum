import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/form_logic/form_logic_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// A database that keeps nothing.
class OptionsDb extends Fake implements AppDatabase {
  @override
  Future<int> insert(String sql, [List<Object?> args = const []]) async => 1;

  @override
  Future<int> update(String sql, [List<Object?> args = const []]) async => 1;

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> args = const [],
  ]) async => const [];
}

/// Every condition met; the calculations put [calcs] into the form.
class CalcLogic extends Fake implements FormLogicService {
  CalcLogic([this.calcs = const {}]);

  final Map<String, dynamic> calcs;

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
  }) async => FormLogicResult.ok({...values, ...calcs});

  @override
  Future<FormLogicResult<Map<String, bool>>> evalConditions(
    Map<String, dynamic> values,
    List<Map<String, dynamic>> items,
  ) async =>
      FormLogicResult.ok({for (final i in items) i['k'] as String: true});
}
