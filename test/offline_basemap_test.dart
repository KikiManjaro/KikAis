import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/offline_basemap.dart';
import 'package:latlong2/latlong.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses Polygon and MultiPolygon features with holes', () {
    final shapes = parseLandGeoJson('''
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "geometry": {
        "type": "Polygon",
        "coordinates": [
          [[0, 0], [10, 0], [10, 10], [0, 0]],
          [[2, 2], [4, 2], [4, 4], [2, 2]]
        ]
      }
    },
    {
      "type": "Feature",
      "geometry": {
        "type": "MultiPolygon",
        "coordinates": [
          [[[20, 20], [30, 20], [30, 30], [20, 20]]],
          [[[40, 40], [50, 40], [50, 50], [40, 40]]]
        ]
      }
    }
  ]
}
''');
    expect(shapes, hasLength(3));
    expect(shapes.first.outer, hasLength(4));
    expect(shapes.first.holes, hasLength(1));
    expect(shapes[1].holes, isEmpty);
    expect(shapes[1].outer.first.latitude, 20);
    expect(shapes[1].outer.first.longitude, 20);
  });

  test('embedded detailed world land asset loads offline', () async {
    final shapes = await OfflineLandData.polygons;
    expect(shapes.length, greaterThan(1000));
    expect(shapes.every((s) => s.outer.length >= 3), isTrue);
  });

  testWidgets(
    'offline land layer uses even-odd fill to avoid Path.combine stalls',
    (tester) async {
      await tester.runAsync(() => OfflineLandData.polygons);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(48.8566, 2.3522),
                initialZoom: 8,
              ),
              children: [
                OfflineWorldLayer(
                  landColor: Color(0xFF263640),
                  borderColor: Color(0xFF58707E),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(OfflineWorldLayer), findsOneWidget);

      final layer = tester.widget<PolygonLayer<String>>(
        find.byType(PolygonLayer<String>),
      );
      expect(layer.painterFillMethod, PolygonPainterFillMethod.evenOdd);
      expect(layer.polygonLabels, isFalse);
    },
  );
}
