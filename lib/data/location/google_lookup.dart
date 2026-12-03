import 'dart:math';
import 'dart:ui';

import 'package:dio/dio.dart' show CancelToken;

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'google_maps_api.dart';
import 'maps_access.dart';

enum GoogleService { places, geocoding }

/// Decides whether Google is asked, for the whole app run: only with a key,
/// never again for a service that refused (denied or over quota), and no more
/// often than the caps allow. A null answer means "use the phone's geocoder".
class GoogleLookup {
  GoogleLookup({
    GoogleMapsApi? api,
    MapsAccessGateway? access,
    String Function()? language,
    this.maxSuggestCalls = 200,
    this.maxDetailCalls = 40,
    this.maxReverseCalls = 100,
  }) : api = api ?? GoogleMapsApi(),
       access = access ?? MapsAccessGateway(),
       language = language ?? _deviceLanguage;

  static const _keptAddresses = 50;

  final GoogleMapsApi api;
  final MapsAccessGateway access;
  final String Function() language;
  final int maxSuggestCalls;
  final int maxDetailCalls;
  final int maxReverseCalls;

  final _refused = <GoogleService>{};
  final _addresses = <String, Future<({String? address})?>>{};
  int _suggestCalls = 0;
  int _detailCalls = 0;
  int _reverseCalls = 0;

  static String _deviceLanguage() =>
      PlatformDispatcher.instance.locale.toLanguageTag();

  bool isRefused(GoogleService service) => _refused.contains(service);

  /// A random version 4 UUID that groups one search with its Details call.
  static String newSessionToken() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// `found` is null when the search could not be made.
  Future<({List<PlaceSuggestion>? found})?> suggest(
    String input, {
    required String sessionToken,
    GeoPlace? near,
    CancelToken? cancel,
  }) async {
    final key = await _keyFor(GoogleService.places);
    if (key == null || _suggestCalls >= maxSuggestCalls) return null;
    if (cancel?.isCancelled ?? false) return (found: null);
    _suggestCalls++;
    final reply = await api.autocomplete(
      key,
      input: input,
      sessionToken: sessionToken,
      language: language(),
      near: near,
      cancel: cancel,
    );
    if (_isRefusal(GoogleService.places, reply)) return null;
    return (found: reply.value);
  }

  /// `place` is null when it could not be had.
  Future<({GeoPlace? place})?> details(
    String placeId, {
    required String sessionToken,
  }) async {
    final key = await _keyFor(GoogleService.places);
    if (key == null || _detailCalls >= maxDetailCalls) return null;
    _detailCalls++;
    final reply = await api.placeDetails(
      key,
      placeId: placeId,
      sessionToken: sessionToken,
      language: language(),
    );
    if (_isRefusal(GoogleService.places, reply)) return null;
    return (place: reply.value);
  }

  /// `address` is null when none could be had. One call per point: asking
  /// again for the same one shares the answer.
  Future<({String? address})?> addressOf(GeoPlace place) async {
    final at = '${place.lat},${place.lng}';
    final kept = _addresses[at];
    if (kept != null) return kept;
    if (_addresses.length >= _keptAddresses) _addresses.clear();
    var isWorthKeeping = false;
    final asked = _reverse(place, () => isWorthKeeping = true);
    _addresses[at] = asked;
    try {
      return await asked;
    } finally {
      if (!isWorthKeeping) _addresses.remove(at);
    }
  }

  Future<({String? address})?> _reverse(
    GeoPlace place,
    void Function() keep,
  ) async {
    final key = await _keyFor(GoogleService.geocoding);
    if (key == null || _reverseCalls >= maxReverseCalls) return null;
    _reverseCalls++;
    final reply = await api.reverse(key, place: place, language: language());
    if (_isRefusal(GoogleService.geocoding, reply)) return null;
    final address = reply.value;
    if (address != null) keep();
    return (address: address == null || address.isEmpty ? null : address);
  }

  Future<MapsAccess?> _keyFor(GoogleService service) async =>
      isRefused(service) ? null : await access.read();

  bool _isRefusal(GoogleService service, GoogleReply<Object?> reply) {
    if (!reply.isRefusal) return false;
    if (_refused.add(service)) {
      AppLog.w(
        'google_maps',
        '${service.name} refused (${reply.failure?.name}): using the device '
            'geocoder for the rest of this run',
      );
    }
    return true;
  }
}
