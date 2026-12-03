import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/location/geocoder_service.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/features/forms/form_rules.dart';
import 'package:connectum/features/forms/models/form_places.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';
import '../support/location_fakes.dart';

FormFieldDef _field([Map<String, Object?> extra = const {}]) => formOf({
  'fields': [
    {'name': 'p', 'type': 'location', ...extra},
  ],
}).fields.single;

void main() {
  test('a point must be on the earth', () {
    expect(GeoPlace.of(90, 180), isNotNull);
    expect(GeoPlace.of(-90, -180), isNotNull);
    for (final (lat, lng) in <(num, num)>[
      (90.000001, 0),
      (-91, 0),
      (0, 180.1),
      (0, -181),
      (double.nan, 0),
      (0, double.infinity),
    ]) {
      expect(GeoPlace.of(lat, lng), isNull, reason: '$lat $lng');
    }
    expect(GeoPlace.tryParse('12.9'), isNull);
    expect(GeoPlace.tryParse('a, b'), isNull);
    expect(GeoPlace.tryParse({'lat': 1}), isNull);
    expect(GeoPlace.tryParse(null), isNull);
  });

  test('what is sent has numbers, never numbers as text', () {
    final f = _field();
    for (final held in [
      '12.5, 77.25',
      {'lat': '12.5', 'lng': '77.25'},
      '{"lat":12.5,"lng":77.25}',
      {'lat': 12.5, 'lng': 77.25, 'address': '   '},
    ]) {
      final sent = FormRules.toSent(f, held) as Map;
      expect(sent, {'lat': 12.5, 'lng': 77.25}, reason: '$held');
      expect(sent['lat'], isA<num>());
      expect(sent['lng'], isA<num>());
    }
    expect(FormRules.toSent(f, {'lat': 100, 'lng': 0}), isNull);
    expect(FormRules.check(f, {'lat': 100, 'lng': 0}), isNotNull);
    expect(FormRules.check(f, {'lat': 1, 'lng': 0}), isNull);
    expect(
      FormRules.check(f, null, isRequired: true),
      'This field is required.',
    );
  });

  test('an address is cleaned and cut at 300 characters before sending', () {
    expect(
      GeoPlace.cleanAddress('  1st\tMain\n\n  Road\u0000, \u007F Town  '),
      '1st Main Road , Town',
    );
    final long = '${'a' * 299}\u{1F600}${'b' * 20}';
    final sent =
        FormRules.toSent(_field(), {'lat': 1, 'lng': 2, 'address': long})
            as Map;
    final address = sent['address'] as String;
    expect(address.runes.length, GeoPlace.maxAddress);
    expect(address.endsWith('\u{1F600}'), isTrue);
    expect(GeoPlace.tryParse({'lat': 1, 'lng': 2, 'address': 7})!.toValue(), {
      'lat': 1,
      'lng': 2,
    });
  });

  test('without an address the coordinates show with six decimals', () {
    expect(GeoPlace.of(12.5, 77)!.shown, '12.500000, 77.000000');
    expect(GeoPlace.of(12.5, 77, 'Here')!.shown, 'Here');
  });

  test('which fields start on "here"', () {
    expect(FormRules.startsHere(_field()), isTrue);
    expect(FormRules.startsHere(_field({'defaultNow': true})), isTrue);
    expect(FormRules.startsHere(_field({'defaultNow': false})), isFalse);
    expect(FormRules.startsHere(_field({'hidden': true})), isFalse);
    expect(FormRules.startingValue(_field(), DateTime(2026)), isNull);
  });

  test('the phone maps app is asked first, then the web', () {
    final at = GeoPlace.of(1.5, 2.5)!;
    expect(
      FormPlaces.mapLinks(at, TargetPlatform.android).first,
      'geo:1.5,2.5?q=1.5,2.5',
    );
    expect(
      FormPlaces.mapLinks(at, TargetPlatform.iOS).first,
      startsWith('https://maps.apple.com/'),
    );
  });

  test('address parts make one line without repeats', () {
    expect(
      GeocoderService.join([
        '12',
        '12 Hill Road',
        null,
        '',
        'Pune',
        'pune',
        'India',
      ]),
      '12 Hill Road, Pune, India',
    );
  });

  test('the geocoder is best effort and lists at most five', () async {
    final fake = FakePlaces();
    final geocoder = fake.places.geocoder;
    fake.geocoder.found = [for (var i = 0; i < 8; i++) (lat: i * 1.0, lng: 0)];
    final found = await geocoder.search('road');
    expect(found, hasLength(5));
    expect(found!.first.address, fakeAddress);
    fake.geocoder.isFailing = true;
    expect(await geocoder.search('road'), isNull);
    expect(await geocoder.addressOf(GeoPlace.of(1, 1)!), isNull);
  });

  test('coordinates and addresses are masked in API logs', () {
    final line = LogRedaction.body('submissions.update', {
      'values': {
        'place': {'lat': 12.918567, 'lng': 77.574457, 'address': 'Hill Road'},
      },
    });
    expect(line, isNot(contains('12.918567')));
    expect(line, isNot(contains('77.574457')));
    expect(line, isNot(contains('Hill Road')));
  });
}
