import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/data/app_countries.dart';
import '../../core/data/country_lookup.dart';
import '../../core/routes/app_routes.dart';
import '../../core/routes/invite_service.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'package:connectum/features/invite_code/invite_code.dart';
import '../../data/api/api_client.dart';
import '../../data/api/api_messages.dart';
import 'auth_validators.dart';
import 'code_cooldown.dart';

class AuthenticationController extends GetxController {
  AuthenticationController({
    required this.auth,
    required this.session,
    required this.connectivity,
    required this.invite,
  });

  static const _loginNoticeKey = 'login-notice';

  /// Labels by mode index (0 sign in, 1 new organisation, 2 register).
  static const tabLabels = ['Sign in', 'New Org', 'Register'];

  /// The mode shown at each position of the tab bar: Sign in | Register |
  /// New Org.
  static const tabOrder = [0, 2, 1];

  final AuthRepository auth;
  final SessionRepository session;
  final ConnectivityService connectivity;
  final InviteService invite;

  // One email for all three modes; every other field belongs to one mode and
  // keeps its value while the person switches tabs.
  final email = TextEditingController();
  final orgName = TextEditingController();
  final ownerName = TextEditingController();
  final setupMobile = TextEditingController();
  final username = TextEditingController();
  final regMobile = TextEditingController();
  final country = TextEditingController();
  final state = TextEditingController();
  final city = TextEditingController();
  final password = TextEditingController();

  final focus = <String, FocusNode>{
    for (final key in [
      'email',
      'password',
      'org',
      'name',
      'setupMobile',
      'username',
      'regMobile',
    ])
      key: FocusNode(),
  };

  /// 0 = Sign in, 1 = New Org (set up), 2 = Register.
  final mode = 0.obs;

  /// +1 when the tab changed towards a higher index, -1 towards a lower one.
  int direction = 1;

  /// Sign in with a password instead of an emailed code (the web's default
  /// is the code).
  final isPasswordMode = false.obs;
  final isPasswordHidden = true.obs;

  /// "Remember my sign-in on this device": unticked at every visit, never
  /// stored. Sent only with the password sign-in from this screen; the code
  /// sign-in has its own box on the verification screen.
  final shouldRemember = false.obs;

  /// A trust token is stored for the typed email (the "You're remembered"
  /// hint under the button).
  final hasRememberedDevice = false.obs;

  /// The password is locked for a while: the screen offers the emailed code.
  final isPasswordLocked = false.obs;

  /// Seconds left of a lockout the server gave a time for; the button waits.
  final retryIn = 0.obs;
  Timer? _retryTimer;

  /// Seconds left of a refused code request for the current action and
  /// email; the send button waits and re-enables by itself.
  final codeWait = 0.obs;
  Timer? _codeTimer;

  final isBusy = false.obs;
  final isMoreOpen = false.obs;
  final formError = RxnString();
  final serverErrors = <String, String>{}.obs;
  final touched = <String>{}.obs;
  final submitAttempted = false.obs;
  final revision = 0.obs;
  final setupIso = CountryLookup.deviceDefault().iso.obs;
  final regIso = CountryLookup.deviceDefault().iso.obs;

  List<String> _countries = [];

  bool get isOffline => connectivity.state.value == AppConnectivity.offline;

  AppCountry countryFor(RxString iso) =>
      CountryLookup.byIso(iso.value) ??
      CountryLookup.byIso(CountryLookup.fallbackIso)!;

  @override
  void onInit() {
    super.onInit();
    invite.attach();
    final prefill = session.loginEmail.value;
    if (prefill != null) {
      email.text = prefill;
      session.loginEmail.value = null;
    }
    syncCodeWait();
    _checkRemembered();
    focus.forEach((key, node) {
      node.addListener(() {
        if (!node.hasFocus) touch(key);
      });
    });
  }

