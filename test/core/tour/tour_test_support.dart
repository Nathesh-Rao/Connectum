import 'dart:io';

import 'package:connectum/core/tour/tour_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The device file of a [memoryStore], shared by stores that stand for one
/// install.
class MemoryTourFile {
  String? text;
}

/// A store that lives in memory. The intro dialog counts as seen unless
/// [hasIntro] is true, so other tests never meet the dialog. [legacy] holds
/// old per-user secure-storage keys.
TourStore memoryStore([
  MemoryTourFile? file,
  bool hasIntro = false,
  Map<String, String>? legacy,
]) {
  final f = file ?? MemoryTourFile();
  if (!hasIntro && f.text == null) f.text = '{"intro":true}';
  return TourStore(
    readFile: () async => f.text,
    writeFile: (t) async => f.text = t,
    readLegacy: (k) async => legacy?[k],
  );
}

/// Three boxes with keys, in a screen with animations off (no pulse).
class TourHarness extends StatelessWidget {
  const TourHarness({
    super.key,
    required this.keys,
    this.shown = 3,
    this.scale = 1.0,
    this.width = 400.0,
  });

  final List<GlobalKey> keys;
  final int shown;
  final double scale;
  final double width;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Column(
          children: [
            const SizedBox(height: 60),
            for (var i = 0; i < shown; i++)
              Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  key: keys[i],
                  height: 50,
                  width: width - 16,
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lets the overlay insert, focus and fade its card in.
Future<void> pumpTour(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// The test font is very wide, so a card is far taller than on a phone: a
/// tall screen keeps its buttons on screen.
void useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The app font, so text is as wide as on a phone (the test font is not).
Future<void> loadAppFont() async {
  final loader = FontLoader('PlusJakartaSans');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/PlusJakartaSans-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
