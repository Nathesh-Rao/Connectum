import 'dart:io';

import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/core/routes/deep_link_service.dart';
import 'package:connectum/core/routes/invite_service.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/tour/tour_id.dart';
import 'package:connectum/core/tour/tour_service.dart';
import 'package:connectum/core/tour/tour_step.dart';
import 'package:connectum/core/tour/widgets/tour_card.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/repositories/auth_repository.dart';
import 'package:connectum/data/repositories/session_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/features/authentication/authentication_controller.dart';
import 'package:connectum/features/authentication/authentication_view.dart';
import 'package:connectum/features/onboarding/onboarding_controller.dart';
import 'package:connectum/features/onboarding/onboarding_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../core/tour/tour_test_support.dart';

class _Unused {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Auth extends _Unused implements AuthRepository {
  @override
  Future<bool> isRemembered(String email) async => false;
}

class _Store extends _Unused implements SessionStore {
  @override
  Future<void> writeValue(String key, String value) async {}
}

class _Links extends _Unused implements DeepLinkService {}

class _Session extends _Unused implements SessionRepository {
  @override
  final loginNotice = RxnString();
  @override
  final loginEmail = RxnString();
}

class _Invite extends InviteService {
  _Invite() : super(_Auth(), _Store(), _Links());
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  void attach() {}
  @override
  void detach() {}
}

const _phone = Size(390, 844);
const _ipad = Size(834, 1194);
const _ipadLarge = Size(1024, 1366);
const _sizes = {'phone': _phone, 'ipad': _ipad, 'ipad large': _ipadLarge};

Future<void> _loadFonts() async {
  for (final (family, weights) in [
    ('PlusJakartaSans', ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']),
    ('SpaceGrotesk', ['SemiBold', 'Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final w in weights) {
      final bytes = File('assets/fonts/$family-$w.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void _useSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester, [int steps = 20]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light, home: home);

void main() {
  setUpAll(_loadFonts);
  tearDown(Get.reset);

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    final isTablet = size.width > 600;

    group('at $name ${size.width.toInt()}x${size.height.toInt()}', () {
      testWidgets('AppScaffold centres a body at the content width', (
        tester,
      ) async {
        _useSize(tester, size);
        const bodyKey = Key('body');
        await tester.pumpWidget(
          _app(
            AppScaffold(
              bottomBar: const SizedBox(height: 56),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: const [Expanded(child: SizedBox(key: bodyKey))],
              ),
            ),
          ),
        );
        final body = tester.getRect(find.byKey(bodyKey));
        expect(tester.takeException(), isNull);
        if (isTablet) {
          expect(body.width, AppSpacing.contentMaxWidth - 2 * AppSpacing.page);
          expect(body.center.dx, size.width / 2);
        } else {
          expect(body.width, size.width - 2 * AppSpacing.page);
        }
      });

      testWidgets('the bottom bar keeps its items within the content width', (
        tester,
      ) async {
        _useSize(tester, size);
        await tester.pumpWidget(
          _app(
            Scaffold(
              bottomNavigationBar: AppBottomNav(
                index: 0,
                onSelected: (_) {},
                items: [
                  for (final l in ['A', 'B', 'C', 'D', 'E'])
                    AppNavItem(
                      label: l,
                      selectedAsset: AppIcons.bottomNav.chatSelected,
                      unselectedAsset: AppIcons.bottomNav.chatUnselected,
                    ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final row = tester.getRect(find.text('A')).left;
        final last = tester.getRect(find.text('E')).right;
        expect(last - row, lessThanOrEqualTo(AppSpacing.contentMaxWidth));
      });

      testWidgets('a bottom sheet and a dialog stay narrow', (tester) async {
        _useSize(tester, size);
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => AppBottomSheet.show<void>(
                      context,
                      title: 'Sheet',
                      child: const SizedBox(key: Key('sheet'), height: 80),
                    ),
                    child: const Text('open sheet'),
                  ),
                  TextButton(
                    onPressed: () => AppConfirmDialog.ask(
                      context,
                      title: 'Dialog',
                      message: 'Are you sure?',
                      confirmLabel: 'Yes',
                    ),
                    child: const Text('open dialog'),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.text('open sheet'));
        await _settle(tester);
        final sheet = tester.getRect(find.byKey(const Key('sheet')));
        expect(sheet.width, lessThanOrEqualTo(AppSpacing.contentMaxWidth));
        expect(sheet.center.dx, closeTo(size.width / 2, 0.5));
        await tester.tapAt(const Offset(5, 5));
        await _settle(tester);

        await tester.tap(find.text('open dialog'));
        await _settle(tester);
        final dialog = tester.getRect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(dialog.width, lessThanOrEqualTo(AppSpacing.dialogMaxWidth));
        expect(dialog.center.dx, closeTo(size.width / 2, 0.5));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the sign-in screen lays out without overflow', (
        tester,
      ) async {
        _useSize(tester, size);
        Get.testMode = true;
        Get.put(
          AuthenticationController(
            auth: _Auth(),
            session: _Session(),
            connectivity: ConnectivityService()
              ..state.value = AppConnectivity.online,
            invite: _Invite(),
          ),
        );
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.light,
            home: const AuthenticationView(),
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(AppTextField), findsWidgets);
        final field = tester.getRect(find.byType(AppTextField).first);
        expect(field.width, lessThanOrEqualTo(AppSpacing.contentMaxWidth));
        await tester.pumpWidget(const SizedBox.shrink());
        Get.reset();
      });

      testWidgets('onboarding lays out without overflow', (tester) async {
        _useSize(tester, size);
        Get.testMode = true;
        Get.put<SessionStore>(_Store());
        Get.put<InviteService>(_Invite());
        Get.put(
          OnboardingController(
            store: _Store(),
            isReplay: false,
            invite: _Invite(),
          ),
        );
        await tester.pumpWidget(
          GetMaterialApp(
            theme: AppTheme.light,
            initialRoute: AppRoutes.onboarding,
            getPages: [
              GetPage(
                name: AppRoutes.onboarding,
                page: () => const OnboardingView(),
              ),
            ],
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Continue'), findsOneWidget);
        final button = tester.getRect(find.text('Continue'));
        expect(button.right, lessThanOrEqualTo(size.width));
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('a tour card stays inside the screen', (tester) async {
        _useSize(tester, size);
        final service = TourService(userId: () => 'u1', store: memoryStore());
        final target = GlobalKey();
        final barKey = GlobalKey();
        final second = GlobalKey();
        service.bottomBarKey = barKey;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                padding: const EdgeInsets.only(top: 24),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    top: 100,
                    left: 8,
                    right: 8,
                    height: 40,
                    child: SizedBox(key: target),
                  ),
                  Positioned(
                    bottom: 300,
                    left: 8,
                    width: 60,
                    height: 40,
                    child: SizedBox(key: second),
                  ),
                ],
              ),
              bottomNavigationBar: SizedBox(key: barKey, height: 64),
            ),
          ),
        );
        final context = tester.element(find.byType(Scaffold));
        expect(
          await service.start(TourId.chatList, [
            TourStep(
              target: target,
              icon: Icons.star,
              title: 'First step',
              body: 'This is the first thing, with a few words.',
            ),
            TourStep(
              target: second,
              icon: Icons.star,
              title: 'Second step',
              body: 'And then the next.',
            ),
          ], context: context),
          TourStart.started,
        );
        await pumpTour(tester);
        final card = tester.getRect(find.byType(TourCard));
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(size.width));
        expect(card.top, greaterThanOrEqualTo(24));
        expect(card.bottom, lessThanOrEqualTo(size.height - 64));
        expect(tester.takeException(), isNull);
        service.cancel();
      });
    });
  }
}
