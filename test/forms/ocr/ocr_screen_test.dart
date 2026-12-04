// "Fill from a document" on the real form screen: the card, the sources, the
// review and what applying and cancelling do. Reading is answered from memory.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/ocr/ocr_documents.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/debug/screenshots/data/studio_ocr.dart';
import 'package:connectum/features/forms/forms.dart';
import 'package:connectum/features/forms/ocr/document_mapper.dart';
import 'package:connectum/features/forms/ocr/widgets/ocr_piece_chooser.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Repository extends SampleOcrRepository {
  _Repository() : super(delay: const Duration(seconds: 1));

  final saves = <DocTemplate>[];

  @override
  Future<bool> save(String tstruct, DocTemplate template) {
    saves.add(template);
    return super.save(tstruct, template);
  }
}

class _Denied extends SampleOcrDocuments {
  @override
  Future<OcrDocument?> pick(OcrSource source) async =>
      throw const OcrPickException(OcrPickProblem.cameraDenied);
}

Widget _app(Widget child, {double textScale = 1, TextDirection? direction}) =>
    GetMaterialApp(
      theme: AppTheme.light,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: direction ?? TextDirection.ltr,
          child: app!,
        ),
      ),
      home: Material(child: child),
    );

Future<void> _wait(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _phone(WidgetTester tester, [Size size = const Size(390, 844)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<FormController> _form(
  WidgetTester tester,
  _Repository repository, {
  double textScale = 1,
  TextDirection? direction,
}) async {
  final launch = StudioOcr.launch();
  final c = StudioOcr.controller(launch, repository: repository);
  Get.put(c, tag: launch.tag);
  addTearDown(Get.reset);
  await tester.pumpWidget(
    _app(
      FormView(launch: launch),
      textScale: textScale,
      direction: direction,
    ),
  );
  await _wait(tester);
  return c;
}

Future<void> _scan(WidgetTester tester) async {
  await tester.tap(find.text(OcrTexts.title).first);
  await _wait(tester);
  await tester.tap(find.text(OcrTexts.takePhoto));
  await _wait(tester, 2000);
}

final _verify = find.widgetWithText(AppButton, OcrTexts.verify);

/// The review's row of a field, by the field's name.
Finder _row(String name) => find.descendant(
  of: find.byType(OcrReviewSheet),
  matching: find.byKey(ValueKey(name)),
);

Finder _chooser(String name) =>
    find.descendant(of: _row(name), matching: find.byType(FormFieldShell));

void main() {
  testWidgets('the card shows only while reading is on and online', (
    tester,
  ) async {
    _phone(tester);
    final repository = _Repository();
    final c = await _form(tester, repository);
    expect(find.text(OcrTexts.title), findsOneWidget);
    expect(find.text(OcrTexts.hint), findsOneWidget);
    repository.isAvailable.value = false;
    await tester.pump();
    expect(find.text(OcrTexts.title), findsNothing);
    repository.isAvailable.value = true;
    c.connectivity.state.value = AppConnectivity.offline;
    await tester.pump();
    expect(find.text(OcrTexts.title), findsNothing);
  });

  testWidgets('three sources; reading can be cancelled and runs once', (
    tester,
  ) async {
    _phone(tester);
    final c = await _form(tester, _Repository());
    await tester.tap(find.text(OcrTexts.title));
    await _wait(tester);
    for (final label in [
      OcrTexts.takePhoto,
      OcrTexts.fromGallery,
      OcrTexts.chooseFile,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text(OcrTexts.chooseFile));
    await _wait(tester, 400);
    expect(find.text(OcrTexts.reading), findsOneWidget);
    expect(await c.ocr!.scan(OcrSource.file), isNull);
    await tester.tap(find.byTooltip(OcrTexts.cancelReading));
    await _wait(tester, 2000);
    expect(find.text(OcrTexts.reading), findsNothing);
    expect(find.text(OcrTexts.reviewTitle), findsNothing);
    expect(find.text(OcrTexts.title), findsOneWidget);
  });

  testWidgets('a refused permission offers the settings', (tester) async {
    _phone(tester);
    final launch = StudioOcr.launch();
    final c = StudioOcr.controller(launch, repository: _Repository());
    final denied = OcrFillController(
      repository: c.ocr!.repository,
      documents: _Denied(),
      connectivity: c.connectivity,
      form: c.ocr!.form,
    );
    await tester.pumpWidget(_app(OcrEntryCard(ocr: denied)));
    await _scan(tester);
    expect(find.text(OcrTexts.ofPick(OcrPickProblem.cameraDenied)), findsOne);
    expect(find.byTooltip(OcrTexts.openSettings), findsOneWidget);
    c.onClose();
  });

  testWidgets('automatic review, apply once, then remembered', (tester) async {
    _phone(tester, const Size(390, 1400));
    final repository = _Repository();
    final c = await _form(tester, repository);
    await _scan(tester);
    expect(find.text(OcrTexts.reviewTitle), findsOneWidget);
    expect(find.text(OcrTexts.automatic), findsOneWidget);
    expect(find.text(OcrTexts.replaces('9000000000')), findsOneWidget);
    expect(find.text(OcrTexts.others(1)), findsOneWidget);
    expect(_row('name'), findsOneWidget);
    expect(_row('code'), findsNothing);
    expect(_row('team'), findsNothing);
    await tester.tap(find.text(OcrTexts.others(1)));
    await tester.pump();
    expect(_row('team'), findsOneWidget);
    expect(_row('code'), findsNothing);
    await tester.tap(_verify);
    await _wait(tester);
    expect(find.text(OcrTexts.reviewTitle), findsNothing);
    expect(c.fields['name']!.value.value, 'Asha Rao');
    expect(c.fields['dob']!.value.value, '1990-07-04');
    expect(c.fields['phone']!.text.text, '+919886012345');
    expect(c.fields['code']!.value.value, isNull);
    expect(repository.saves, hasLength(1));
    expect(repository.saves.single.map.keys, [
      'name',
      'dob',
      'phone',
      'email',
      'address',
    ]);
    await _scan(tester);
    expect(find.text(OcrTexts.remembered), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, OcrTexts.cancel));
    await _wait(tester);
  });

  testWidgets('cancel writes nothing and saves nothing', (tester) async {
    _phone(tester, const Size(390, 1400));
    final repository = _Repository();
    final c = await _form(tester, repository);
    await _scan(tester);
    await tester.tap(find.widgetWithText(AppButton, OcrTexts.cancel));
    await _wait(tester);
    expect(find.text(OcrTexts.reviewTitle), findsNothing);
    expect(c.fields['name']!.value.value, isNull);
    expect(c.fields['phone']!.value.value, '9000000000');
    expect(repository.saves, isEmpty);
    expect(c.isDirty, isFalse);
  });

  testWidgets('choosing a piece: the error in words, and leaving it empty', (
    tester,
  ) async {
    _phone(tester, const Size(390, 1400));
    final review = StudioOcr.review();
    await tester.pumpWidget(_app(OcrReviewSheet(review: review)));
    Future<void> choose(String field, String piece) async {
      await tester.tap(_chooser(field));
      await _wait(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(OcrPieceChooser),
          matching: find.text(piece),
        ),
      );
      await _wait(tester);
    }

    expect(review.fillCount, 5);
    await choose('dob', 'Government of India');
    expect(find.text('That is not a date this field accepts.'), findsOneWidget);
    expect(review.fillCount, 4);
    await choose('dob', OcrTexts.leaveEmpty);
    expect(find.text(OcrTexts.others(2)), findsOneWidget);
    expect(review.fillCount, 4);
  });

  testWidgets('a guess is flagged', (tester) async {
    _phone(tester);
    final base = StudioOcr.review();
    final review = OcrReviewController.read(
      form: base.form,
      text: 'write to someone@example.com today',
      fields: [base.fields.firstWhere((f) => f.name == 'email')],
      templates: const [],
    );
    await tester.pumpWidget(_app(OcrReviewSheet(review: review)));
    expect(find.text(OcrTexts.checkThis), findsOneWidget);
    expect(review.fillCount, 1);
    expect(_verify, findsOneWidget);
  });

  testWidgets('nothing matched: the group is open and nothing to fill', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(OcrReviewSheet(review: StudioOcr.review(isUnmatched: true))),
    );
    expect(find.text(OcrTexts.nothingMatched), findsOneWidget);
    expect(find.text(OcrTexts.all(3)), findsOneWidget);
    expect(find.text(OcrTexts.leaveEmpty), findsNWidgets(3));
    expect(tester.widget<AppButton>(_verify).onPressed, isNull);
    await tester.tap(find.text(OcrTexts.all(3)));
    await tester.pump();
    expect(find.text(OcrTexts.leaveEmpty), findsNothing);
  });

  testWidgets('a form with no field a document can fill', (tester) async {
    _phone(tester);
    final review = OcrReviewController.read(
      form: StudioOcr.review().form,
      text: StudioOcr.document,
      fields: const [],
      templates: const [],
    );
    await tester.pumpWidget(_app(OcrReviewSheet(review: review)));
    expect(find.text(OcrTexts.noField), findsOneWidget);
    expect(tester.widget<AppButton>(_verify).onPressed, isNull);
  });

  testWidgets('a long document stays lazy and can be searched', (tester) async {
    _phone(tester);
    final pieces = piecesOf(
      [for (var i = 0; i < 3000; i++) 'line $i'].join('\n'),
    );
    await tester.pumpWidget(
      _app(OcrPieceChooser(title: 'Name', pieces: pieces)),
    );
    expect(find.textContaining('line ').evaluate().length, lessThan(60));
    await tester.enterText(find.byType(EditableText), 'line 2999');
    await tester.pump();
    expect(find.text('line 2999'), findsWidgets);
    expect(find.text(OcrTexts.leaveEmpty), findsOneWidget);
  });

  test('a piece over 70 characters is cut to 67', () {
    expect(OcrTexts.clip('a' * 70), 'a' * 70);
    expect(OcrTexts.clip('a' * 71), '${'a' * 67}…');
  });

  for (final direction in TextDirection.values) {
    testWidgets('320 wide at 1.3 text, ${direction.name}', (tester) async {
      _phone(tester, const Size(320, 568));
      await _form(tester, _Repository(), textScale: 1.3, direction: direction);
      expect(tester.takeException(), isNull);
      await _scan(tester);
      expect(find.text(OcrTexts.reviewTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(_chooser('name'));
      await _wait(tester);
      expect(tester.takeException(), isNull);
    });
  }

  group('the picked file', () {
    late Directory temp;
    late Directory outside;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('ocr_temp');
      outside = Directory.systemTemp.createTempSync('ocr_own');
    });
    tearDown(() {
      temp.deleteSync(recursive: true);
      outside.deleteSync(recursive: true);
    });

    OcrDocuments documents() =>
        OcrDocuments(tempRoots: () async => [temp.path]);

    File write(Directory dir, String name, List<int> bytes) =>
        File('${dir.path}/$name')..writeAsBytesSync(bytes);

    test('a temporary copy is deleted once in memory', () async {
      final file = write(temp, 'a.pdf', '%PDF-1.4 sample'.codeUnits);
      final doc = await documents().take(file.path, isPhoto: false);
      expect(doc.mime, 'application/pdf');
      expect(file.existsSync(), isFalse);
    });

    test('the person\'s own file is never deleted', () async {
      final file = write(outside, 'a.pdf', '%PDF-1.4 sample'.codeUnits);
      await documents().take(file.path, isPhoto: false);
      expect(file.existsSync(), isTrue);
    });

    for (final (name, length, problem) in [
      ('empty.pdf', 0, OcrPickProblem.empty),
      ('big.pdf', 10 * 1024 * 1024 + 1, OcrPickProblem.tooLarge),
    ]) {
      test('$name is refused and deleted', () async {
        final file = write(temp, name, Uint8List(length));
        await expectLater(
          documents().take(file.path, isPhoto: false),
          throwsA(
            isA<OcrPickException>().having(
              (e) => e.problem,
              'problem',
              problem,
            ),
          ),
        );
        expect(file.existsSync(), isFalse);
      });
    }

    testWidgets('a big picture becomes a JPEG 2400 long', (tester) async {
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(AppColors.white, BlendMode.src);
        final image = await recorder.endRecording().toImage(3000, 1000);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final jpeg = await OcrDocuments.shrink(png!.buffer.asUint8List());
        expect(jpeg.take(2), [0xFF, 0xD8]);
        final codec = await ui.instantiateImageCodec(jpeg);
        final small = (await codec.getNextFrame()).image;
        expect((small.width, small.height), (2400, 800));
      });
    });
  });
}
