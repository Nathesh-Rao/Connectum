import 'package:flutter/material.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/location/geocoder_gateway.dart';
import 'package:connectum/data/location/geocoder_service.dart';
import 'package:connectum/data/location/location_gateway.dart';
import 'package:connectum/data/location/location_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/forms.dart';

/// A made-up place, a drawn map and no plugin: nothing here reads the phone.
class StudioPlaces {
  StudioPlaces._();

  static const address =
      '14 Harbour Walk, Old Town, Port Ellery, Westshire, 40012';

  static final place = GeoPlace.of(12.971599, 77.594566, address)!;

  static FormPlaces make() => const FormPlaces(
    locations: LocationService(gateway: _NoLocation()),
    geocoder: GeocoderService(gateway: _FixedGeocoder()),
    maps: StudioMaps(),
  );
}

class _NoLocation extends LocationGateway {
  const _NoLocation();

  @override
  Future<bool> isServiceOn() async => false;
}

class _FixedGeocoder extends GeocoderGateway {
  const _FixedGeocoder();

  @override
  Future<List<String?>> addressParts(double lat, double lng) async => const [
    StudioPlaces.address,
  ];
}

class StudioMaps extends MapKit {
  const StudioMaps();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Widget preview(GeoPlace place) => const Stack(
    fit: StackFit.expand,
    children: [
      CustomPaint(painter: _Streets()),
      Center(child: Icon(Icons.location_pin, color: AppColors.primary)),
    ],
  );

  @override
  Widget picker(MapPickerSpec spec) => const CustomPaint(painter: _Streets());
}

class _Streets extends CustomPainter {
  const _Streets();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.fill);
    final road = Paint()
      ..color = AppColors.white
      ..strokeWidth = AppSpacing.xs;
    for (var x = AppSpacing.xl; x < size.width; x += AppSpacing.checkBadge) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x - AppSpacing.xxl, size.height),
        road,
      );
    }
    for (var y = AppSpacing.lg; y < size.height; y += AppSpacing.checkBadge) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y + AppSpacing.md),
        road,
      );
    }
  }

  @override
  bool shouldRepaint(_Streets old) => false;
}
