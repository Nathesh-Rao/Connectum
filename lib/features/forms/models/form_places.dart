import 'package:flutter/foundation.dart';

import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../../data/location/geocoder_service.dart';
import '../../../data/location/location_service.dart';

/// What a location field works with: the position, the addresses, the map and
/// the phone's maps app.
class FormPlaces {
  const FormPlaces({
    this.locations = const LocationService(),
    this.geocoder = const GeocoderService(),
    this.maps = const MapKit(),
    this.launcher = const LinkLauncher(),
  });

  final LocationService locations;
  final GeocoderService geocoder;
  final MapKit maps;
  final LinkLauncher launcher;

  /// The addresses that show [place] in a maps app, best first.
  static List<String> mapLinks(GeoPlace place, TargetPlatform platform) {
    final at = '${place.lat},${place.lng}';
    return [
      platform == TargetPlatform.iOS
          ? 'https://maps.apple.com/?ll=$at&q=$at'
          : 'geo:$at?q=$at',
      'https://www.google.com/maps/search/?api=1&query=$at',
    ];
  }
}
