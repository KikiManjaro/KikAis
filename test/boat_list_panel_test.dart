import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/boat.dart';
import 'package:kik_ais/boat_list_panel.dart';
import 'package:latlong2/latlong.dart';

import 'l10n_test_utils.dart';

void main() {
  Boat boat(
    String mmsi,
    String name, {
    double? lat,
    double? lon,
    double? sog,
    String? type,
  }) {
    return Boat(mmsi: mmsi)
      ..name = name
      ..lat = lat
      ..lon = lon
      ..sog = sog
      ..vesselType = type;
  }

  testWidgets('boat list panel filters, selects and exports boats', (
    tester,
  ) async {
    final boats = [
      boat(
        '226545000',
        'Sinagot',
        lat: 48.85,
        lon: 2.35,
        sog: 6.5,
        type: 'Sailing',
      ),
      boat(
        '227000000',
        'Abeille',
        lat: 48.90,
        lon: 2.40,
        sog: 12.0,
        type: 'Tug',
      ),
    ];
    Boat? selected;
    BoatExportFormat? exportFormat;
    List<Boat>? exported;

    await tester.pumpWidget(
      withLocalizations(
        Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              width: 340,
              height: 600,
              child: BoatListPanel(
                boats: boats,
                mapCenter: const LatLng(48.8566, 2.3522),
                onSelect: (b) => selected = b,
                onExport: (format, list) {
                  exportFormat = format;
                  exported = list;
                },
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Vessels'), findsOneWidget);
    expect(find.text('Sinagot'), findsOneWidget);
    expect(find.text('Abeille'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '227');
    await tester.pump();
    expect(find.text('Sinagot'), findsNothing);
    expect(find.text('Abeille'), findsOneWidget);

    await tester.tap(find.text('CSV'));
    await tester.pump();
    expect(exportFormat, BoatExportFormat.csv);
    expect(exported!.map((b) => b.mmsi), ['227000000']);

    await tester.tap(find.text('JSON'));
    await tester.pump();
    expect(exportFormat, BoatExportFormat.json);
    expect(exported!.map((b) => b.mmsi), ['227000000']);

    await tester.tap(find.text('Abeille'));
    await tester.pump();
    expect(selected?.mmsi, '227000000');

    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pump();
    expect(find.text('No vessels'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
