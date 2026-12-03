import 'dart:async';
import 'dart:io';

import 'package:connectum/core/selection/selection_rules.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/device_save/device_save_service.dart';
import 'package:connectum/features/conversation/widgets/attachment_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/save_fakes.dart';

void main() {
  final file = File('/nowhere/0abc.pdf');
  late FakeSaveGateway gateway;
  late DeviceSaveService service;

  setUp(() {
    gateway = FakeSaveGateway();
    service = DeviceSaveService(isOnline: () => true, gateway: gateway);
  });

  Widget host(Widget child) => MaterialApp(
    home: AppNoticeHost(
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('icon only, named, 40 dp seen in a 44 dp target', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(AppSaveButton(service: service, source: saveSource(file))),
    );
    expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Save to device'), findsOneWidget);
    expect(find.byTooltip('Save to device'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppCircleIconButton)),
      const Size.square(AppSpacing.minTapTarget),
    );
    await tester.tap(find.byType(AppSaveButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saved to Downloads/Connectum'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(gateway.hasOpened, isTrue);
    await tester.pump(const Duration(seconds: 10));
    handle.dispose();
  });

  testWidgets('while fetching: progress, and a tap cancels', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        AppSaveButton(
          service: service,
          source: saveSource(file, isLocal: false, gate: Completer<void>()),
        ),
      ),
    );
    await tester.tap(find.byType(AppSaveButton));
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel('Cancel saving'), findsOneWidget);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      0.5,
    );
    await tester.tap(find.byType(AppCircleIconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Save to device'), findsOneWidget);
    expect(gateway.calls, isEmpty);
    handle.dispose();
  });

  testWidgets('refused: a message and a Settings icon button', (tester) async {
    final handle = tester.ensureSemantics();
    gateway.isAllowed = false;
    await tester.pumpWidget(
      host(AppSaveButton(service: service, source: saveSource(file))),
    );
    await tester.tap(find.byType(AppSaveButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining('Allow Connectum to save files'),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    expect(gateway.hasOpenedSettings, isTrue);
    await tester.pump(const Duration(seconds: 10));
    handle.dispose();
  });

  testWidgets("a failure offers Retry", (tester) async {
    gateway.failure = const FileSystemException('full');
    await tester.pumpWidget(
      host(AppSaveButton(service: service, source: saveSource(file))),
    );
    await tester.tap(find.byType(AppSaveButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Couldn't save the file"), findsOneWidget);
    gateway.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saved to Downloads/Connectum'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the picture viewer carries the button beside Close', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AttachmentViewer(
          provider: const AssetImage('assets/images/connectum_logo_blue.png'),
          action: AppSaveButton(service: service, source: saveSource(file)),
        ),
      ),
    );
    expect(find.byType(AppSaveButton), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  test('a message with a file offers Save to device in its menu', () {
    const one = SelectionTarget(id: '1', canSave: true, canCopy: true);
    expect(SelectionRules.available([one]), [
      SelectionAction.save,
      SelectionAction.copy,
    ]);
    expect(
      SelectionRules.split(SelectionRules.available([one]), 400).overflow,
      contains(SelectionAction.save),
    );
    // Not for several messages: there is no "Save all".
    expect(
      SelectionRules.available([one, one]),
      isNot(contains(SelectionAction.save)),
    );
  });
}
