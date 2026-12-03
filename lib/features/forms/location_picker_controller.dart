import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import '../../data/location/location_service.dart';
import 'models/form_places.dart';

/// "Pick on map": the map moves under a fixed pin, or a searched address or
/// the person's position moves the map. [point] is what Confirm gives back;
/// its address follows when the geocoder has one.
class LocationPickerController extends GetxController {
  LocationPickerController({required this.places, this.initial});

  static const lookupDelay = Duration(milliseconds: 600);
  static const searchDelay = Duration(milliseconds: 300);
  static const minQuery = 3;

  /// A pin that moved less than this (metres) keeps the address it has.
  static const sameSpot = 20.0;

  static const noResults = 'No results';
  static const unavailable =
      'Search unavailable. Check the connection and try again.';

  /// How far (degrees) the camera may rest from the world view's middle and
  /// still count as not moved.
  static const _untouched = 0.001;

  final FormPlaces places;
  final GeoPlace? initial;

  final searchText = TextEditingController();
  final point = Rxn<GeoPlace>();
  final isLookingUp = false.obs;

  /// Null while it is being asked.
  final isMapAvailable = Rxn<bool>();
  final results = <PlaceSuggestion>[].obs;
  final isSearching = false.obs;
  final searchMessage = RxnString();
  final isLocating = false.obs;

  /// The camera is on its way: the pin is lifted until it rests.
  final isMoving = false.obs;

  /// The satellite picture instead of the drawn map.
  final isSatellite = ValueNotifier<bool>(false);
  final problem = Rxn<LocationStatus>();

  MapMover? _move;
  GeoPlace? _waitingMove;
  GeoPlace? _camera;

  /// Where the map was last sent: coming to rest there changes nothing.
  GeoPlace? _target;
  Timer? _lookupTimer;
  Timer? _searchTimer;
  int _lookupRun = 0;
  int _searchRun = 0;
  bool _isPicking = false;
  bool _isDisposed = false;
  late final _places = places.geocoder.newSearch();

  /// Waiting for the delay, and for the camera to rest.
  GeoPlace? _due;

  /// The point last asked about and, once it came, what was answered.
  GeoPlace? _asked;
  String? _answer;
  bool _isAnswered = false;

  @override
  void onInit() {
    super.onInit();
    fireAndLog('location_picker', () async {
      final isAvailable = await places.maps.isAvailable();
      if (!_isDisposed) isMapAvailable.value = isAvailable;
    });
    final start = initial;
    if (start != null) {
      point.value = start;
      if (!start.hasAddress) _lookUp(start);
    } else {
      fireAndLog('location_picker', () async {
        final here = await places.locations.currentIfAllowed();
        if (!_isDisposed && here != null && point.value == null) _goTo(here);
      });
    }
  }

  /// Made once: the map is told where to start, later moves are sent to it.
  late final mapSpec = MapPickerSpec(
    start: initial,
    onReady: onMapReady,
    onMove: onMapMove,
    onIdle: onMapIdle,
    satellite: isSatellite,
  );

  void onMapReady(MapMover move) {
    _move = move;
    final waiting = _waitingMove;
    _waitingMove = null;
    if (waiting != null) move(waiting);
  }

  void onMapMove(double lat, double lng) {
    if (!_isDisposed) isMoving.value = true;
    _camera = GeoPlace.of(lat, lng) ?? _camera;
    // Nothing is asked while the map moves.
    _lookupTimer?.cancel();
  }

  void onMapIdle() {
    if (!_isDisposed) isMoving.value = false;
    final at = _camera;
    if (_isDisposed || at == null) return;
    final target = _target;
    final held = point.value;
    if (target != null && at.isNear(target) ||
        held != null && at.isNear(held) ||
        _isWorldView(at)) {
      if (_due != null) _startTimer();
      return;
    }
    _target = null;
    problem.value = null;
    point.value = at;
    _lookUp(at);
  }

  /// The world view at rest is not a choice.
  bool _isWorldView(GeoPlace at) =>
      initial == null &&
      at.isNear(GeoPlace.of(MapKit.worldLat, MapKit.worldLng)!, _untouched);

  /// What a search prefers: the middle of the map, once it means something.
  GeoPlace? get _searchCentre {
    final camera = _camera;
    return camera != null && !_isWorldView(camera) ? camera : point.value;
  }

