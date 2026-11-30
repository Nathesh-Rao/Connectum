import 'package:connectum/core/theme/app_theme.dart';
import 'package:connectum/core/widgets/app_agile_footer.dart';
import 'package:connectum/core/widgets/app_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required double ratio,
  required Size size,
}) async {
  tester.view.physicalSize = size * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: RepaintBoundary(
          key: const ValueKey('shot'),
          child: Center(child: child),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    final context = tester.element(find.byType(Scaffold));
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      await precacheImage(image.image, context);
    }
  });
  await tester.pump();
}

Future<void> _expectGolden(
  WidgetTester tester,
  String name,
  double ratio,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  final image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: ratio),
  );
  await expectLater(image, matchesGoldenFile(name));
}

void main() {
  for (final ratio in [1.0, 3.0]) {
    final tag = '${ratio.toInt()}x';
    testWidgets('agile footer logo at $tag', (tester) async {
      await _pump(
        tester,
        const AppAgileFooter(),
        ratio: ratio,
        size: const Size(360, 80),
      );
      await _expectGolden(tester, 'goldens/brand_agile_footer_$tag.png', ratio);
    });

    testWidgets('connectum logo at $tag', (tester) async {
      await _pump(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(width: 66),
            SizedBox(height: 8),
            AppLogo(width: 54),
            SizedBox(height: 8),
            AppLogo(width: 29),
            SizedBox(height: 8),
            AppLogo(width: 16),
          ],
        ),
        ratio: ratio,
        size: const Size(160, 260),
      );
      await _expectGolden(tester, 'goldens/brand_logo_$tag.png', ratio);
    });
  }
}
