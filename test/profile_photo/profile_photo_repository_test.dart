import 'dart:convert';
import 'package:connectum/data/profile_photo/profile_photo_picker.dart';
import 'package:connectum/data/repositories/profile_photo_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:connectum/data/socket/socket_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _status(int? status, {Object? body, DioExceptionType? type}) =>
    DioException(
      requestOptions: RequestOptions(path: '/upload'),
      type: type ?? DioExceptionType.badResponse,
      response: status == null
          ? null
          : Response(
              requestOptions: RequestOptions(path: '/upload'),
              statusCode: status,
              data: body,
            ),
    );

void main() {
  group('upload error mapping (chat_web_upload.erl)', () {
    ProfilePhotoError of(DioException e) =>
        ProfilePhotoRepositoryImpl.mapUploadError(e).error;

    test(
      '413 too large',
      () => expect(of(_status(413)), ProfilePhotoError.tooLarge),
    );
    test(
      '415 unsupported',
      () => expect(of(_status(415)), ProfilePhotoError.unsupported),
    );
    test(
      '429 rate limit',
      () => expect(of(_status(429)), ProfilePhotoError.rateLimit),
    );
    test('401 sign in, with the server text', () {
      final e = ProfilePhotoRepositoryImpl.mapUploadError(
        _status(401, body: {'error': 'Session expired. Sign in again.'}),
      );
      expect(e.error, ProfilePhotoError.signIn);
      expect(e.message, 'Session expired. Sign in again.');
    });
    test(
      '5xx server',
      () => expect(of(_status(502)), ProfilePhotoError.server),
    );
    test('no answer is a network error', () {
      expect(
        of(_status(null, type: DioExceptionType.connectionError)),
        ProfilePhotoError.network,
      );
    });
    test('400 and anything else fall back to a retry message', () {
      expect(of(_status(400)), ProfilePhotoError.network);
    });
  });

  group('fake repository', () {
    test('upload reports progress and hands back an address', () async {
      final progress = <double>[];
      final repo = FakeProfilePhotoRepository(
        delay: Duration.zero,
        register: (b) => 'memory:${b.length}',
      );
      final url = await repo.upload(
        Uint8List.fromList([1, 2, 3]),
        onProgress: progress.add,
      );
      expect(url, 'memory:3');
      expect(progress.last, 1.0);
      expect(repo.uploads, hasLength(1));
    });

    test('a scripted failure is thrown for upload and for remove', () async {
      final repo = FakeProfilePhotoRepository(
        delay: Duration.zero,
        register: (_) => 'x',
        failure: const ProfilePhotoException(
          ProfilePhotoError.rateLimit,
          'slow down',
        ),
      );
      await expectLater(
        repo.upload(Uint8List(1), onProgress: (_) {}),
        throwsA(isA<ProfilePhotoException>()),
      );
      await expectLater(repo.remove(), throwsA(isA<ProfilePhotoException>()));
      repo.failure = null;
      await repo.remove();
      expect(repo.removes, 1);
    });
  });

  group('picker', () {
    test('camera and photo permission refusals', () {
      for (final suffix in ['denied', 'restricted']) {
        final camera = ImageProfilePhotoPicker.fromPlatform(
          PlatformException(code: 'camera_access_$suffix'),
          PhotoSource.camera,
        );
        expect(camera.error, PhotoPickError.cameraDenied);
        final library = ImageProfilePhotoPicker.fromPlatform(
          PlatformException(code: 'photo_access_$suffix'),
          PhotoSource.gallery,
        );
        expect(library.error, PhotoPickError.libraryDenied);
      }
    });

    test('a photo that could not be loaded asks for another one', () {
      final e = ImageProfilePhotoPicker.fromPlatform(
        PlatformException(code: 'invalid_image'),
        PhotoSource.gallery,
      );
      expect(e.message, PhotoPickException.unusable.message);
    });

    test('any other platform error is "not available"', () {
      final e = ImageProfilePhotoPicker.fromPlatform(
        PlatformException(code: 'boom'),
        PhotoSource.camera,
      );
      expect(e.error, PhotoPickError.unavailable);
      expect(e.message, contains('camera'));
    });
  });

  group('upload against a fake server reply', () {
    test('posts the picture with the session, then sets it', () async {
      final http = _Http(200, {'url': '/uploads/abc123.png', 'size': 3});
      final socket = _Socket();
      final progress = <double>[];
      final url = await ProfilePhotoRepositoryImpl(
        Dio()..httpClientAdapter = http,
        _Session(),
        socket,
      ).upload(Uint8List.fromList([1, 2, 3]), onProgress: progress.add);
      expect(url, '/uploads/abc123.png');
      expect(http.request!.method, 'POST');
      expect(http.request!.uri.path, '/upload');
      expect(http.request!.headers['Authorization'], 'Bearer t0k');
      expect(
        http.request!.headers[Headers.contentTypeHeader],
        startsWith('multipart/form-data'),
      );
      expect(http.body, contains('name="file"; filename="avatar.png"'));
      expect(socket.sent, ['/setavatar /uploads/abc123.png']);
      expect(progress.last, 1.0);
    });

    test('a reply with no upload address sets nothing', () async {
      final socket = _Socket();
      final repo = ProfilePhotoRepositoryImpl(
        Dio()..httpClientAdapter = _Http(200, {'ok': true}),
        _Session(),
        socket,
      );
      await expectLater(
        repo.upload(Uint8List(3), onProgress: (_) {}),
        throwsA(isA<ProfilePhotoException>()),
      );
      expect(socket.sent, isEmpty);
    });

    test('uploaded but the socket is down: told as offline', () async {
      final repo = ProfilePhotoRepositoryImpl(
        Dio()..httpClientAdapter = _Http(200, {'url': '/uploads/a.png'}),
        _Session(),
        _Socket()..isUp = false,
      );
      await expectLater(
        repo.upload(Uint8List(3), onProgress: (_) {}),
        throwsA(
          isA<ProfilePhotoException>().having(
            (e) => e.error,
            'error',
            ProfilePhotoError.network,
          ),
        ),
      );
    });
  });
}

class _Session extends Fake implements SessionStore {
  @override
  String? get token => 't0k';
}

class _Socket extends Fake implements SocketService {
  bool isUp = true;
  final sent = <String>[];

  @override
  Future<bool> sendCommand(String command) async {
    if (isUp) sent.add(command);
    return isUp;
  }
}

class _Http implements HttpClientAdapter {
  _Http(this.status, this.reply);

  final int status;
  final Map<String, Object?> reply;
  RequestOptions? request;
  String body = '';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    final bytes = <int>[];
    await for (final part in requestStream ?? const Stream<Uint8List>.empty()) {
      bytes.addAll(part);
    }
    body = String.fromCharCodes(bytes);
    return ResponseBody.fromString(
      jsonEncode(reply),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
