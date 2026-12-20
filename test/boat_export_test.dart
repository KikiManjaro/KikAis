import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/boat.dart';
import 'package:kik_ais/boat_export.dart';

Boat _boat({
  String mmsi = '226545000',
  String? name = 'Sinagot',
  double? lat = 48.85,
  double? lon = 2.35,
}) {
  return Boat(mmsi: mmsi)
    ..name = name
    ..lat = lat
    ..lon = lon
    ..sog = 10.5
    ..cog = 45
    ..heading = 46
    ..navigationStatus = 'Under way'
    ..vesselType = 'Sailing'
    ..vesselTypeInt = 36
    ..callSign = 'FABC'
    ..imoNumber = 1234567
    ..destination = 'BREST'
    ..draught = 2.4
    ..etaMonth = 12
    ..etaDay = 21
    ..etaHour = 8
    ..etaMinute = 5
    ..lastUpdate = DateTime.utc(2026, 12, 20, 18, 30);
}

void main() {
  test('vesselsToCsv writes a BOM, headers and escaped rows', () {
    final csv = vesselsToCsv([
      _boat(name: 'Sinagot, "Le Grand"'),
      Boat(mmsi: '227000000'),
    ]);
    expect(csv.startsWith('\uFEFF'), isTrue);
    final lines = csv
        .substring(1)
        .split('\r\n')
        .where((l) => l.isNotEmpty)
        .toList();
    expect(lines.first, kBoatCsvColumns.join(','));
    expect(lines, hasLength(3));
    expect(lines[1], contains('"Sinagot, ""Le Grand"""'));
    expect(lines[1], contains('226545000'));
    expect(lines[1], contains('48.85'));
    expect(lines[1], contains('12-21 08:05'));
    expect(lines[1], contains('2026-12-20T18:30:00.000Z'));
    expect(lines[1].endsWith('France'), isTrue);
    expect(lines[2], startsWith('227000000,'));
  });

  test('vesselsToJson exposes the same fields with nulls', () {
    final decoded =
        jsonDecode(vesselsToJson([_boat(), Boat(mmsi: '227000000')]))
            as List<dynamic>;
    expect(decoded, hasLength(2));
    final first = decoded.first as Map<String, dynamic>;
    expect(first['mmsi'], '226545000');
    expect(first['name'], 'Sinagot');
    expect(first['kind'], 'vessel');
    expect(first['latitude'], 48.85);
    expect(first['sog'], 10.5);
    expect(first['eta'], '12-21 08:05');
    expect(first['country'], 'France');

    final second = decoded[1] as Map<String, dynamic>;
    expect(second['mmsi'], '227000000');
    expect(second['name'], isNull);
    expect(second['latitude'], isNull);
    expect(second['last_update'], isNull);
  });
}
