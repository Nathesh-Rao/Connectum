import '../repositories/attachment_repository.dart';

/// What the photo editor hands back: an edited copy of the photo, or the
/// wish to go back to the picked file (the person reset every edit).
class PhotoEditResult {
  const PhotoEditResult.edited(PickedAttachment this.file);

  const PhotoEditResult.restore() : file = null;

  final PickedAttachment? file;

  bool get isRestore => file == null;
}
