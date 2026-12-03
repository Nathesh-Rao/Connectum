import 'dart:async';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/location/geocoder_service.dart';
import 'package:connectum/data/location/google_lookup.dart';
import 'package:connectum/data/location/google_maps_api.dart';
import 'package:connectum/data/location/maps_access.dart';
import 'package:connectum/data/models/models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/google_fakes.dart';
import '../support/location_fakes.dart';

final _here = GeoPlace.of(12.918567, 77.574457)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGoogle google;
  late FakeGeocoderGateway device;
  late List<String> logs;

  setUp(() {
    google = FakeGoogle();
    device = FakeGeocoderGateway()..found = [(lat: 1.0, lng: 2.0)];
    logs = [];
    AppLog.sink = logs.add;
    addTearDown(() => AppLog.sink = null);
  });

  GeocoderService service([GoogleLookup? lookup]) =>
      GeocoderService(gateway: device, google: lookup ?? google.lookup());

  group('client', () {
    test(
      'autocomplete: five at most, two lines, token, bias, language',
      () async {
        google.bodies['autocomplete'] = suggestionsBody(9);
        final reply = await google.api.autocomplete(
          androidAccess,
          input: 'cafe',
          sessionToken: 't-1',
          language: 'en-GB',
          near: _here,
        );
        expect(reply.value, hasLength(5));
        expect(reply.value!.first.title, 'Cafe 0');
        expect(reply.value!.first.detail, 'Harbour Walk');
        expect(reply.value!.first.placeId, 'id0');
        final call = google.calls.single;
        expect(call.options.method, 'POST');
        expect(
          call.url,
          'https://places.googleapis.com/v1/places:autocomplete',
        );
        expect(call.body, {
          'input': 'cafe',
          'sessionToken': 't-1',
          'languageCode': 'en-GB',
          'locationBias': {
            'circle': {
              'center': {'latitude': _here.lat, 'longitude': _here.lng},
              'radius': GoogleMapsApi.biasRadius,
            },
          },
        });
      },
    );

    test(
      'details ask only for the point and the address, cut at 300',
      () async {
        google.bodies['details'] = detailsBody('a' * 400);
        final reply = await google.api.placeDetails(
          androidAccess,
          placeId: 'abc/1',
          sessionToken: 't-1',
          language: 'en',
        );
        expect(reply.value!.lat, 11.5);
        expect(reply.value!.address, hasLength(GeoPlace.maxAddress));
        final call = google.calls.single;
        expect(call.options.method, 'GET');
        expect(call.options.uri.path, '/v1/places/abc%2F1');
        expect(call.options.uri.queryParameters['sessionToken'], 't-1');
        expect(
          call.options.headers['X-Goog-FieldMask'],
          'location,formattedAddress',
        );
      },
    );

    test(
      'reverse: skips a plus code; nothing found is not a failure',
      () async {
        final reply = await google.api.reverse(
          androidAccess,
          place: _here,
          language: 'en',
        );
        expect(reply.value, '9 Mill Lane, Oldtown');
        final query = google.calls.single.options.uri.queryParameters;
        expect(query['latlng'], '${_here.lat},${_here.lng}');
        expect(query['key'], fakeKey);
        google.bodies['reverse'] = {'status': 'ZERO_RESULTS', 'results': []};
        final none = await google.api.reverse(
          androidAccess,
          place: _here,
          language: 'en',
        );
        expect(none.value, '');
      },
    );

    for (final (access, expected, absent) in [
      (
        androidAccess,
        {
          'X-Android-Package': 'com.agile.connectum',
          'X-Android-Cert': 'AB12CD34',
        },
        ['X-Ios-Bundle-Identifier'],
      ),
      (
        iosAccess,
        {'X-Ios-Bundle-Identifier': 'com.agile.connectum'},
        ['X-Android-Package', 'X-Android-Cert'],
      ),
    ]) {
      test('headers: ${expected.keys.first}, nothing of Connectum', () async {
        await google.api.autocomplete(
          access,
          input: 'cafe',
          sessionToken: 't',
          language: 'en',
        );
        await google.api.placeDetails(
          access,
          placeId: 'a',
          sessionToken: 't',
          language: 'en',
        );
        await google.api.reverse(access, place: _here, language: 'en');
        expect(google.calls, hasLength(3));
        for (final call in google.calls) {
          final headers = call.options.headers;
          expect(headers['X-Goog-Api-Key'], fakeKey);
          for (final e in expected.entries) {
            expect(headers[e.key], e.value);
          }
          for (final name in [...absent, 'Authorization', 'authorization']) {
            expect(headers.containsKey(name), isFalse, reason: name);
          }
          expect(
            headers.keys.map((k) => k.toLowerCase()),
            isNot(contains('cookie')),
          );
          expect(call.url, isNot(contains('connectum.app/')));
        }
        expect(google.api.dio.interceptors.length, lessThanOrEqualTo(1));
      });
    }

    test('errors become a kind of failure', () async {
      Future<GoogleFailure?> of(
        int status,
        Object body, [
        String kind = 'autocomplete',
      ]) async {
        google
          ..status = status
          ..bodies[kind] = body;
        final reply = kind == 'reverse'
            ? await google.api.reverse(
                androidAccess,
                place: _here,
                language: 'en',
              )
            : await google.api.autocomplete(
                androidAccess,
                input: 'cafe',
                sessionToken: 't',
                language: 'en',
              );
        return reply.failure;
      }

      Map<String, Object> error(String status, [String? reason]) => {
        'error': {
          'status': status,
          if (reason != null)
            'details': [
              {'reason': reason},
            ],
        },
      };

      expect(await of(403, error('PERMISSION_DENIED')), GoogleFailure.denied);
      expect(
        await of(400, error('INVALID_ARGUMENT', 'API_KEY_INVALID')),
        GoogleFailure.denied,
      );
      expect(await of(429, error('RESOURCE_EXHAUSTED')), GoogleFailure.quota);
      expect(await of(400, error('INVALID_ARGUMENT')), GoogleFailure.other);
      expect(await of(500, 'broken'), GoogleFailure.other);
      expect(
        await of(200, {'status': 'REQUEST_DENIED'}, 'reverse'),
        GoogleFailure.denied,
      );
      expect(
        await of(200, {'status': 'OVER_QUERY_LIMIT'}, 'reverse'),
        GoogleFailure.quota,
      );
      expect(
        await of(200, {'status': 'UNKNOWN_ERROR'}, 'reverse'),
        GoogleFailure.other,
      );
      google.isOffline = true;
      expect(await of(200, {}), GoogleFailure.network);
    });
  });

  group('key', () {
    test('read from the native channel once and kept', () async {
      const channel = MethodChannel('test/device');
      var reads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'mapsAccess');
            reads++;
            return {'key': ' k ', 'package': 'p', 'certSha1': 'AA'};
          });
      final gateway = MapsAccessGateway(channel: channel);
      final first = await gateway.read();
      expect(identical(first, await gateway.read()), isTrue);
      expect(reads, 1);
      expect(first!.key, 'k');
      expect(first.identityHeaders, {
        'X-Android-Package': 'p',
        'X-Android-Cert': 'AA',
      });
      expect('$first', isNot(contains('k ')));
    });

    test('without a key Google is off and the phone is asked', () async {
      expect(MapsAccess.tryParse({'key': ''}), isNull);
      expect(MapsAccess.tryParse(null), isNull);
      final s = service(google.lookup(access: FakeAccess(null)));
      final found = await s.newSearch().suggest('harbour');
      expect(found!.single.place!.lat, 1);
      expect(await s.addressOf(_here), fakeAddress);
      expect(google.calls, isEmpty);
    });
  });

  group('session token', () {
    test('shared while typing, sent with one Details call, then new', () async {
      final search = service().newSearch();
      await search.suggest('har');
      final found = await search.suggest('harb');
      final place = await search.pick(found!.first);
      expect(place!.address, '14 Harbour Walk, Port Ellery');
      await search.suggest('mill');
      final tokens = [
        google.calls[0].body!['sessionToken'],
        google.calls[1].body!['sessionToken'],
        google.calls[2].options.uri.queryParameters['sessionToken'],
        google.calls[3].body!['sessionToken'],
      ];
      expect(tokens[0], tokens[1]);
      expect(tokens[1], tokens[2]);
      expect(tokens[3], isNot(tokens[0]));
      expect(google.of('details'), hasLength(1));
      expect(
        GoogleLookup.newSessionToken(),
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('a search still running is cancelled', () async {
      final search = service().newSearch();
      google.gate = Completer<void>();
      final first = search.suggest('har');
      await pumpEventQueue();
      final gate = google.gate!;
      google.gate = null;
      final second = await search.suggest('harb');
      expect(await first, isNull);
      expect(second, hasLength(2));
      gate.complete();
    });
  });

  group('fallback', () {
    test('a refused search uses the phone and is not tried again', () async {
      google
        ..status = 403
        ..bodies['autocomplete'] = {
          'error': {'status': 'PERMISSION_DENIED'},
        };
      final lookup = google.lookup();
      final s = service(lookup);
      expect((await s.newSearch().suggest('har'))!.single.place!.lat, 1);
      expect((await s.newSearch().suggest('mill'))!.single.place!.lat, 1);
      expect(google.calls, hasLength(1));
      expect(lookup.isRefused(GoogleService.places), isTrue);
      expect(lookup.isRefused(GoogleService.geocoding), isFalse);
      expect(
        logs.where((l) => l.contains('places refused (denied)')),
        hasLength(1),
      );
    });

    test(
      'a refused or over-quota lookup uses the phone from then on',
      () async {
        google.bodies['reverse'] = {'status': 'OVER_DAILY_LIMIT'};
        final s = service();
        expect(await s.addressOf(_here), fakeAddress);
        expect(await s.addressOf(GeoPlace.of(1, 1)!), fakeAddress);
        expect(google.calls, hasLength(1));
        expect(device.lookups, 2);
      },
    );

    test('a dead phone geocoder after a refusal is unavailable', () async {
      google.status = 429;
      device.isFailing = true;
      expect(await service().newSearch().suggest('har'), isNull);
    });

    test('no network: unavailable, no address, Google asked again', () async {
      google.isOffline = true;
      final s = service();
      expect(await s.newSearch().suggest('har'), isNull);
      expect(await s.addressOf(_here), isNull);
      expect(device.lookups, 0);
      google.isOffline = false;
      expect(await s.newSearch().suggest('har'), hasLength(2));
      expect(await s.addressOf(_here), '9 Mill Lane, Oldtown');
    });

    test('a refused Details call finds the place with the phone', () async {
      final search = service().newSearch();
      final found = await search.suggest('har');
      google
        ..status = 403
        ..bodies['details'] = {};
      final place = await search.pick(found!.first);
      expect(place!.lat, 1);
      expect(place.address, 'Cafe 0, Harbour Walk');
    });
  });

  group('cost', () {
    test('one call per point, shared while on its way and kept', () async {
      final s = service();
      final both = await Future.wait([s.addressOf(_here), s.addressOf(_here)]);
      expect(both, ['9 Mill Lane, Oldtown', '9 Mill Lane, Oldtown']);
      await s.addressOf(_here);
      expect(google.calls, hasLength(1));
    });

    test('past the caps the phone is used', () async {
      final s = service(
        google.lookup(
          maxSuggestCalls: 1,
          maxDetailCalls: 0,
          maxReverseCalls: 1,
        ),
      );
      final search = s.newSearch();
      final found = await search.suggest('har');
      expect((await search.pick(found!.first))!.lat, 1);
      expect((await search.suggest('harb'))!.single.place, isNotNull);
      await s.addressOf(_here);
      expect(await s.addressOf(GeoPlace.of(1, 1)!), fakeAddress);
      expect(google.calls.map((c) => c.kind), ['autocomplete', 'reverse']);
    });
  });

  test('no key, query, address or coordinate in any log', () async {
    final s = service();
    final search = s.newSearch();
    final found = await search.suggest('secretquery');
    await search.pick(found!.first);
    await s.addressOf(_here);
    google.isOffline = true;
    await search.suggest('secretquery');
    await s.addressOf(GeoPlace.of(33.333333, 44.444444)!);
    google
      ..isOffline = false
      ..status = 403;
    await s.addressOf(GeoPlace.of(55.555555, 66.666666)!);
    await search.suggest('secretquery');
    expect(logs, isNotEmpty);
    final all = logs.join('\n');
    for (final secret in [
      fakeKey,
      'secretquery',
      '12.918567',
      '33.333333',
      '55.555555',
      '11.5',
      'Mill Lane',
      'Harbour',
      'AB12CD34',
      'googleapis',
    ]) {
      expect(all, isNot(contains(secret)), reason: secret);
    }
    final masked = LogRedaction.body('x', {
      'latlng': '1,2',
      'formattedAddress': 'Mill Lane',
      'X-Goog-Api-Key': fakeKey,
      'sessionToken': 'abc',
    });
    expect(masked, isNot(contains(fakeKey)));
    expect(masked, isNot(contains('Mill Lane')));
  });

  test('metres between two points', () {
    final a = GeoPlace.of(13, 80)!;
    expect(a.metresTo(a), 0);
    expect(a.metresTo(GeoPlace.of(13.0001, 80)!), closeTo(11.1, 0.1));
    expect(a.metresTo(GeoPlace.of(13.001, 80)!), closeTo(111.2, 0.5));
  });
}
