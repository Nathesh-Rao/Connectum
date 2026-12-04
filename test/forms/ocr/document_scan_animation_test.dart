// The picture shown while a document is read: its two sizes, when its loop
// runs, reduced motion, what it says, and where the card shows it.
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/debug/screenshots/data/studio_ocr.dart';
import 'package:connectum/features/forms/forms.dart';
import 'package:connectum/features/forms/widgets/location_texts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Widget _host(Widget child, {bool isStill = false, double scale = 1}) =>
    GetMaterialApp(
      theme: AppTheme.light,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: isStill,
          textScaler: TextScaler.linear(scale),
        ),
        child: app!,
      ),
      home: Material(child: Center(child: child)),
    );

DocumentScanAnimationState _state(WidgetTester t) =>
    t.state(find.byType(DocumentScanAnimation));

void main() {
  for (final size in [
    AppSpacing.documentScanCompact,
    AppSpacing.documentScanMedium,
  ]) {
    testWidgets('draws at $size dp and loops', (t) async {
      await t.pumpWidget(_host(DocumentScanAnimation(size: size)));
      expect(t.getSize(find.byType(DocumentScanAnimation)), Size.square(size));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(_state(t).loop.isAnimating, isTrue);
      expect(t.takeException(), isNull);
      await t.pumpWidget(_host(const SizedBox()));
      // Settles only when the disposed loop asks for no more frames.
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
    });
  }

  testWidgets('stops when nothing is being read, or tickers are off', (
    t,
  ) async {
    await t.pumpWidget(_host(const DocumentScanAnimation()));
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpWidget(_host(const DocumentScanAnimation(isRunning: false)));
    expect(_state(t).loop.isAnimating, isFalse);
    await t.pumpAndSettle();
    await t.pumpWidget(
      _host(const TickerMode(enabled: false, child: DocumentScanAnimation())),
    );
    await t.pumpAndSettle();
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('stops while scrolled out of its list', (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await t.pumpWidget(
      _host(
        SingleChildScrollView(
          controller: scroll,
          child: const Column(
            children: [DocumentScanAnimation(), SizedBox(height: 2000)],
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    expect(_state(t).loop.isAnimating, isTrue);
    scroll.jumpTo(1000);
    await t.pump();
    expect(_state(t).loop.isAnimating, isFalse);
    scroll.jumpTo(0);
    await t.pump();
    expect(_state(t).loop.isAnimating, isTrue);
    await t.pumpWidget(_host(const SizedBox()));
  });

  testWidgets('reduced motion: one still frame and no ticker', (t) async {
    await t.pumpWidget(
      _host(
        const DocumentScanAnimation(size: AppSpacing.documentScanMedium),
        isStill: true,
      ),
    );
    expect(_state(t).loop.isAnimating, isFalse);
    expect(_state(t).loop.value, DocumentScanAnimation.stillAt);
    expect(
      DocumentScanPainter.bandAt(_state(t).loop.value),
      closeTo(0.5, 0.01),
    );
    await t.pumpAndSettle();
    expect(t.binding.transientCallbackCount, 0);
    await expectLater(
      find.descendant(
        of: find.byType(DocumentScanAnimation),
        matching: find.byType(RepaintBoundary),
      ),
      matchesGoldenFile('goldens/document_scan_still.png'),
    );
  });

  testWidgets('says what is happening', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_host(const DocumentScanAnimation(frozenAt: 0.3)));
    expect(find.bySemanticsLabel(OcrTexts.reading), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the card shows it while reading, the scan icon otherwise, and '
      'keeps its height', (t) async {
    addTearDown(Get.reset);
    final c = StudioOcr.controller(StudioOcr.launch());
    Get.put(c, tag: 'card');
    final ocr = c.ocr!;
    await t.pumpWidget(
      _host(scale: 1.3, SizedBox(width: 320, child: OcrEntryCard(ocr: ocr))),
    );
    await t.pump();
    expect(find.byIcon(Icons.document_scanner_outlined), findsOneWidget);
    expect(find.byType(DocumentScanAnimation), findsNothing);
    final tile = find.byKey(const ValueKey('ocr-tile-idle'));
    final left = t.getCenter(tile);

    ocr.stage.value = OcrStage.reading;
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    expect(find.byType(DocumentScanAnimation), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.document_scanner_outlined), findsNothing);
    expect(find.text(OcrTexts.reading), findsOneWidget);
    expect(
      t.getCenter(find.byType(DocumentScanAnimation)).dx,
      closeTo(left.dx, 0.5),
    );
    final reading = t.getSize(find.byType(OcrEntryCard)).height;

    ocr.stage.value = OcrStage.idle;
    await t.pump();
    await t.pumpAndSettle();
    expect(find.byType(DocumentScanAnimation), findsNothing);
    expect(find.byType(OcrEntryCard), findsOneWidget);
    expect(
      reading,
      lessThanOrEqualTo(t.getSize(find.byType(OcrEntryCard)).height),
    );
    expect(t.takeException(), isNull);
  });
}
