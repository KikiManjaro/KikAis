import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/changelog.dart';
import 'package:kik_ais/changelog_dialog.dart';

import 'l10n_test_utils.dart';

const _entries = [
  ChangelogEntry(
    version: '2.9.1',
    date: '2026-12-20',
    sections: [
      ChangelogSection(
        title: 'Added',
        items: [
          'Embedded offline low-res basemap with `GeoJSON` data',
          '**Windows** release bundles AIS-catcher',
        ],
      ),
      ChangelogSection(title: 'Fixed', items: ['Map panning stall']),
    ],
  ),
  ChangelogEntry(
    version: '2.9.0',
    date: '2026-12-19',
    sections: [
      ChangelogSection(title: 'Added', items: ['Always-on-top pin']),
    ],
  ),
];

void main() {
  testWidgets('changelog dialog shows entries and closes', (tester) async {
    await tester.pumpWidget(
      withLocalizations(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showChangelogDialog(
                context,
                entries: _entries,
                title: "What's new in KikAis 2.9.1",
                subtitle: 'Changes since v2.8.0',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangelogDialog), findsOneWidget);
    expect(find.text("What's new in KikAis 2.9.1"), findsOneWidget);
    expect(find.text('Changes since v2.8.0'), findsOneWidget);
    expect(find.text('v2.9.1'), findsOneWidget);
    expect(find.text('v2.9.0'), findsOneWidget);
    expect(find.text('Added'), findsNWidgets(2));
    expect(find.text('Fixed'), findsOneWidget);
    expect(find.byIcon(Icons.new_releases_outlined), findsOneWidget);
    expect(
      find.textContaining('Embedded offline low-res basemap'),
      findsOneWidget,
    );
    expect(find.textContaining('Windows release bundles'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangelogDialog), findsNothing);
  });

  testWidgets('update preview dialog resolves the chosen action', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      withLocalizations(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showChangelogDialog(
                  context,
                  entries: _entries,
                  title: "What's new in KikAis 2.9.2",
                  primaryActionLabel: 'Update now',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
    expect(find.byIcon(Icons.system_update_alt), findsWidgets);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(ChangelogDialog), findsNothing);
  });

  testWidgets('changelog dialog handles an empty list', (tester) async {
    await tester.pumpWidget(
      withLocalizations(
        const Scaffold(
          body: ChangelogDialog(entries: [], title: 'Changelog'),
        ),
      ),
    );

    expect(find.text('Changelog'), findsOneWidget);
    expect(find.text('No changes recorded for this version.'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });
}
