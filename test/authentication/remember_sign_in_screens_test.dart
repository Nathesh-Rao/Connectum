import 'package:connectum/core/routes/app_routes.dart';
import 'package:connectum/core/routes/deep_link_service.dart';
import 'package:connectum/core/routes/invite_service.dart';
import 'package:connectum/core/theme/app_theme.dart';
import 'package:connectum/data/api/api_client.dart';
import 'package:connectum/data/models/auth_flow.dart';
import 'package:connectum/data/models/identity_info.dart';
import 'package:connectum/data/repositories/auth_repository.dart';
import 'package:connectum/data/repositories/session_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/connectivity_service.dart';
import 'package:connectum/features/authentication/authentication_controller.dart';
import 'package:connectum/features/authentication/authentication_view.dart';
import 'package:connectum/features/authentication/remember_sign_in.dart';
import 'package:connectum/features/verification/verification_controller.dart';
import 'package:connectum/features/verification/verification_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth implements AuthRepository {
  Object? failure;
  bool isRemembered_ = false;
  bool? passwordRemember;
  bool? codeRemember;

  @override
  Future<bool> isRemembered(String email) async => isRemembered_;

  @override
  Future<IdentityInfo> loginWithPassword(
    String email,
    String password, {
    bool shouldRemember = false,
  }) async {
    passwordRemember = shouldRemember;
    if (failure != null) throw failure!;
    return const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []);
  }

  @override
  Future<IdentityInfo> verifyLogin(
    String email,
    String otp, {
    bool shouldRemember = false,
  }) async {
    codeRemember = shouldRemember;
    return const IdentityInfo(token: 't', email: 'a@b.co', enterprises: []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Store implements SessionStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Links implements DeepLinkService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Session implements SessionRepository {
  @override
  final loginNotice = RxnString();
  @override
  final loginEmail = RxnString();
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Invite extends InviteService {
  _Invite() : super(_Auth(), _Store(), _Links());
  @override
  void attach() {}
  @override
  void detach() {}
}

final _pages = [
  GetPage<void>(
    name: AppRoutes.enterprises,
    page: () => const Scaffold(body: Text('enterprises')),
  ),
];

Future<AuthenticationController> _pumpSignIn(
  WidgetTester tester,
  _Auth auth, {
  Size size = const Size(363, 745),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  Get.testMode = true;
  final controller = Get.put(
    AuthenticationController(
      auth: auth,
      session: _Session(),
      connectivity: ConnectivityService()..state.value = AppConnectivity.online,
      invite: _Invite(),
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await Get.delete<AuthenticationController>(force: true);
    Get.reset();
  });
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      home: const AuthenticationView(),
      getPages: _pages,
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  return controller;
}

Future<VerificationController> _pumpCode(
  WidgetTester tester,
  _Auth auth,
  AuthFlow flow, {
  Size size = const Size(363, 745),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  Get.testMode = true;
  final controller = Get.put(
    VerificationController(
      auth: auth,
      email: 'a@b.co',
      flow: flow,
      startBody: null,
      retryAfter: 0,
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await Get.delete<VerificationController>(force: true);
    Get.reset();
  });
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      home: const VerificationView(),
      getPages: _pages,
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  return controller;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _usePassword(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Sign in with password'));
  await tester.pump();
  await tester.tap(find.text('Sign in with password'));
  await _settle(tester);
}

final _label = find.text(RememberSignIn.label);
final _helper = find.text(RememberSignIn.helper);

void main() {
  test('the days live in one constant and fill the helper', () {
    expect(RememberSignIn.days, 15);
    expect(RememberSignIn.helper, contains('${RememberSignIn.days} days'));
    expect(
      RememberSignIn.helper,
      'Skip the email code on this device for 15 days.',
    );
  });

  group('password sign-in screen', () {
    testWidgets('has the box, unticked, only in password mode', (tester) async {
      final c = await _pumpSignIn(tester, _Auth());
      expect(_label, findsNothing);
      await _usePassword(tester);
      expect(_label, findsOneWidget);
      expect(_helper, findsOneWidget);
      expect(c.shouldRemember.value, isFalse);
    });

    testWidgets('ticking it sends shouldRemember true', (tester) async {
      final auth = _Auth();
      final c = await _pumpSignIn(tester, auth);
      await _usePassword(tester);
      await tester.ensureVisible(_label);
      await tester.tap(_label);
      await tester.pump();
      expect(c.shouldRemember.value, isTrue);
      c.email.text = 'a@b.co';
      c.password.text = 'Pw-123456';
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(auth.passwordRemember, isTrue);
    });

    testWidgets('unticked sends false', (tester) async {
      final auth = _Auth();
      final c = await _pumpSignIn(tester, auth);
      await _usePassword(tester);
      c.email.text = 'a@b.co';
      c.password.text = 'Pw-123456';
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(auth.passwordRemember, isFalse);
    });

    testWidgets('is unticked again at every visit', (tester) async {
      final first = await _pumpSignIn(tester, _Auth());
      await _usePassword(tester);
      await tester.ensureVisible(_label);
      await tester.tap(_label);
      await tester.pump();
      expect(first.shouldRemember.value, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<AuthenticationController>(force: true);
      Get.reset();
      final second = await _pumpSignIn(tester, _Auth());
      expect(second.shouldRemember.value, isFalse);
    });

    testWidgets('is not on the sign-up or set-up tabs', (tester) async {
      final c = await _pumpSignIn(tester, _Auth());
      await _usePassword(tester);
      c.selectTab(2);
      await _settle(tester);
      expect(_label, findsNothing);
      c.selectTab(1);
      await _settle(tester);
      expect(_label, findsNothing);
    });

    testWidgets('a password lock shows the words and offers the code', (
      tester,
    ) async {
      final auth = _Auth()
        ..failure = const ApiException(
          'rate_limited',
          'Too many wrong passwords. Wait a few minutes.',
          status: 429,
          details: {'retryAfter': 2},
        );
      final c = await _pumpSignIn(tester, auth);
      await _usePassword(tester);
      c.email.text = 'a@b.co';
      c.password.text = 'Pw-123456';
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.text('Too many wrong passwords. Wait a few minutes.'),
        findsOneWidget,
      );
      expect(c.retryIn.value, 2);
      await tester.ensureVisible(find.text('Use an emailed code instead'));
      await tester.tap(find.text('Use an emailed code instead'));
      await _settle(tester);
      expect(c.isPasswordMode.value, isFalse);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('wrong credentials show the server\'s words', (tester) async {
      final auth = _Auth()
        ..failure = const ApiException(
          'invalid_credentials',
          'Email and password do not match.',
          status: 401,
        );
      final c = await _pumpSignIn(tester, auth);
      await _usePassword(tester);
      c.email.text = 'a@b.co';
      c.password.text = 'nope';
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(c.formError.value, 'Email and password do not match.');
    });

    testWidgets('the remembered hint shows for a known email', (tester) async {
      final auth = _Auth()..isRemembered_ = true;
      final c = await _pumpSignIn(tester, auth);
      expect(find.text(RememberSignIn.hint), findsNothing);
      c.email.text = 'a@b.co';
      c.changed('email');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(RememberSignIn.hint), findsOneWidget);
      auth.isRemembered_ = false;
      c.email.text = 'c@d.co';
      c.changed('email');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(RememberSignIn.hint), findsNothing);
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('fits 320 px wide at text ${scale}x', (tester) async {
        final c = await _pumpSignIn(
          tester,
          _Auth(),
          size: const Size(320, 640),
          textScale: scale,
        );
        await _usePassword(tester);
        c.email.text = 'a@b.co';
        await tester.pump();
        expect(_label, findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(_label).right, lessThanOrEqualTo(320));
      });
    }
  });

  group('code verification screen', () {
    testWidgets('sign-in shows the box unticked', (tester) async {
      final c = await _pumpCode(tester, _Auth(), AuthFlow.login);
      expect(_label, findsOneWidget);
      expect(_helper, findsOneWidget);
      expect(c.shouldRemember.value, isFalse);
    });

    testWidgets('unticked sends false', (tester) async {
      final auth = _Auth();
      final c = await _pumpCode(tester, auth, AuthFlow.login);
      for (var i = 0; i < 6; i++) {
        c.cells[i].text = '${i + 1}';
      }
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(auth.codeRemember, isFalse);
    });

    testWidgets('ticked sends true', (tester) async {
      final auth = _Auth();
      final c = await _pumpCode(tester, auth, AuthFlow.login);
      for (var i = 0; i < 6; i++) {
        c.cells[i].text = '${i + 1}';
      }
      await tester.ensureVisible(_label);
      await tester.tap(_label);
      await tester.pump();
      expect(c.shouldRemember.value, isTrue);
      await c.submit();
      await tester.pump(const Duration(milliseconds: 50));
      expect(auth.codeRemember, isTrue);
    });

    testWidgets('sign-up and set-up screens have no box', (tester) async {
      await _pumpCode(tester, _Auth(), AuthFlow.register);
      expect(_label, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await Get.delete<VerificationController>(force: true);
      Get.reset();
      await _pumpCode(tester, _Auth(), AuthFlow.setup);
      expect(_label, findsNothing);
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('fits 320 px wide at text ${scale}x', (tester) async {
        await _pumpCode(
          tester,
          _Auth(),
          AuthFlow.login,
          size: const Size(320, 640),
          textScale: scale,
        );
        expect(_label, findsOneWidget);
        final error = tester.takeException();
        expect(error, isNull, reason: '$error');
        expect(tester.getRect(_label).right, lessThanOrEqualTo(320));
      });
    }
  });
}
