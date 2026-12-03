import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'geocoder_gateway.dart';
import 'google_lookup.dart';
import 'place_search.dart';

/// Addresses, best effort: Google's when [google] can be asked, else from the
/// phone's geocoder. Neither a query nor a result is ever logged (a platform
/// error may quote them, so only its type is).
class GeocoderService {
  const GeocoderService({
    this.gateway = const GeocoderGateway(),
    this.limit = const Duration(seconds: 10),
    this.google,
  });

  static const maxResults = 5;

  final GeocoderGateway gateway;
  final Duration limit;

  /// Null where only the phone's geocoder is used.
  final GoogleLookup? google;

  PlaceSearch newSearch() => PlaceSearch(this);

  /// Null when no address could be had.
  Future<String?> addressOf(GeoPlace place) async {
    final answer = await google?.addressOf(place);
    return answer != null ? answer.address : _deviceAddressOf(place);
  }

  Future<String?> _deviceAddressOf(GeoPlace place) async {
    try {
      final parts = await gateway
          .addressParts(place.lat.toDouble(), place.lng.toDouble())
          .timeout(limit);
      final text = join(parts);
      return text.isEmpty ? null : text;
    } catch (e) {
      AppLog.w('geocoder', 'address lookup failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Up to [maxResults] places the phone's geocoder finds for a typed
  /// address, each with its own address when it has one. Null when the search
  /// could not be made.
  Future<List<GeoPlace>?> search(String query) async {
    final List<({double lat, double lng})> found;
    try {
      found = await gateway.find(query.trim()).timeout(limit);
    } catch (e) {
      AppLog.w('geocoder', 'search failed: ${e.runtimeType}');
      return null;
    }
    final places = [
      for (final p in found.take(maxResults)) ?GeoPlace.of(p.lat, p.lng),
    ];
    return Future.wait([
      for (final p in places)
        _deviceAddressOf(p).then((a) => a == null ? p : p.withAddress(a)),
    ]);
  }

  /// One line from the parts: empty ones and repeats (also a part another
  /// one already says) are left out.
  static String join(List<String?> parts) {
    final kept = <String>[];
    for (final raw in parts) {
      final part = GeoPlace.cleanAddress(raw ?? '');
      if (part.isEmpty) continue;
      final lower = part.toLowerCase();
      if (kept.any((k) => k.toLowerCase().contains(lower))) continue;
      kept.removeWhere((k) => lower.contains(k.toLowerCase()));
      kept.add(part);
    }
    return GeoPlace.cleanAddress(kept.join(', '));
  }
}
