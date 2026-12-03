import 'package:geocoding/geocoding.dart';

/// The only place the geocoding plugin (the phone's own geocoder) is used.
class GeocoderGateway {
  const GeocoderGateway();

  /// The parts of the address at a point, most local first; empty when the
  /// phone knows none.
  Future<List<String?>> addressParts(double lat, double lng) async {
    final found = await Geocoding().placemarkFromCoordinates(lat, lng);
    if (found.isEmpty) return const [];
    final p = found.first;
    return [
      p.name,
      p.street,
      p.subLocality,
      p.locality,
      p.administrativeArea,
      p.postalCode,
      p.country,
    ];
  }

  Future<List<({double lat, double lng})>> find(String query) async => [
    for (final l in await Geocoding().locationFromAddress(query))
      (lat: l.latitude, lng: l.longitude),
  ];
}
