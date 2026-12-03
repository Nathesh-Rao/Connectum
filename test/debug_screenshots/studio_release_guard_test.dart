import 'dart:io';

import 'package:connectum/core/routes/app_pages.dart';
import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/debug/screenshots/studio_marker.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> _names(bool isRelease) => {
  for (final p in AppPages.build(isRelease: isRelease)) p.name,
};

void main() {
  test('the studio routes exist outside release', () {
    final names = _names(false);
    expect(
      names,
      containsAll([
        AppRoutes.debugScreenshots,
        AppRoutes.debugScreenshotsScene,
      ]),
    );
  });

  test('the route table of a release build has no studio route', () {
    final names = _names(true);
    expect(names.where((n) => n.contains('screenshots')), isEmpty);
    expect(names.where((n) => n.startsWith('/debug')), isEmpty);
  });

  test('START_ROUTE for the studio is ignored in release', () {
    expect(
      AppPages.initialFor(
        isRelease: true,
        startRoute: '/debug/screenshots/chat_group',
      ),
      AppRoutes.splash,
    );
    expect(
      AppPages.initialFor(
        isRelease: false,
        startRoute: '/debug/screenshots/chat_group',
      ),
      '/debug/screenshots/chat_group',
    );
  });

  test('only debug code refers to the studio', () {
    // The studio is reachable from the route table's debug branch and from
    // nowhere else, so a release build tree-shakes it and the marker with it.
    final allowed = {
      'lib/core/routes/app_pages.dart',
      'lib/core/routes/app_routes.dart',
    };
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.startsWith('lib/debug/')) continue;
      final text = f.readAsStringSync();
      final refers =
          text.contains('debug/screenshots') ||
          text.contains(kScreenshotStudioMarker);
      if (refers && !allowed.contains(f.path)) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
    final pages = File('lib/core/routes/app_pages.dart').readAsStringSync();
    final build = pages.indexOf('static List<GetPage<dynamic>> build');
    final debugCall = pages.indexOf('if (!isRelease) ..._debug()', build);
    expect(debugCall, greaterThan(build));
    expect(pages.contains('StudioView'), isTrue);
  });

  test('the marker is used by the studio itself', () {
    final used = File(
      'lib/debug/screenshots/studio_view.dart',
    ).readAsStringSync();
    expect(used.contains('kScreenshotStudioMarker'), isTrue);
  });
}
