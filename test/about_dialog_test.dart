import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/about_dialog.dart';
import 'package:kik_ais/changelog.dart';

import 'l10n_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('about dialog shows version and the four sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      withLocalizations(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showAboutKikAisDialog(context, version: '2.9.3'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AboutKikAisDialog), findsOneWidget);
    expect(find.text('About KikAis'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('v2.9.3'), findsOneWidget);
    expect(find.text('Changelog'), findsOneWidget);
    expect(find.text('Licenses'), findsOneWidget);
    expect(find.text('Third-party notices'), findsOneWidget);
    expect(find.text('Credits'), findsOneWidget);

    await tester.tap(find.text('Credits'));
    await tester.pumpAndSettle();
    expect(find.textContaining('KikiManjaro'), findsWidgets);
    expect(find.textContaining('Natural Earth'), findsOneWidget);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    expect(find.text('About KikAis'), findsOneWidget);

    await tester.tap(find.text('Third-party notices'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('AIS-catcher'), findsWidgets);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();

    await tester.runAsync(() => ChangelogData.entries);
    await tester.tap(find.text('Changelog'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    // The full changelog dialog lists the newest release entry.
    expect(find.text('v2.9.3'), findsWidgets);
  });
}
