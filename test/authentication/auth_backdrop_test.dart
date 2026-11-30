import 'package:connectum/core/routes/deep_link_service.dart';
import 'package:connectum/core/routes/invite_service.dart';
import 'package:connectum/core/theme/app_ambient.dart';
import 'package:connectum/core/theme/app_theme.dart';
import 'package:connectum/data/repositories/auth_repository.dart';
import 'package:connectum/data/repositories/session_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/features/authentication/authentication_controller.dart';
import 'package:connectum/features/authentication/authentication_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _FakeAuth implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeStore implements SessionStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeLinks implements DeepLinkService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeSession implements SessionRepository {
  @override
  final loginNotice = RxnString();
  @override
  final loginEmail = RxnString();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeInvite extends InviteService {
  _FakeInvite() : super(_FakeAuth(), _FakeStore(), _FakeLinks());
  @override
  void attach() {}
  @override
  void detach() {}
}

void main() {
  const sizes = [
    Size(320, 640),
    Size(363, 745),
    Size(412, 915),
    Size(480, 960),
  ];

  for (final size in sizes) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('small sphere is clear of text and logo at ${size.width}px, '
          '${scale}x text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Get.testMode = true;
        Get.put(
          AuthenticationController(
            auth: _FakeAuth(),
            session: _FakeSession(),
            connectivity: ConnectivityService()
              ..state.value = AppConnectivity.online,
            invite: _FakeInvite(),
          ),
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          Get.reset();
        });
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: GetMaterialApp(
              theme: AppTheme.light,
              home: const AuthenticationView(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        const s = AppAmbient.authSpheres;
        final shape = s[1];
        final sphere = Rect.fromLTWH(
          shape.x * size.width,
          shape.y * size.height,
          shape.size * size.width,
          shape.size * size.width,
        ).inflate(4);

        final boxes = <String, Rect>{};
        void collect(RenderObject o) {
          if (o is RenderParagraph || o is RenderImage) {
            final rect = (o as RenderBox).localToGlobal(Offset.zero) & o.size;
            boxes['${o.runtimeType} ${boxes.length}'] = rect;
          }
          o.visitChildren(collect);
        }

        tester.binding.rootElement!.renderObject!.visitChildren(collect);
        expect(boxes, isNotEmpty);
        for (final e in boxes.entries) {
          expect(
            e.value.overlaps(sphere),
            isFalse,
            reason: '${e.key} ${e.value} touches the sphere $sphere',
          );
        }
      });
    }
  }
}
