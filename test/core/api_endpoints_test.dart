import 'package:connectum/core/network/api_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

/// The values the app used before the constants file existed. A changed value
/// here means a changed request.
void main() {
  test('fixed paths keep their old values', () {
    expect(ApiEndpoints.prefix, '/api/sd');
    expect(
      {
        ApiEndpoints.loginStart: '/login/start',
        ApiEndpoints.loginVerify: '/login/verify',
        ApiEndpoints.loginPassword: '/login/password',
        ApiEndpoints.enter: '/enter',
        ApiEndpoints.session: '/session',
        ApiEndpoints.logout: '/logout',
        ApiEndpoints.me: '/me',
        ApiEndpoints.version: '/version',
        ApiEndpoints.accountPasswordStart: '/account/password/start',
        ApiEndpoints.accountPasswordSet: '/account/password/set',
        ApiEndpoints.accountPasswordRemove: '/account/password/remove',
        ApiEndpoints.passwordCheck: '/password/check',
        ApiEndpoints.passwordForgot: '/password/forgot',
        ApiEndpoints.passwordReset: '/password/reset',
        ApiEndpoints.registerStart: '/register/start',
        ApiEndpoints.registerVerify: '/register/verify',
        ApiEndpoints.setupStart: '/setup/start',
        ApiEndpoints.setupVerify: '/setup/verify',
        ApiEndpoints.geoCountries: '/geo/countries',
        ApiEndpoints.geoCities: '/geo/cities',
        ApiEndpoints.enterprises: '/enterprises',
        ApiEndpoints.join: '/join',
        ApiEndpoints.joinCheck: '/join/check',
        ApiEndpoints.uploadFromOrigin: '/upload',
        ApiEndpoints.formFilesFromOrigin: '/api/sd/files',
        ApiEndpoints.uploadsPrefix: '/uploads/',
      }.entries.where((e) => e.key != e.value),
      isEmpty,
    );
  });

  test('paths with parameters keep their old shape', () {
    expect(ApiEndpoints.enterprise('7454YKKJ'), '/enterprise/7454YKKJ');
    expect(ApiEndpoints.connectLookup('Y2NHGHP6'), '/connect/Y2NHGHP6');
    expect(ApiEndpoints.connectClaim('a b/c'), '/connect/claim/a%20b%2Fc');
    expect(ApiEndpoints.fileFromOrigin('abc-1'), '/api/sd/files/abc-1');
    expect(
      ApiEndpoints.fileLinkFromOrigin('abc-1'),
      '/api/sd/files/abc-1/link',
    );
  });

  test('sensitive prefixes keep their old list', () {
    expect(ApiEndpoints.sensitivePrefixes, [
      '/login',
      '/password',
      '/register',
      '/setup',
      '/enter',
      '/authentication',
      '/session',
      '/device',
      '/e2e',
      '/ocr',
    ]);
  });
}
