import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/ais_editor_page.dart';
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/boat_focus.dart';
import 'package:kik_ais/boatmanager.dart';
import 'package:kik_ais/l10n/generated/app_localizations.dart';
import 'package:kik_ais/message_stats.dart';
import 'package:kik_ais/mini/mini_command.dart';
import 'package:kik_ais/mini/mini_palette.dart';
import 'package:kik_ais/mini/mini_runtime.dart';
import 'package:kik_ais/mini/mini_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTileProvider extends TileProvider {
  static final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}

class _Harness {
  late BoatManager manager;
  late AppSettings settings;
  late MessageStats stats;
  late BoatFocusController focus;
  late ValueNotifier<bool> running;
  late MiniRuntime runtime;
  int selectedTab = 0;
  int expanded = 0;
  int minimized = 0;
  int addedSource = 0;
  int addedDestination = 0;

  Future<void> setUp({Widget Function(int type)? editorBuilder}) async {
    SharedPreferences.setMockInitialValues({});
    stats = MessageStats();
    manager = BoatManager(stats: stats);
    settings = AppSettings();
    await settings.load();
    focus = BoatFocusController();
    running = ValueNotifier(false);
    runtime = MiniRuntime(
      reception: () => null,
      send: () => null,
      decoder: () => null,
      receptionRunning: running,
      onSelectTab: (index) => selectedTab = index,
      onExpand: () => expanded++,
      onOpenPalette: () {},
      onAddSource: () => addedSource++,
      onAddDestination: () => addedDestination++,
      editorBuilder: editorBuilder,
    );
  }

  void dispose() {
    manager.dispose();
    stats.dispose();
    focus.dispose();
    running.dispose();
  }
}

Widget _wrap(_Harness harness, Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: harness.manager),
      ChangeNotifierProvider.value(value: harness.settings),
      ChangeNotifierProvider.value(value: harness.stats),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: child,
    ),
  );
}

void main() {
  group('MiniShell lenses', () {
    for (final size in const [Size(320, 220), Size(420, 320), Size(720, 560)]) {
      testWidgets(
        'every lens lays out at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final harness = _Harness();
          await harness.setUp();
          addTearDown(harness.dispose);

          await tester.pumpWidget(
            _wrap(
              harness,
              MiniShell(
                currentIndex: 0,
                runtime: harness.runtime,
                boatFocus: harness.focus,
                pinned: true,
                canPin: true,
                canMinimize: true,
                onTabSelected: (_) {},
                onExpand: () {},
                onMinimize: () {},
                mapTileProvider: _FakeTileProvider(),
                nativeChrome: false,
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);

          for (var index = 1; index < 8; index++) {
            await tester.tap(find.byKey(ValueKey('mini-rail-$index')));
            await tester.pump(const Duration(milliseconds: 150));
            expect(
              tester.takeException(),
              isNull,
              reason: 'lens $index overflowed at $size',
            );
          }

          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });

  testWidgets('MiniShell switches lenses and opens the palette', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = _Harness();
    await harness.setUp();
    addTearDown(harness.dispose);

    var index = 0;
    await tester.pumpWidget(
      _wrap(
        harness,
        StatefulBuilder(
          builder: (context, setState) => MiniShell(
            currentIndex: index,
            runtime: harness.runtime,
            boatFocus: harness.focus,
            pinned: true,
            canPin: true,
            canMinimize: true,
            onTabSelected: (next) => setState(() => index = next),
            onExpand: () {},
            onMinimize: () {},
            mapTileProvider: _FakeTileProvider(),
            nativeChrome: false,
            version: '1.2.3',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('mini-rail-0')), findsOneWidget);
    expect(find.text('KikAis'), findsOneWidget);
    expect(find.text('v1.2.3'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_full), findsOneWidget);
    expect(find.byKey(const ValueKey('mini-more-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mini-rail-4')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('mini-quick-decode')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('mini-quick-decode')),
      '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*10',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.textContaining('Message type', findRichText: true),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mini utility menu toggles keep-in-tray', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = _Harness();
    await harness.setUp();
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      _wrap(
        harness,
        MiniShell(
          currentIndex: 0,
          runtime: harness.runtime,
          boatFocus: harness.focus,
          pinned: false,
          canPin: true,
          canMinimize: true,
          onTabSelected: (_) {},
          onExpand: () {},
          onMinimize: () {},
          mapTileProvider: _FakeTileProvider(),
          nativeChrome: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(harness.settings.keepInTray, isFalse);
    await tester.tap(find.byKey(const ValueKey('mini-more-button')));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const ValueKey('mini-menu-keep-in-tray')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(harness.settings.keepInTray, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'tools and editor open as mini routes without leaving the shell',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 220));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final harness = _Harness();
      await harness.setUp(
        editorBuilder: (type) => AisEditorPage(
          embedded: true,
          initialType: type,
          running: harness.running,
        ),
      );
      addTearDown(harness.dispose);
      var index = 4;

      await tester.pumpWidget(
        _wrap(
          harness,
          StatefulBuilder(
            builder: (context, setState) => MiniShell(
              currentIndex: index,
              runtime: harness.runtime,
              boatFocus: harness.focus,
              pinned: true,
              canPin: true,
              canMinimize: true,
              onTabSelected: (next) => setState(() => index = next),
              onExpand: () {},
              onMinimize: () {},
              mapTileProvider: _FakeTileProvider(),
              nativeChrome: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const ValueKey('mini-tool-checksum')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-back-button')), findsOneWidget);
      expect(find.text('Checksum'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('mini-back-button')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('mini-back-button')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('mini-rail-3')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const ValueKey('mini-editor-type-5')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey('mini-back-button')), findsOneWidget);
      expect(find.byType(AisEditorPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('docs lens filters chapters and reports the chosen one', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = _Harness();
    await harness.setUp();
    addTearDown(harness.dispose);
    const index = 7;

    await tester.pumpWidget(
      _wrap(
        harness,
        MiniShell(
          currentIndex: index,
          runtime: harness.runtime,
          boatFocus: harness.focus,
          pinned: true,
          canPin: true,
          canMinimize: true,
          onTabSelected: (_) {},
          onExpand: () {},
          onMinimize: () {},
          mapTileProvider: _FakeTileProvider(),
          nativeChrome: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(
      find.byKey(const ValueKey('mini-docs-search')),
      'mmsi',
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('mini-doc-5')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('mini-back-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  group('MiniCommandPalette', () {
    final commands = [
      const MiniCommand(
        id: 'vessel-1',
        kind: MiniCommandKind.vessel,
        label: 'AURORA',
        subtitle: '227001234',
        mmsi: '227001234',
      ),
      const MiniCommand(
        id: 'vessel-2',
        kind: MiniCommandKind.vessel,
        label: 'BOREAL',
        subtitle: '227009999',
        mmsi: '227009999',
      ),
      const MiniCommand(
        id: 'tab-2',
        kind: MiniCommandKind.tab,
        label: 'Map',
        tabIndex: 2,
      ),
    ];

    testWidgets('filters, navigates with arrows and accepts with Enter', (
      tester,
    ) async {
      MiniCommand? picked;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: MiniCommandPalette(
              commands: commands,
              onSelected: (command) => picked = command,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(
        find.byKey(const ValueKey('mini-palette-field')),
        'aur',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const ValueKey('mini-palette-item-vessel-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('mini-palette-item-vessel-2')),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const ValueKey('mini-palette-field')),
        '227',
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(picked?.id, 'vessel-2');
    });
  });
}
