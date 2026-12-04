import 'package:flutter/widgets.dart';

import '../../../data/location/location_service.dart';
import '../../../data/ocr/ocr_documents.dart';
import '../../../data/repositories/ocr_repository.dart';

/// What a location field says when the position could not be had, and the
/// button that goes with it.
class LocationTexts {
  LocationTexts._();

  static String problem(LocationStatus status) => switch (status) {
    LocationStatus.denied => 'Location permission was not given.',
    LocationStatus.deniedForever =>
      'Location is blocked for Connectum. Allow it in Settings.',
    LocationStatus.serviceOff => 'Location services are off.',
    LocationStatus.timeout =>
      "Couldn't get your location in time. Try again, or pick it on the map.",
    _ => "Couldn't get your location. Try again, or pick it on the map.",
  };

  static String action(LocationStatus status) => switch (status) {
    LocationStatus.deniedForever => 'Open Settings',
    LocationStatus.serviceOff => 'Open location settings',
    _ => 'Retry',
  };

  static bool opensSettings(LocationStatus status) =>
      status == LocationStatus.deniedForever ||
      status == LocationStatus.serviceOff;

  static const approximate =
      'This is an approximate position. Change it on the map if needed.';
  static const noMap = 'Map unavailable (missing key)';
}

/// What any form field says that is not about a place.
class FormTexts {
  FormTexts._();

  static const readOnly = 'Read only';

  static const title = 'Forms';
  static const subtitle = 'Choose a form to fill in';
  static const close = 'Close';
  static const search = 'Search forms';
  static const recent = 'Recent';
  static const forms = 'Forms';
  static const unavailable = 'Not available on mobile yet';
  static const noResults = 'No forms found';
  static const empty = 'No forms available yet';
  static const emptyMessage = 'Forms you can fill show up here.';
  static const loadFailed = "We couldn't load your forms.";
  static const offline = 'You are offline';
  static const offlineMessage = 'Check your connection and try again.';
  static const retry = 'Retry';
  static const copyLink = 'Copy link';
  static const mySubmissions = 'My Submissions';

  static String formWord(int count) => count == 1 ? 'form' : 'forms';

  static String openForm(String name) => 'Open $name';

  static String unavailableForm(String name) =>
      '$name, not available on mobile';
}

/// "Fill from a document": the words of the web app and of the contract.
class OcrTexts {
  OcrTexts._();

  static const title = 'Fill from a document';
  static const hint = 'Take a photo or choose a file to fill this form.';
  static const reading = 'Reading the document…';
  static const preparing = 'Opening the document…';
  static const cancelReading = 'Cancel reading';
  static const takePhoto = 'Take a photo';
  static const fromGallery = 'Choose from gallery';
  static const chooseFile = 'Choose a file (PDF or image)';
  static const openSettings = 'Open Settings';

  static const reviewTitle = 'From your document';
  static const remembered =
      'Filled the way you mapped this kind of document before.';
  static const automatic = 'Matched what we could. Check each one.';
  static const nothingMatched =
      'Nothing matched by itself. Pick the text for each field.';
  static const noField = 'This form has no field a document can fill.';
  static const leaveEmpty = 'Leave empty';
  static const optionsNotLoaded = 'Options could not be loaded';
  static const rememberedGone =
      'The text used last time is not in this document.';

  /// Debug and profile builds only.
  static const diagnostics = 'Scan diagnostics';
  static const notRemembered =
      'Not remembered yet. Pick the text once and it will be remembered.';
  static String fills(String label) => 'Fills: $label';
  static const checkThis = 'Check this one.';
  static const unreadableText =
      'The text used last time could not be read this time.';
  static const searchText = 'Search the text';
  static const noText = 'No text matches';
  static const cancel = 'Cancel';

  static String replaces(String current) => 'Replaces $current';

  static const verify = 'Verify and release';

  static String others(int count) => 'Other fields ($count)';

  static String all(int count) => 'Fields ($count)';

  static String chooseFor(String caption) => 'Text for $caption';

  static const maxPiece = 70;

  /// A piece of the document as a choice shows it, on one line, cut as the
  /// web cuts it.
  static String clip(String text) {
    final line = text.replaceAll('\n', ' ');
    return line.length <= maxPiece
        ? line
        : '${line.characters.take(maxPiece - 3)}…';
  }

  static const noFile = 'There was no file.';
  static const tooLarge = 'That file is too large (10 MB at most).';
  static const noTextFound = 'No text could be found in that file.';
  static const unavailable = 'Document reading is not available right now.';
  static const unreadable = 'That file could not be read.';

  /// The server's own words; else the ones the contract gives for the code.
  static String of(OcrException e) => switch (e.problem) {
    OcrProblem.noFile => noFile,
    OcrProblem.tooLarge => tooLarge,
    OcrProblem.noText => noTextFound,
    _ when e.message.isNotEmpty => e.message,
    _ => switch (e.code) {
      'plugin_off' => 'Document reading is not switched on for you.',
      'rate_limited' => 'Too many scans; try again in a minute.',
      'too_large' => 'That file is too large.',
      'invalid' => unreadable,
      'bad_request' => "Couldn't read the file.",
      'ocr_busy' => 'Document reading is busy; try again in a moment.',
      _ => unavailable,
    },
  };

  static String ofPick(OcrPickProblem problem) => switch (problem) {
    OcrPickProblem.cameraDenied =>
      'Camera access is off for Connectum. Allow it in Settings.',
    OcrPickProblem.photosDenied =>
      'Photo access is off for Connectum. Allow it in Settings.',
    OcrPickProblem.unavailable => "That source isn't available.",
    OcrPickProblem.unreadable => unreadable,
    OcrPickProblem.empty => noFile,
    OcrPickProblem.tooLarge => tooLarge,
  };
}