  /// Puts the pin on [place] and sends the map there.
  void _goTo(GeoPlace place) {
    _target = place;
    point.value = place;
    final move = _move;
    if (move == null) {
      _waitingMove = place;
    } else {
      move(place);
    }
    if (place.hasAddress) {
      _stopLookUp();
      _asked = place;
      _answer = place.address;
      _isAnswered = true;
    } else {
      _lookUp(place);
    }
  }

  void _stopLookUp() {
    _lookupTimer?.cancel();
    _lookupRun++;
    _due = null;
    _asked = null;
    _answer = null;
    _isAnswered = false;
    isLookingUp.value = false;
  }

  void _lookUp(GeoPlace place) {
    final asked = _asked;
    if (asked != null && asked.metresTo(place) < sameSpot) {
      _lookupTimer?.cancel();
      _due = null;
      // One still on its way is applied to the pin when it arrives.
      final answer = _answer;
      if (_isAnswered && answer != null) {
        point.value = place.withAddress(answer);
      }
      return;
    }
    _stopLookUp();
    _due = place;
    isLookingUp.value = true;
    _startTimer();
  }

  void _startTimer() {
    _lookupTimer?.cancel();
    _lookupTimer = Timer(
      lookupDelay,
      () => fireAndLog('location_picker', _ask),
    );
  }

  Future<void> _ask() async {
    final place = _due;
    if (place == null) return;
    _due = null;
    _asked = place;
    final run = ++_lookupRun;
    final address = await places.geocoder.addressOf(place);
    if (_isDisposed || run != _lookupRun) return;
    isLookingUp.value = false;
    _answer = address;
    _isAnswered = true;
    final held = point.value;
    if (address != null &&
        held != null &&
        !held.hasAddress &&
        held.metresTo(place) < sameSpot) {
      point.value = held.withAddress(address);
    }
  }

  void onQuery(String text) {
    _searchTimer?.cancel();
    _places.cancel();
    final run = ++_searchRun;
    isSearching.value = false;
    searchMessage.value = null;
    if (text.trim().length < minQuery) {
      results.clear();
      return;
    }
    _searchTimer = Timer(
      searchDelay,
      () => fireAndLog('location_picker', () => _search(text, run)),
    );
  }

  Future<void> _search(String text, int run) async {
    isSearching.value = true;
    List<PlaceSuggestion>? found;
    try {
      found = await _places.suggest(text, near: _searchCentre);
    } finally {
      if (!_isDisposed && run == _searchRun) {
        isSearching.value = false;
        results.assignAll(found ?? const []);
        searchMessage.value = found == null
            ? unavailable
            : found.isEmpty
            ? noResults
            : null;
      }
    }
  }

  /// A tapped result: the map goes to it. A second tap while its place is
  /// being fetched does nothing, so it is fetched once.
  Future<void> select(PlaceSuggestion suggestion) async {
    if (_isPicking) return;
    _isPicking = true;
    _searchTimer?.cancel();
    _places.cancel();
    final run = ++_searchRun;
    searchMessage.value = null;
    isSearching.value = suggestion.place == null;
    GeoPlace? place;
    try {
      place = suggestion.place ?? await _places.pick(suggestion);
    } finally {
      _isPicking = false;
      if (!_isDisposed && run == _searchRun) {
        isSearching.value = false;
        if (place == null) searchMessage.value = unavailable;
      }
    }
    if (_isDisposed || run != _searchRun || place == null) return;
    results.clear();
    problem.value = null;
    searchText.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _goTo(place);
  }

  Future<void> locate({required Future<bool> Function() explain}) async {
    if (isLocating.value) return;
    isLocating.value = true;
    problem.value = null;
    try {
      final fix = await places.locations.current(explain: explain);
      if (_isDisposed) return;
      final here = fix.place;
      if (here != null) {
        _goTo(here);
      } else if (fix.status != LocationStatus.declined) {
        problem.value = fix.status;
      }
    } finally {
      if (!_isDisposed) isLocating.value = false;
    }
  }

  @override
  void onClose() {
    _isDisposed = true;
    _lookupTimer?.cancel();
    _searchTimer?.cancel();
    _places.cancel();
    searchText.dispose();
    isSatellite.dispose();
    super.onClose();
  }
}
