import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

const String kOfflineLandAsset = 'assets/geo/world_land_50m.geojson';

/// A single land polygon from the offline world map.
class OfflineLandPolygon {
  final List<LatLng> outer;
  final List<List<LatLng>> holes;

  const OfflineLandPolygon(this.outer, this.holes);
}

/// Loads and caches the embedded Natural Earth 50m land polygons.
abstract final class OfflineLandData {
  static Future<List<OfflineLandPolygon>>? _future;

  static Future<List<OfflineLandPolygon>> get polygons => _future ??= _load();

  static Future<List<OfflineLandPolygon>> _load() async {
    final data = await rootBundle.load(kOfflineLandAsset);
    final source = utf8.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return parseLandGeoJson(source);
  }
}

/// Parses a GeoJSON FeatureCollection of Polygon/MultiPolygon land shapes.
/// Exposed for tests.
List<OfflineLandPolygon> parseLandGeoJson(String source) {
  final root = jsonDecode(source) as Map<String, dynamic>;
  final features = root['features'] as List<dynamic>? ?? const [];
  final result = <OfflineLandPolygon>[];
  for (final rawFeature in features) {
    final feature = rawFeature as Map<String, dynamic>;
    final geometry = feature['geometry'] as Map<String, dynamic>?;
    if (geometry == null) continue;
    final type = geometry['type'] as String?;
    final coordinates = geometry['coordinates'];
    if (type == 'Polygon') {
      _addPolygon(coordinates as List<dynamic>, result);
    } else if (type == 'MultiPolygon') {
      for (final rawPolygon in coordinates as List<dynamic>) {
        _addPolygon(rawPolygon as List<dynamic>, result);
      }
    }
  }
  return result;
}

void _addPolygon(List<dynamic> rings, List<OfflineLandPolygon> result) {
  if (rings.isEmpty) return;
  final outer = _parseRing(rings.first as List<dynamic>);
  if (outer.length < 3) return;
  final holes = <List<LatLng>>[];
  for (final rawHole in rings.skip(1)) {
    final hole = _parseRing(rawHole as List<dynamic>);
    if (hole.length >= 3) holes.add(hole);
  }
  result.add(OfflineLandPolygon(outer, holes));
}

List<LatLng> _parseRing(List<dynamic> ring) {
  final points = <LatLng>[];
  for (final rawPoint in ring) {
    final coords = rawPoint as List<dynamic>;
    points.add(
      LatLng((coords[1] as num).toDouble(), (coords[0] as num).toDouble()),
    );
  }
  return points;
}

/// Paints the embedded land polygons as a vector basemap (no network).
class OfflineWorldLayer extends StatelessWidget {
  final Color landColor;
  final Color borderColor;

  const OfflineWorldLayer({
    super.key,
    required this.landColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<OfflineLandPolygon>>(
      future: OfflineLandData.polygons,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();
        return PolygonLayer<String>(
          polygonLabels: false,
          // The Natural Earth land polygons are disjoint, so even-odd gives
          // the same holes/fills as pathCombine. pathCombine runs a costly
          // Path.combine on the ~10k-point Eurasia/Africa ring (which has a
          // hole) every frame, stalling panning over Europe.
          painterFillMethod: PolygonPainterFillMethod.evenOdd,
          polygons: [
            for (final shape in data)
              Polygon<String>(
                points: shape.outer,
                holePointsList: shape.holes.isEmpty ? null : shape.holes,
                color: landColor,
                borderColor: borderColor,
                borderStrokeWidth: 0.7,
              ),
          ],
        );
      },
    );
  }
}
