/// Every REST path the app calls. Paths are relative to [prefix] (the
/// `AppConfig.apiBase` the HTTP client is built on) unless a name says
/// "fromOrigin" (then they start at the server origin). Never write an
/// endpoint anywhere else; add it here.
abstract final class ApiEndpoints {
  /// Path part of `AppConfig.apiBase` (`<baseUrl>` + this).
  static const prefix = '/api/sd';

  // Auth and session
  static const loginStart = '/login/start';
  static const loginVerify = '/login/verify';
  static const loginPassword = '/login/password';
  static const enter = '/enter';
  static const session = '/session';
  static const logout = '/logout';
  static const me = '/me';
  static const version = '/version';

  // Passwords
  static const accountPasswordStart = '/account/password/start';
  static const accountPasswordSet = '/account/password/set';
  static const accountPasswordRemove = '/account/password/remove';
  static const passwordCheck = '/password/check';
  static const passwordForgot = '/password/forgot';
  static const passwordReset = '/password/reset';

  // Sign-up and set-up
  static const registerStart = '/register/start';
  static const registerVerify = '/register/verify';
  static const setupStart = '/setup/start';
  static const setupVerify = '/setup/verify';

  // Geography
  static const geoCountries = '/geo/countries';
  static const geoCities = '/geo/cities';

  // Organisations
  static const enterprises = '/enterprises';
  static String enterprise(String id) => '/enterprise/${_e(id)}';

  // Connect (invite codes, QR) and join
  static String connectLookup(String code) => '/connect/${_e(code)}';
  static String connectClaim(String token) => '/connect/claim/${_e(token)}';
  static const join = '/join';
  static const joinCheck = '/join/check';

  // Document reading (OCR): availability (GET), reading (POST, the file as the
  // body) and the mappings the organisation remembers per form
  static const ocrStatus = '/ocr';
  static const ocrRead = '/ocr';
  static const ocrMapsList = '/ocr/maps/list';
  static const ocrMapsSave = '/ocr/maps/save';

  // Files (relative to the server origin, not to [prefix])
  static const uploadFromOrigin = '/upload';
  static const formFilesFromOrigin = '$prefix/files';
  static String fileFromOrigin(Object id) => '$prefix/files/${_e('$id')}';
  static String fileLinkFromOrigin(Object id) =>
      '$prefix/files/${_e('$id')}/link';

  /// Folder of served chat uploads (`/uploads/<name>`), a path in message
  /// tags and answers, not a call.
  static const uploadsPrefix = '/uploads/';

  /// REST path prefixes whose bodies are never logged (sign-in, OTP,
  /// passwords, device approval, registration, scanned documents).
  static const sensitivePrefixes = [
    '/login',
    '/password',
    '/register',
    '/setup',
    enter,
    '/authentication',
    session,
    '/device',
    '/e2e',
    ocrStatus,
  ];

  static String _e(String part) => Uri.encodeComponent(part);
}
