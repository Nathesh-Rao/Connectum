import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectum/data/location/google_lookup.dart';
import 'package:connectum/data/location/google_maps_api.dart';
import 'package:connectum/data/location/maps_access.dart';
import 'package:dio/dio.dart';

const fakeKey = 'TEST-KEY-123';

const androidAccess = MapsAccess(
  key: fakeKey,
  androidPackage: 'com.agile.connectum',
  androidCert: 'AB12CD34',
);

const iosAccess = MapsAccess(key: fakeKey, iosBundleId: 'com.agile.connectum');

class FakeAccess extends MapsAccessGateway {
  FakeAccess([this.value = androidAccess]);

  final MapsAccess? value;

  @override
  Future<MapsAccess?> read() async => value;
}

class GoogleCall {
  GoogleCall(this.options, this.body);

  final RequestOptions options;
  final Map<String, dynamic>? body;

  String get url => options.uri.toString();

  String get kind => url.contains(':autocomplete')
      ? 'autocomplete'
      : url.contains('/geocode/')
      ? 'reverse'
      : 'details';
}

Map<String, dynamic> suggestionsBody(int count, {String prefix = 'Cafe'}) => {
  'suggestions': [
    for (var i = 0; i < count; i++)
      {
        'placePrediction': {
          'placeId': 'id$i',
          'text': {'text': '$prefix $i, Harbour Walk'},
          'structuredFormat': {
            'mainText': {'text': '$prefix $i'},
            'secondaryText': {'text': 'Harbour Walk'},
          },
        },
      },
  ],
};

Map<String, dynamic> detailsBody([
  String address = '14 Harbour Walk, Port Ellery',
]) => {
  'location': {'latitude': 11.5, 'longitude': 22.25},
  'formattedAddress': address,
};

Map<String, dynamic> reverseBody([String address = '9 Mill Lane, Oldtown']) => {
  'status': 'OK',
  'results': [
    {
      'formatted_address': 'X2F8+QR Oldtown',
      'types': ['plus_code'],
    },
    {
      'formatted_address': address,
      'types': ['street_address'],
    },
  ],
};

/// Answers Google's three calls from memory and keeps what was asked.
class FakeGoogle implements HttpClientAdapter {
  final calls = <GoogleCall>[];

  int status = 200;
  bool isOffline = false;

  /// What a kind of call answers, with [status].
  final bodies = <String, Object>{
    'autocomplete': suggestionsBody(2),
    'details': detailsBody(),
    'reverse': reverseBody(),
  };

  /// Held back until completed.
  Completer<void>? gate;

  List<GoogleCall> of(String kind) =>
      calls.where((c) => c.kind == kind).toList();

  late final api = GoogleMapsApi(dio: Dio()..httpClientAdapter = this);

  GoogleLookup lookup({
    MapsAccessGateway? access,
    int maxSuggestCalls = 200,
    int maxDetailCalls = 40,
    int maxReverseCalls = 100,
  }) => GoogleLookup(
    api: api,
    access: access ?? FakeAccess(),
    language: () => 'en-GB',
    maxSuggestCalls: maxSuggestCalls,
    maxDetailCalls: maxDetailCalls,
    maxReverseCalls: maxReverseCalls,
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = <int>[];
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
    }
    final call = GoogleCall(
      options,
      bytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
    calls.add(call);
    final held = gate?.future;
    if (held != null) await held;
    if (isOffline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return ResponseBody.fromString(
      jsonEncode(bodies[call.kind]),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
