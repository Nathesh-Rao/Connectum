import 'package:dio/dio.dart' show CancelToken;

import 'package:connectum/data/models/models.dart';
import 'geocoder_service.dart';
import 'google_lookup.dart';

/// The searching of one picker: Google Places while it can be asked, else the
/// phone's geocoder. Typing shares one session token until a suggestion is
/// picked.
class PlaceSearch {
  PlaceSearch(this.geocoder);

  final GeocoderService geocoder;
  String? _token;
  CancelToken? _running;

  /// Up to [GeocoderService.maxResults] suggestions, preferring those near
  /// [near]. Null when the search could not be made. A search still running
  /// is cancelled.
  Future<List<PlaceSuggestion>?> suggest(String query, {GeoPlace? near}) async {
    cancel();
    final running = _running = CancelToken();
    final google = geocoder.google;
    if (google != null) {
      final answer = await google.suggest(
        query.trim(),
        sessionToken: _token ??= GoogleLookup.newSessionToken(),
        near: near,
        cancel: running,
      );
      if (answer != null) return answer.found;
    }
    if (running.isCancelled) return null;
    final found = await geocoder.search(query);
    return found == null
        ? null
        : [for (final place in found) PlaceSuggestion.of(place)];
  }

  /// The place of a picked suggestion; null when it could not be had.
  Future<GeoPlace?> pick(PlaceSuggestion suggestion) async {
    final held = suggestion.place;
    if (held != null) return held;
    final placeId = suggestion.placeId;
    final google = geocoder.google;
    if (placeId != null && google != null) {
      final token = _token ?? GoogleLookup.newSessionToken();
      _token = null;
      final answer = await google.details(placeId, sessionToken: token);
      if (answer != null) {
        final place = answer.place;
        if (place == null || place.hasAddress) return place;
        return place.withAddress(suggestion.fullText);
      }
    }
    final found = await geocoder.search(suggestion.fullText);
    return found?.firstOrNull?.withAddress(suggestion.fullText);
  }

  void cancel() => _running?.cancel();
}
