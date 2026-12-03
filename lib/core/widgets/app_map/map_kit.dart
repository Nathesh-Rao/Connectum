import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/models/models.dart';

/// Sends the picker map to a place.
typedef MapMover = void Function(GeoPlace place);

/// What a map the person moves under a fixed pin reports.
class MapPickerSpec {
  const MapPickerSpec({
    required this.start,
    required this.onReady,
    required this.onMove,
    required this.onIdle,
    this.satellite,
  });

  /// Where it opens; the whole world when null.
  final GeoPlace? start;
  final ValueChanged<MapMover> onReady;
  final void Function(double lat, double lng) onMove;
  final VoidCallback onIdle;

  /// True while the satellite picture is asked for.
  final ValueListenable<bool>? satellite;
}

/// The only place the map plugin is used. A map is built only after
/// [isAvailable] answered true: without a key the platform SDK fails.
class MapKit {
  const MapKit();

  /// The middle of the world view a picker with no place opens on.
  static const worldLat = 20.0;
  static const worldLng = 0.0;
  static const _worldZoom = 1.0;
  static const _placeZoom = 16.0;
  static const _previewZoom = 15.0;

  /// Was a Google Maps key built into this app?
  Future<bool> isAvailable() => AppSettings.hasMapsKey();

  /// A small still map with a marker.
  Widget preview(GeoPlace place) {
    final at = _at(place);
    return IgnorePointer(
      child: GoogleMap(
        // A lite map does not follow its camera: a new place is a new map.
        key: ValueKey('${place.lat},${place.lng}'),
        initialCameraPosition: CameraPosition(target: at, zoom: _previewZoom),
        liteModeEnabled: defaultTargetPlatform == TargetPlatform.android,
        markers: {Marker(markerId: const MarkerId('place'), position: at)},
        zoomGesturesEnabled: false,
        scrollGesturesEnabled: false,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
        zoomControlsEnabled: false,
        mapToolbarEnabled: false,
        myLocationButtonEnabled: false,
        compassEnabled: false,
      ),
    );
  }

  Widget picker(MapPickerSpec spec) {
    final satellite = spec.satellite;
    if (satellite == null) return _pickerMap(spec, MapType.normal);
    return ValueListenableBuilder<bool>(
      valueListenable: satellite,
      builder: (context, isOn, _) =>
          _pickerMap(spec, isOn ? MapType.hybrid : MapType.normal),
    );
  }

  Widget _pickerMap(MapPickerSpec spec, MapType type) {
    final start = spec.start;
    return GoogleMap(
      mapType: type,
      initialCameraPosition: start == null
          ? const CameraPosition(
              target: LatLng(worldLat, worldLng),
              zoom: _worldZoom,
            )
          : CameraPosition(target: _at(start), zoom: _placeZoom),
      onMapCreated: (map) => spec.onReady(
        (place) => fireAndLog(
          'map',
          () => map.animateCamera(
            CameraUpdate.newLatLngZoom(_at(place), _placeZoom),
          ),
        ),
      ),
      onCameraMove: (c) => spec.onMove(c.target.latitude, c.target.longitude),
      onCameraIdle: spec.onIdle,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    );
  }

  static LatLng _at(GeoPlace p) => LatLng(p.lat.toDouble(), p.lng.toDouble());
}
