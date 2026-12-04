import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../api/api_log_interceptor.dart';
import '../../core/config/app_config.dart';
import '../session_store.dart';
import '../../core/log/app_log.dart';
import '../../core/utils/attachment_kinds.dart';
import '../../core/network/api_endpoints.dart';

enum AttachSource { library, camera, document }

/// A refused or failed attachment step, in words the person can read.
class AttachmentException implements Exception {
  const AttachmentException(this.message, {this.isRetryable = true});

  final String message;

  /// False when sending the same file again can never work.
  final bool isRetryable;

  @override
  String toString() => 'AttachmentException($message)';
}

class PickedAttachment {
  const PickedAttachment({
    required this.kind,
    required this.path,
    required this.name,
    required this.mime,
    required this.bytes,
    this.modifiedMs = 0,
    this.uploadName,
    this.durationSeconds,
  });

  /// The tag's kind: `image`, `file` or `audio` (a voice message).
  final String kind;
  final String path;
  final String name;
  final String mime;
  final int bytes;

  /// The file's own date. 0 for a copy the picker made (its date is the
  /// copy's, so it says nothing); the tray then tells two files apart by name
  /// and size alone.
  final int modifiedMs;

  bool get isImage => kind == 'image';

  /// The file name the upload carries when it is not [name].
  final String? uploadName;

  /// A voice message's length, for the tag's `dur`.
  final int? durationSeconds;

  /// What an error calls this file.
  String get noun => switch (kind) {
    'image' => 'photo',
    'audio' => 'voice message',
    _ => 'file',
  };
}

/// A file the person chose that cannot go in: its name and why, as the end of
/// the sentence `"<name>" <reason>`.
class AttachRefusal {
  const AttachRefusal(this.name, this.reason);

  final String name;
  final String reason;
}

/// What a multi-pick gave: the files that can be tried, and the ones refused
/// on the spot (a kind the server does not take, an unreadable file).
class PickedBatch {
  const PickedBatch(this.files, this.refused);

  final List<PickedAttachment> files;
  final List<AttachRefusal> refused;
}

class UploadedFile {
  const UploadedFile({required this.url, required this.type});

  /// Relative `/uploads/<name>`.
  final String url;
  final String type;
}

