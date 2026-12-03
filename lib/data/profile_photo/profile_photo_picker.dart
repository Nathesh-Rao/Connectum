import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/log/app_log.dart';
import 'profile_photo_preparer.dart';

enum PhotoSource { camera, gallery }

enum PhotoPickError { cameraDenied, libraryDenied, unavailable, unreadable }

class PhotoPickException implements Exception {
  const PhotoPickException(this.error, this.message);

  /// A photo that could not be loaded, downloaded or decoded.
  static const unusable = PhotoPickException(
    PhotoPickError.unreadable,
    "Couldn't use that photo, try another one.",
  );

  final PhotoPickError error;
  final String message;

  @override
  String toString() => message;
}

/// Where a profile picture comes from: the camera or the photo library.
abstract class ProfilePhotoPicker {
  /// The chosen picture's bytes, or null when the person backed out. Throws
  /// [PhotoPickException].
  Future<Uint8List?> pick(PhotoSource source);
}

class ImageProfilePhotoPicker implements ProfilePhotoPicker {
  ImageProfilePhotoPicker();

  final _picker = ImagePicker();

  @override
  Future<Uint8List?> pick(PhotoSource source) async {
    try {
      // The size limit and quality make the plugin re-encode as JPEG, which
      // also turns an iPhone HEIC into one. Without full metadata the library
      // needs no photo permission.
      final file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 90,
        maxWidth: ProfilePhotoPreparer.maxSide.toDouble(),
        maxHeight: ProfilePhotoPreparer.maxSide.toDouble(),
        preferredCameraDevice: CameraDevice.front,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } on PlatformException catch (e) {
      AppLog.w('profile_photo', 'pick failed: ${e.code}');
      // A second request replaced this one: nothing to tell.
      if (e.code == 'multiple_request') return null;
      throw fromPlatform(e, source);
    } catch (e) {
      AppLog.w('profile_photo', 'pick failed: ${e.runtimeType}');
      throw PhotoPickException.unusable;
    }
  }

  /// A refused permission, an unavailable source or an unusable photo, in
  /// words.
  static PhotoPickException fromPlatform(
    PlatformException e,
    PhotoSource source,
  ) => switch (e.code) {
    'camera_access_denied' ||
    'camera_access_restricted' => const PhotoPickException(
      PhotoPickError.cameraDenied,
      'Camera access is off for Connectum.',
    ),
    'photo_access_denied' ||
    'photo_access_restricted' => const PhotoPickException(
      PhotoPickError.libraryDenied,
      'Photo access is off for Connectum.',
    ),
    // iOS: the photo's data could not be loaded (an iCloud download failed).
    'invalid_image' => PhotoPickException.unusable,
    _ => PhotoPickException(
      PhotoPickError.unavailable,
      source == PhotoSource.camera
          ? "The camera isn't available."
          : "The photo library isn't available.",
    ),
  };
}

/// For the demo and tests: hands back a fixed picture, or throws.
class FakeProfilePhotoPicker implements ProfilePhotoPicker {
  FakeProfilePhotoPicker({this.bytes, this.error, this.backsOut = false});

  Uint8List? bytes;
  PhotoPickException? error;
  bool backsOut;
  final picked = <PhotoSource>[];

  @override
  Future<Uint8List?> pick(PhotoSource source) async {
    picked.add(source);
    final e = error;
    if (e != null) throw e;
    if (backsOut) return null;
    return bytes;
  }
}
