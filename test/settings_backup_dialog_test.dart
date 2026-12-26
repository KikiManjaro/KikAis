import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/settings_backup_dialog.dart';
import 'package:provider/provider.dart';

import 'l10n_test_utils.dart';

void main() {
  testWidgets('settings backup dialog offers export and restore', (
    tester,
  ) async {
    final settings = AppSettings();
    await tester.pumpWidget(
      withLocalizations(
        ChangeNotifierProvider<AppSettings>.value(
          value: settings,
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () =>
                    showSettingsBackupDialog(context, appVersion: '2.9.3'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Settings backup'), findsOneWidget);
    expect(find.text('Back up settings'), findsOneWidget);
    expect(find.text('Restore settings'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Settings backup'), findsNothing);
  });
}
