import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/basemaps.dart';
import 'package:kik_ais/themes.dart';

void main() {
  test('baseMapById resolves known ids and falls back to the first', () {
    expect(baseMapById('carto-dark').label, 'Dark Matter');
    expect(baseMapById('esri-satellite').label, 'Esri Satellite');
    expect(baseMapById('unknown-id').id, kBaseMaps.first.id);
  });

  test('default basemap follows the theme', () {
    expect(defaultBasemapIdFor(AppTheme.light), 'carto-voyager');
    expect(defaultBasemapIdFor(AppTheme.dark), 'carto-dark');
    expect(defaultBasemapIdFor(AppTheme.highContrast), 'carto-dark');
  });

  test('every online basemap has a usable URL template', () {
    for (final b in kBaseMaps.where((b) => !b.offline)) {
      expect(b.urlTemplate, isNotEmpty);
      expect(b.attribution, isNotEmpty);
      expect(b.urlTemplate, contains('{z}'));
    }
  });

  test('offline basemap is embedded and has no tile URL', () {
    final offline = baseMapById('offline-lowres');
    expect(offline.offline, isTrue);
    expect(offline.urlTemplate, isEmpty);
    expect(offline.attribution, isNotEmpty);
  });
}
