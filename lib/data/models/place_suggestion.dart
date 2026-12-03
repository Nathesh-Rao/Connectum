import 'geo_place.dart';

/// One line of a place search. A Google suggestion has a [placeId] and gets
/// its point when it is picked; a result of the phone's geocoder already has
/// its [place]. Never log one.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.title,
    this.detail = '',
    this.placeId,
    this.place,
  });

  /// The first part of the address on top, the rest under it.
  factory PlaceSuggestion.of(GeoPlace place) {
    final shown = place.shown;
    final cut = place.hasAddress ? shown.indexOf(', ') : -1;
    return PlaceSuggestion(
      title: cut < 0 ? shown : shown.substring(0, cut),
      detail: cut < 0 ? '' : shown.substring(cut + 2),
      place: place,
    );
  }

  final String title;
  final String detail;
  final String? placeId;
  final GeoPlace? place;

  bool get isFromGoogle => placeId != null;

  String get fullText => detail.isEmpty ? title : '$title, $detail';
}
