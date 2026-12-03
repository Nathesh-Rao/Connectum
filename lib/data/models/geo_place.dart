import 'dart:convert';
import 'dart:math';

/// The value of a `location` field: `{lat, lng, address?}`. The coordinates
/// are numbers on the earth; the address is optional text, cleaned and cut
/// the way the server does it (`sd_place`). Never log one.
class GeoPlace {
  const GeoPlace._(this.lat, this.lng, this.address);

  /// The longest address the server keeps, in code points.
  static const maxAddress = 300;

  final num lat;
  final num lng;

  /// Empty when there is none.
  final String address;

  /// Null when the numbers are not a point on the earth.
  static GeoPlace? of(num? lat, num? lng, [Object? address]) {
    if (lat == null || lng == null) return null;
    if (!lat.isFinite || !lng.isFinite) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return GeoPlace._(lat, lng, address is String ? cleanAddress(address) : '');
  }

  /// A held or saved value: a map, a map as JSON text, or "lat, lng".
  static GeoPlace? tryParse(Object? v) {
    if (v is Map) return of(_number(v['lat']), _number(v['lng']), v['address']);
    if (v is! String) return null;
    final text = v.trim();
    if (text.startsWith('{')) {
      try {
        final decoded = jsonDecode(text);
        return decoded is Map ? tryParse(decoded) : null;
      } on FormatException {
        return null;
      }
    }
    final parts = text.split(',');
    if (parts.length != 2) return null;
    return of(_number(parts[0]), _number(parts[1]));
  }

  static num? _number(Object? v) => v is num
      ? v
      : v is String
      ? num.tryParse(v.trim())
      : null;

  /// Control characters become spaces, whitespace is squeezed and trimmed,
  /// and the text is cut at [maxAddress] code points.
  static String cleanAddress(String raw) {
    final text = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.runes.length <= maxAddress
        ? text
        : String.fromCharCodes(text.runes.take(maxAddress));
  }

  bool get hasAddress => address.isNotEmpty;

  /// "12.918567, 77.574457".
  String get coordinates =>
      '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';

  /// The address, else the coordinates.
  String get shown => hasAddress ? address : coordinates;

  bool isSamePoint(GeoPlace other) => lat == other.lat && lng == other.lng;

  /// Within [degrees] of [other] (the default is about a metre): a map camera
  /// does not come to rest on the exact numbers it was sent to.
  bool isNear(GeoPlace other, [double degrees = 0.00001]) =>
      (lat - other.lat).abs() <= degrees && (lng - other.lng).abs() <= degrees;

  /// The distance over the ground.
  double metresTo(GeoPlace other) {
    const earthRadius = 6371000.0;
    double rad(num degrees) => degrees * pi / 180;
    final h =
        pow(sin(rad(other.lat - lat) / 2), 2) +
        cos(rad(lat)) *
            cos(rad(other.lat)) *
            pow(sin(rad(other.lng - lng) / 2), 2);
    return 2 * earthRadius * asin(min(1, sqrt(h)));
  }

  GeoPlace withAddress(String value) =>
      GeoPlace._(lat, lng, cleanAddress(value));

  /// What is held and sent.
  Map<String, dynamic> toValue() => {
    'lat': lat,
    'lng': lng,
    if (hasAddress) 'address': address,
  };
}
