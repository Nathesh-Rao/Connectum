// Bug 10 (d): after a save from the detail page, what may be done next follows
// the saved record at once.
import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/submission_repository.dart';
import 'package:connectum/features/submission_detail/submission_detail_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../support/fake_socket.dart';

class _Submissions extends Fake implements SubmissionRepository {
  String status = 'returned';

  @override
  final isLoaded = true.obs;

  @override
  final definitions = <String, FormDefinition>{}.obs;

  @override
  bool hasFullDefinition(String name) => true;

  @override
  FormSubmission? submissionById(String id) => FormSubmission(
    submissionId: id,
    tstruct: 'f',
    byUser: 'me',
    ts: 0,
    valuesJson: '{"week":"48"}',
    syncState: 'synced',
    status: status,
    canEdit: true,
  );

  @override
  Future<FormCardData?> cardFor(
    String id, {
    String? convId,
    String? msgId,
  }) async => FormCardData.fromSubmission(submissionById(id)!);
}

void main() {
  testWidgets('a record resubmitted for approval is locked on return', (
    tester,
  ) async {
    final repo = _Submissions();
    final c = SubmissionDetailController(
      submissionId: '7',
      submissions: repo,
      store: FakeStore(),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: const SizedBox(),
        getPages: [GetPage(name: AppRoutes.form, page: () => const SizedBox())],
      ),
    );
    await c.load();
    expect(c.canEdit, isTrue);
    final editing = c.edit();
    await tester.pumpAndSettle();
    repo.status = 'pending';
    Get.back<void>();
    await tester.pumpAndSettle();
    await editing;
    expect(c.card.value!.status, 'pending');
    expect(c.canEdit, isFalse);
  });
}
