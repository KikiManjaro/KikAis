import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/about_dialog.dart';
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/changelog.dart';
import 'package:kik_ais/changelog_dialog.dart';
import 'package:kik_ais/settings_backup_dialog.dart';
import 'package:provider/provider.dart';

import 'l10n_test_utils.dart';

void main() {
  testWidgets('about dialog fits and scrolls inside a 420x282 mini window', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 282));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      withLocalizations(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  showAboutKikAisDialog(context, version: '2.11.0'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutKikAisDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('changelog and backup dialogs fit inside a 420x282 mini window', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 282));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      withLocalizations(
        ChangeNotifierProvider<AppSettings>.value(
          value: AppSettings(),
          child: Scaffold(
            body: Builder(
              builder: (context) => Row(
                children: [
                  ElevatedButton(
                    onPressed: () => showChangelogDialog(
                      context,
                      entries: const [
                        ChangelogEntry(
                          version: '2.11.0',
                          date: '2026-12-30',
                          sections: [
                            ChangelogSection(
                              title: 'Added',
                              items: [
                                'Mini mode improvements',
                                'Command palette',
                                'System tray integration',
                              ],
                            ),
                          ],
                        ),
                      ],
                      title: 'Changelog',
                    ),
                    child: const Text('changelog'),
                  ),
                  ElevatedButton(
                    onPressed: () =>
                        showSettingsBackupDialog(context, appVersion: '2.11.0'),
                    child: const Text('backup'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('changelog'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangelogDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('backup'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