  void setPasswordMode(bool isPassword) {
    if (isPassword == isPasswordMode.value) return;
    isPasswordMode.value = isPassword;
    isPasswordLocked.value = false;
    syncCodeWait();
    formError.value = null;
    serverErrors.clear();
    password.clear();
    isPasswordHidden.value = true;
    touched.remove('password');
    revision.value++;
    if (isPassword) {
      final key = email.text.trim().isEmpty ? 'email' : 'password';
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => focus[key]?.requestFocus(),
      );
    }
  }

  void togglePasswordHidden() => isPasswordHidden.toggle();

  void selectTab(int index) {
    if (index == mode.value) return;
    direction = index > mode.value ? 1 : -1;
    mode.value = index;
    formError.value = null;
    serverErrors.clear();
    shouldRemember.value = false;
    isPasswordLocked.value = false;
    syncCodeWait();
    _checkRemembered();
  }

  /// Looks for a stored trust token for the typed email. Only a plausible
  /// address is looked up; a late answer for an older text is dropped.
  Future<void> _checkRemembered() async {
    final text = email.text.trim();
    if (mode.value != 0 || AuthValidators.email(text) != null) {
      hasRememberedDevice.value = false;
      return;
    }
    try {
      final isFound = await auth.isRemembered(text);
      if (text == email.text.trim()) hasRememberedDevice.value = isFound;
    } catch (e, st) {
      AppLog.e('authentication_controller', e, st, 'remembered check');
    }
  }

  AuthFlow? get _codeFlow => switch (mode.value) {
    0 => isPasswordMode.value ? null : AuthFlow.login,
    1 => AuthFlow.setup,
    _ => AuthFlow.register,
  };

  /// Reads the stored wait for the current action and email and runs the
  /// live countdown while it lasts.
  void syncCodeWait() {
    final flow = _codeFlow;
    codeWait.value = flow == null
        ? 0
        : CodeCooldown.secondsLeft(flow, email.text);
    _codeTimer?.cancel();
    if (codeWait.value <= 0) return;
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final f = _codeFlow;
      codeWait.value = f == null ? 0 : CodeCooldown.secondsLeft(f, email.text);
      if (codeWait.value <= 0) t.cancel();
    });
  }

  @override
  void onReady() {
    super.onReady();
    _showLoginNotice(session.loginNotice.value);
    ever(session.loginNotice, _showLoginNotice);
  }

  void _showLoginNotice(String? text) {
    if (text == null) {
      AppNotices.hide(_loginNoticeKey);
      return;
    }
    AppNotices.show(
      text,
      key: _loginNoticeKey,
      onDismiss: () => session.loginNotice.value = null,
    );
  }

  void openInviteSheet() {
    final context = Get.context;
    if (context != null) InviteCodeSheet.show(context);
  }

  void touch(String key) {
    if (touched.add(key)) revision.value++;
  }

  /// Called on every edit so the inline errors follow the text.
  void changed(String key) {
    serverErrors.remove(key);
    revision.value++;
    if (key == 'email') {
      syncCodeWait();
      _checkRemembered();
    }
  }

  void toggleMore() => isMoreOpen.toggle();

  /// The message under a field, only after a submit attempt or after the
  /// person has left the field.
  String? errorFor(String key) {
    revision.value;
    submitAttempted.value;
    touched.length;
    final server = serverErrors[key];
    if (server != null) return server;
    if (!submitAttempted.value && !touched.contains(key)) return null;
    return _check(key);
  }

  String? _check(String key) => switch (key) {
    'email' => AuthValidators.email(email.text),
    'password' => AuthValidators.password(password.text),
    'org' => AuthValidators.enterpriseName(orgName.text),
    'name' => AuthValidators.personName(ownerName.text),
    'setupMobile' => AuthValidators.mobile(
      setupMobile.text,
      countryFor(setupIso).dial,
      isRequired: true,
    ).error,
    'username' => AuthValidators.username(username.text),
    'regMobile' => AuthValidators.mobile(
      regMobile.text,
      countryFor(regIso).dial,
      isRequired: false,
    ).error,
    _ => null,
  };

  List<String> get _activeKeys => switch (mode.value) {
    0 => ['email', if (isPasswordMode.value) 'password'],
    1 => ['org', 'name', 'email', 'setupMobile'],
    _ => ['username', 'email', if (isMoreOpen.value) 'regMobile'],
  };

  void setIso(bool isSetup, AppCountry picked) {
    (isSetup ? setupIso : regIso).value = picked.iso;
    revision.value++;
  }

  void setCountry(String name) {
    country.text = name;
    city.clear();
    final match = CountryLookup.matchName(name);
    if (match != null && regMobile.text.trim().isEmpty) {
      regIso.value = match.iso;
    }
  }

  Future<void> submit() async {
    if (isBusy.value || retryIn.value > 0 || codeWait.value > 0) return;
    submitAttempted.value = true;
    formError.value = null;
    serverErrors.clear();
    for (final key in _activeKeys) {
      if (_check(key) != null) {
        focus[key]?.requestFocus();
        return;
      }
    }
    isBusy.value = true;
    try {
      switch (mode.value) {
        case 0:
          await _signIn();
        case 1:
          await _setUp();
        default:
          await _register();
      }
    } on UnsupportedStep catch (e) {
      formError.value =
          "This account needs a step the mobile app doesn't support yet (${e.reasons.join(', ')}).";
    } on ApiException catch (e) {
      _showServerError(e);
    } finally {
      isBusy.value = false;
    }
  }

  void _showServerError(ApiException e) {
    final fields = e.fieldErrors;
    final named = e.fieldName;
    final flow = _codeFlow;
    if (e.code == 'rate_limited' &&
        flow != null &&
        e.retryAfterSeconds != null) {
      CodeCooldown.start(flow, email.text, e.retryAfterSeconds!);
      syncCodeWait();
      if (e.message.isNotEmpty) formError.value = e.message;
    } else if (e.code == 'invalid_email' ||
        (e.code == 'invalid' && named == 'email')) {
      final said = e.message.isNotEmpty ? e.message : EmailRule.invalidMessage;
      serverErrors['email'] =
          '${said.replaceAll(RegExp(r'[.\s]+$'), '')}. ${EmailRule.hint}';
      focus['email']?.requestFocus();
    } else if (e.code == 'invalid' &&
        named != null &&
        focus.containsKey(named)) {
      serverErrors[named] = e.message.isNotEmpty
          ? e.message
          : (named == 'org' ? 'Enter enterprise name' : 'Enter your name');
      focus[named]?.requestFocus();
    } else if (fields.isNotEmpty) {
      serverErrors.assignAll(fields);
    } else if (e.code == 'invalid_mobile') {
      serverErrors[mode.value == 1 ? 'setupMobile' : 'regMobile'] =
          AuthValidators.mobileError;
    } else if (mode.value == 0 && isPasswordMode.value) {
      formError.value = ApiMessages.ofPasswordSignIn(e);
    } else if (e.code == 'no_account' && mode.value == 0 && invite.hasInvite) {
      // An invited person with a new email goes on to create the account.
      selectTab(2);
      formError.value =
          'No account for that email yet. Create one to join ${invite.organisationName ?? 'this enterprise'}.';
    } else if (e.code == 'exists' || e.code == 'no_account') {
      serverErrors['email'] = ApiMessages.of(e);
    } else {
      formError.value = ApiMessages.of(e);
    }
  }

  Future<void> _signIn() async {
    if (isPasswordMode.value) return _passwordSignIn();
    final result = await auth.startLogin(email.text.trim());
    switch (result.kind) {
      case LoginStartKind.trusted:
        fireAndLog(
          'authentication_controller',
          () async => Get.offAllNamed(AppRoutes.enterprises),
        );
      case LoginStartKind.throttled:
        _openVerification(AuthFlow.login, null, result.retryAfter);
      case LoginStartKind.codeSent:
        _openVerification(AuthFlow.login, null, 30);
    }
  }

  /// Ends where the code sign-in ends: the identity is stored and the
  /// enterprise list opens. The password is never kept; it is cleared after
  /// a refusal (the email stays) and after a success.
  Future<void> _passwordSignIn() async {
    isPasswordLocked.value = false;
    try {
      await auth.loginWithPassword(
        email.text.trim(),
        password.text,
        shouldRemember: shouldRemember.value,
      );
    } on ApiException catch (e) {
      if (e.code == 'invalid_credentials' || e.code == 'rate_limited') {
        password.clear();
        submitAttempted.value = false;
        touched.remove('password');
        revision.value++;
      }
      if (e.code == 'rate_limited') {
        isPasswordLocked.value = true;
        _startRetry(e.retryAfterSeconds);
      }
      rethrow;
    }
    password.clear();
    TextInput.finishAutofillContext();
    fireAndLog(
      'authentication_controller',
      () async => Get.offAllNamed(AppRoutes.enterprises),
    );
  }

  void _startRetry(int? seconds) {
    _retryTimer?.cancel();
    if (seconds == null || seconds <= 0) return;
    retryIn.value = seconds;
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      retryIn.value--;
      if (retryIn.value <= 0) t.cancel();
    });
  }

  Map<String, dynamic> _setupBody() => {
    'org': AuthValidators.clean(orgName.text),
    'name': AuthValidators.clean(ownerName.text),
    'email': email.text.trim(),
    'mobile': AuthValidators.mobile(
      setupMobile.text,
      countryFor(setupIso).dial,
      isRequired: true,
    ).value,
  };

  Future<void> _setUp() async {
    final body = _setupBody();
    _logRequest('setup', body);
    final result = await auth.startSetup(body);
    _openVerification(
      AuthFlow.setup,
      body,
      result.kind == LoginStartKind.throttled ? result.retryAfter : 30,
    );
  }

  Map<String, dynamic> _registerBody() {
    final mobile = AuthValidators.mobile(
      regMobile.text,
      countryFor(regIso).dial,
      isRequired: false,
    ).value;
    return {
      'username': AuthValidators.normaliseUsername(username.text),
      'email': email.text.trim(),
      if (mobile.isNotEmpty) 'mobile': mobile,
      if (country.text.trim().isNotEmpty) 'country': country.text.trim(),
      if (state.text.trim().isNotEmpty) 'state': state.text.trim(),
      if (city.text.trim().isNotEmpty) 'city': city.text.trim(),
    };
  }

  Future<void> _register() async {
    final body = _registerBody();
    _logRequest('register', body);
    await auth.startRegister(body);
    _openVerification(AuthFlow.register, body, 30);
  }

  // Debug only: shows which request was built, without the values.
  void _logRequest(String name, Map<String, dynamic> body) {
    if (kDebugMode) {
      debugPrint('auth: $name/start body keys ${body.keys.toList()}');
    }
  }

  void _openVerification(
    AuthFlow flow,
    Map<String, dynamic>? body,
    int retryAfter,
  ) {
    Get.toNamed(
      AppRoutes.verification,
      arguments: {
        'email': email.text.trim(),
        'flow': flow.name,
        'retryAfter': retryAfter,
        'body': ?body,
      },
    );
  }

  Future<List<String>> loadCountries() async {
    if (_countries.isNotEmpty) return _countries;
    try {
      _countries = await auth.countries();
    } on ApiException catch (e) {
      formError.value = ApiMessages.of(e);
    }
    return _countries;
  }

  Future<List<String>> loadCities() async {
    if (country.text.isEmpty) return [];
    try {
      return await auth.cities(country.text);
    } on ApiException catch (e) {
      formError.value = ApiMessages.of(e);
      return [];
    }
  }

  @override
  void onClose() {
    _retryTimer?.cancel();
    _codeTimer?.cancel();
    AppNotices.hide(_loginNoticeKey);
    invite.detach();
    for (final c in [
      email,
      orgName,
      ownerName,
      setupMobile,
      username,
      regMobile,
      country,
      state,
      city,
      password,
    ]) {
      c.dispose();
    }
    for (final f in focus.values) {
      f.dispose();
    }
    super.onClose();
  }
}
