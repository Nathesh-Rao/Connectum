import '../../../data/location/location_service.dart';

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
