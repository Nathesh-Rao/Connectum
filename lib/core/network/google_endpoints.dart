/// Google's web services used by the location picker. They are not the
/// Connectum server (that is `ApiEndpoints`) and are called without any
/// Connectum token or header.
class GoogleEndpoints {
  GoogleEndpoints._();

  /// Places API (New).
  static const placesAutocomplete =
      'https://places.googleapis.com/v1/places:autocomplete';

  /// Places API (New), Place Details.
  static String placeDetails(String placeId) =>
      'https://places.googleapis.com/v1/places/${Uri.encodeComponent(placeId)}';

  /// Geocoding API.
  static const reverseGeocode =
      'https://maps.googleapis.com/maps/api/geocode/json';
}