/// Picking a photo or a document and uploading it (`POST /upload`). The chat message that
/// carries the returned url goes through [MessageRepository].
class AttachmentRepository {
  AttachmentRepository(this._session) {
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    _dio.interceptors.add(ApiLogInterceptor());
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient();
      if (kDebugMode) {
        client.badCertificateCallback = (_, host, _) =>
            AppConfig.trustedHosts.contains(host);
      }
      return client;
    };
  }

  /// The server's limits per file (`POST /upload`, docs/CHAT_PROTOCOL.md):
  /// pictures and sound 8 MB, documents 20 MB, video 25 MB. They live in
  /// [AttachmentKinds], the one table of what a chat can send.
  static const maxImageBytes = AttachmentKinds.maxImageBytes;
  static const maxAudioBytes = AttachmentKinds.maxAudioBytes;
  static const maxDocumentBytes = AttachmentKinds.maxDocumentBytes;
  static const maxVideoBytes = AttachmentKinds.maxVideoBytes;

  /// The encrypted blob, 25 MB plus the tag and room for the request's own
  /// bytes (docs/E2E_ATTACHMENTS.md: 25.5 MB).
  static const maxBlobBytes = 25 * 1024 * 1024 + 512 * 1024;

  /// What encryption adds to a file: the 16-byte GCM tag.
  static const blobOverhead = 16;

  /// The most one file of [kind] (`image`, `audio`, `video`, `file`) may be.
  static int limitOf(String kind) => AttachmentKinds.limitOfTagKind(kind);

  /// "8 MB", "20 MB".
  static String limitText(String kind) => AttachmentKinds.limitText(kind);

  static const tooLargeNotice = 'That file is too large to send';

  /// The generic type and neutral name an encrypted blob is uploaded under, so
  /// the server never sees the real name or type.
  static const blobMime = 'application/x-connectum-e2e';
  static const _blobName = 'attachment.e2e';

  static final _allowed = {
    for (final k in AttachmentKinds.all)
      if (k.isImage) k.mime,
  };

  final SessionStore _session;
  final _picker = ImagePicker();
  late final Dio _dio;

  /// The same client (certificate rules, timeouts) for downloads.
  Dio get dio => _dio;

  static const _photoTypeReason = 'is not a JPEG, PNG, WebP or GIF photo';
  static const _documentTypeReason =
      'is not a PDF, Word, Excel, PowerPoint, Markdown, CSV, JSON or text file';
  static const _notTextReason =
      "is not a plain text file (it has binary data or isn't UTF-8)";
  static const _unreadableReason = "couldn't be read";
  static const _onlyPhotos = 'Only JPEG, PNG, WebP or GIF photos can be sent.';
  static const _onlyDocuments = AttachmentKinds.onlyDocuments;

  AttachmentException _cantPick(AttachSource source) => AttachmentException(
    source == AttachSource.camera
        ? "The camera isn't available."
        : "The photo library isn't available.",
  );

  /// The photo the person chose, already compressed to JPEG by the picker
  /// (which also turns an iPhone HEIC into JPEG). Null when they backed out.
  /// Throws [AttachmentException] for a file the server would refuse.
  Future<PickedAttachment?> pick(AttachSource source) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source == AttachSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 2048,
        maxHeight: 2048,
      );
    } on Exception catch (e) {
      AppLog.w('attachment_repository', '${e.runtimeType}');
      throw _cantPick(source);
    } catch (e, st) {
      AppLog.e('attachment_repository', e, st);
      throw _cantPick(source);
    }
    if (file == null) return null;
    final (photo, reason) = await _readPhoto(file.path, file.name);
    if (photo == null) {
      throw AttachmentException(
        reason == _photoTypeReason
            ? _onlyPhotos
            : "That photo couldn't be read.",
        isRetryable: false,
      );
    }
    return _checkedPhoto(photo);
  }

  /// Several photos from the library in one go. Null when they backed out. A
  /// file that is not a usable photo comes back in [PickedBatch.refused];
  /// size, count and duplicates are the tray's to judge. [limit] is the most
  /// the picker lets them choose (the free places in the tray); a platform that
  /// ignores it is caught by the tray's own count.
  Future<PickedBatch?> pickPhotos({int? limit}) async {
    final List<XFile> picked;
    try {
      if (limit != null && limit < 2) {
        final one = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
          maxWidth: 2048,
          maxHeight: 2048,
        );
        picked = [?one];
      } else {
        picked = await _picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 2048,
          maxHeight: 2048,
          limit: limit,
        );
      }
    } on Exception catch (e) {
      AppLog.w('attachment_repository', '${e.runtimeType}');
      throw _cantPick(AttachSource.library);
    } catch (e, st) {
      AppLog.e('attachment_repository', e, st);
      throw _cantPick(AttachSource.library);
    }
    if (picked.isEmpty) return null;
    final files = <PickedAttachment>[];
    final refused = <AttachRefusal>[];
    for (final x in picked) {
      final (photo, reason) = await _readPhoto(x.path, x.name);
      if (photo != null) {
        files.add(photo);
      } else {
        refused.add(AttachRefusal(x.name, reason ?? _unreadableReason));
      }
    }
    return PickedBatch(files, refused);
  }

  /// The document the person chose, checked against what the server accepts
  /// (type, size, and the first bytes) so a refusal comes before the upload.
  /// Null when they backed out. Throws [AttachmentException] otherwise.
  Future<PickedAttachment?> pickDocument() async {
    final PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: AttachmentKinds.documentExtensions,
      );
    } on Exception catch (e) {
      AppLog.w('attachment_repository', '${e.runtimeType}');
      throw const AttachmentException("The file picker isn't available.");
    } catch (e, st) {
      AppLog.e('attachment_repository', e, st);
      throw const AttachmentException("The file picker isn't available.");
    }
    if (picked == null) return null;
    final path = picked.path;
    if (path == null) {
      throw const AttachmentException(_onlyDocuments, isRetryable: false);
    }
    return _checkDocument(path, picked.name);
  }

  /// Several documents in one go. Null when they backed out; see [pickPhotos].
  Future<PickedBatch?> pickDocuments() async {
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: AttachmentKinds.documentExtensions,
      );
    } on Exception catch (e) {
      AppLog.w('attachment_repository', '${e.runtimeType}');
      throw const AttachmentException("The file picker isn't available.");
    } catch (e, st) {
      AppLog.e('attachment_repository', e, st);
      throw const AttachmentException("The file picker isn't available.");
    }
    if (picked.isEmpty) return null;
    final files = <PickedAttachment>[];
    final refused = <AttachRefusal>[];
    for (final f in picked) {
      final path = f.path;
      final (doc, reason) = path == null
          ? (null, _documentTypeReason)
          : await _readDocument(path, f.name, isPickerCopy: true);
      if (doc != null) {
        files.add(doc);
      } else {
        refused.add(AttachRefusal(f.name, reason ?? _unreadableReason));
      }
    }
    return PickedBatch(files, refused);
  }

  /// A file the app already holds (a previewed file, the log), checked by the
  /// same rules as a picked photo or document, so a share can never send what
  /// a chat would refuse (video, audio, svg, html, scripts, archives, old
  /// Office, a file that is not what its name says, too large). Throws [AttachmentException] with the reason.
  Future<PickedAttachment> describeFile(String path, String name) async {
    final file = File(path);
    final int length;
    final List<int> head;
    try {
      length = await file.length();
      head = await file.openRead(0, 8192).expand((b) => b).toList();
    } on FileSystemException {
      throw const AttachmentException(
        "That file couldn't be read.",
        isRetryable: false,
      );
    }
    final mime = lookupMimeType(name, headerBytes: head) ?? '';
    if (!_allowed.contains(mime)) return _checkDocument(path, name);
    if (length == 0) {
      throw const AttachmentException(
        "That photo couldn't be read.",
        isRetryable: false,
      );
    }
    return _checkedPhoto(
      PickedAttachment(
        kind: 'image',
        path: path,
        name: name,
        mime: mime,
        bytes: length,
        modifiedMs: await _modifiedOf(path),
      ),
    );
  }

  PickedAttachment _checkedPhoto(PickedAttachment photo) {
    if (photo.bytes > maxImageBytes) {
      throw AttachmentException(
        'That photo is larger than ${limitText('image')}.',
        isRetryable: false,
      );
    }
    return photo;
  }

  Future<int> _modifiedOf(String path) async {
    try {
      return (await File(path).lastModified()).millisecondsSinceEpoch;
    } on FileSystemException {
      return 0;
    }
  }

  /// A photo as the picker left it (a copy: its date says nothing). The
  /// reason is set when it is not a usable photo. Size is not judged here.
  Future<(PickedAttachment?, String?)> _readPhoto(
    String path,
    String name,
  ) async {
    final int length;
    final List<int> head;
    try {
      final file = File(path);
      length = await file.length();
      head = await file.openRead(0, 16).expand((b) => b).toList();
    } on FileSystemException {
      return (null, _unreadableReason);
    }
    final mime = lookupMimeType(path, headerBytes: head) ?? '';
    if (!_allowed.contains(mime)) return (null, _photoTypeReason);
    if (length == 0) return (null, _unreadableReason);
    return (
      PickedAttachment(
        kind: 'image',
        path: path,
        name: name,
        mime: mime,
        bytes: length,
      ),
      null,
    );
  }

  Future<PickedAttachment> _checkDocument(String path, String name) async {
    final (doc, reason) = await _readDocument(path, name);
    if (doc == null) {
      throw AttachmentException(
        reason == _documentTypeReason
            ? _onlyDocuments
            : reason == _unreadableReason
            ? "That file couldn't be read."
            : '"$name" ${reason ?? _unreadableReason}.',
        isRetryable: false,
      );
    }
    if (doc.bytes == 0) {
      throw const AttachmentException(
        "That file couldn't be read.",
        isRetryable: false,
      );
    }
    if (doc.bytes > maxDocumentBytes) {
      throw AttachmentException(
        'That file is larger than ${limitText('file')}.',
        isRetryable: false,
      );
    }
    return doc;
  }

  /// A document's type, readability and content, not its size: an empty or
  /// oversize file is returned for the caller to refuse in its own words.
  Future<(PickedAttachment?, String?)> _readDocument(
    String path,
    String name, {
    bool isPickerCopy = false,
  }) async {
    final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
    final kind = AttachmentKinds.documentOf(ext);
    if (kind == null) {
      return (null, AttachmentKinds.refusalOf(ext) ?? _documentTypeReason);
    }
    final file = File(path);
    final int length;
    final List<int> head;
    try {
      length = await file.length();
      head = await file.openRead(0, 8192).expand((b) => b).toList();
    } on FileSystemException {
      return (null, _unreadableReason);
    }
    if (length > 0 && length <= kind.maxBytes) {
      if (kind.check == ByteCheck.text) {
        final bool isText;
        try {
          isText = await AttachmentKinds.isPlainTextStream(file.openRead());
        } on FileSystemException {
          return (null, _unreadableReason);
        }
        if (!isText) return (null, _notTextReason);
      } else if (!AttachmentKinds.headFits(kind.check, head)) {
        return (null, "doesn't look like a real .$ext file");
      }
    }
    return (
      PickedAttachment(
        kind: kind.tagKind,
        path: path,
        name: name,
        mime: kind.mime,
        bytes: length,
        modifiedMs: isPickerCopy ? 0 : await _modifiedOf(path),
      ),
      null,
    );
  }

  /// Uploads with real progress (0 to 1). The part is named `file`; the
  /// server takes the first part that has a file name.
  Future<UploadedFile> upload(
    PickedAttachment image, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
  }) async {
    if (!AppConfig.isConfigured) {
      throw const AttachmentException('No server is set up for this build.');
    }
    if (image.bytes > limitOf(image.kind)) {
      throw AttachmentException(
        'That ${image.noun} is larger than ${limitText(image.kind)}.',
        isRetryable: false,
      );
    }
    final token = _session.token;
    final origin = AppConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    try {
      final response = await _dio.post<Object?>(
        '$origin${ApiEndpoints.uploadFromOrigin}',
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(
            image.path,
            filename: image.uploadName ?? image.name,
            contentType: DioMediaType.parse(image.mime),
          ),
        }),
        options: Options(
          headers: token == null ? null : {'Authorization': 'Bearer $token'},
          responseType: ResponseType.json,
        ),
        cancelToken: cancel,
        onSendProgress: (sent, total) {
          if (total > 0) onProgress((sent / total).clamp(0.0, 1.0));
        },
      );
      final data = response.data;
      final url = data is Map ? data['url'] : null;
      if (url is! String || !url.startsWith(ApiEndpoints.uploadsPrefix)) {
        throw const AttachmentException(
          'The server gave an unexpected answer. Try again.',
        );
      }
      return UploadedFile(
        url: url,
        type: data is Map && data['type'] is String
            ? data['type'] as String
            : image.mime,
      );
    } on DioException catch (e) {
      throw _fail(e, image.noun);
    }
  }

  /// The size rules again for the encrypted blob, which is [blobOverhead]
  /// bytes longer than the file. Throws when the blob would be refused.
  void checkBlobSize(PickedAttachment file) {
    final blob = file.bytes + blobOverhead;
    if (blob > maxBlobBytes || blob > limitOf(file.kind) + blobOverhead) {
      throw AttachmentException(
        'That ${file.noun} is larger than ${limitText(file.kind)}.',
        isRetryable: false,
      );
    }
  }

  /// The picked file's bytes, to be encrypted. Never leaves the phone as they are.
  Future<Uint8List> readBytes(PickedAttachment file) async {
    try {
      return await File(file.path).readAsBytes();
    } on FileSystemException {
      throw const AttachmentException(
        "That file couldn't be read.",
        isRetryable: false,
      );
    }
  }

  /// Uploads an encrypted blob as `attachment.e2e` of type [blobMime], with
  /// real progress. The answer's url is the blob's address.
  Future<UploadedFile> uploadBlob(
    Uint8List blob, {
    required void Function(double progress) onProgress,
    required CancelToken cancel,
    required bool isImage,
  }) async {
    if (!AppConfig.isConfigured) {
      throw const AttachmentException('No server is set up for this build.');
    }
    if (blob.length > maxBlobBytes) {
      throw const AttachmentException(tooLargeNotice, isRetryable: false);
    }
    final token = _session.token;
    final origin = AppConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    try {
      final response = await _dio.post<Object?>(
        '$origin${ApiEndpoints.uploadFromOrigin}',
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(
            blob,
            filename: _blobName,
            contentType: DioMediaType.parse(blobMime),
          ),
        }),
        options: Options(
          headers: token == null ? null : {'Authorization': 'Bearer $token'},
          responseType: ResponseType.json,
        ),
        cancelToken: cancel,
        onSendProgress: (sent, total) {
          if (total > 0) onProgress((sent / total).clamp(0.0, 1.0));
        },
      );
      final data = response.data;
      final url = data is Map ? data['url'] : null;
      if (url is! String ||
          !url.startsWith(ApiEndpoints.uploadsPrefix) ||
          !url.endsWith('.e2e')) {
        throw const AttachmentException(
          'The server gave an unexpected answer. Try again.',
        );
      }
      return UploadedFile(url: url, type: blobMime);
    } on DioException catch (e) {
      throw _fail(e, isImage ? 'photo' : 'file');
    }
  }

  AttachmentException _fail(DioException e, String noun) {
    if (e.type == DioExceptionType.cancel) {
      return const AttachmentException('Cancelled.');
    }
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final server = data is Map && data['error'] is String
        ? data['error'] as String
        : null;
    return switch (status) {
      401 => AttachmentException(
        server ?? 'Sign in again to send ${noun}s.',
        isRetryable: false,
      ),
      413 => AttachmentException(
        'That $noun is too large for the server to take.',
        isRetryable: false,
      ),
      415 => AttachmentException(
        server ?? "That kind of $noun can't be sent.",
        isRetryable: false,
      ),
      429 => const AttachmentException(
        'Too many uploads. Wait a minute and try again.',
      ),
      int s when s >= 500 => AttachmentException(
        "The server couldn't save the $noun. Try again.",
      ),
      _ => AttachmentException(
        "The $noun couldn't be uploaded. Check your connection and try again.",
      ),
    };
  }
}
