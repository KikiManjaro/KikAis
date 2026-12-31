import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/ais/src/messages/position/position_message.dart';
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/boatmanager.dart';
import 'package:kik_ais/bubble_boat.dart';
import 'package:kik_ais/l10n/generated/app_localizations.dart';
import 'package:kik_ais/message_stats.dart';
import 'package:kik_ais/mini/mini_bounds_store.dart';
import 'package:kik_ais/mini/mini_mode_controller.dart';
import 'package:kik_ais/mini/mini_window_bridge.dart';
import 'package:kik_ais/onboarding/onboarding_tour.dart';
import 'package:kik_ais/reception_page.dart';
import 'package:kik_ais/swipper.dart';
import 'package:kik_ais/themes.dart';
import 'package:kik_ais/update_notifier.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBridge implements MiniWindowBridge {
  Rect rect = const Rect.fromLTWH(40, 30, 1024, 810);
  bool pinned = false;
  bool minimized = false;
  Size? minSize;
  Size? maxSize;

  @override
  bool get canPin => true;

  @override
  bool get isMaximized => false;

  @override
  bool get isVisible => _visible;

  bool _visible = true;

  @override
  bool get isSupported => true;

  @override
  Rect get windowRect => rect;

  @override
  void hide() => _visible = false;

  @override
  void show() => _visible = true;

  @override
  void bringToFront() {}

  @override
  void close() {}

  @override
  void setRect(Rect value) => rect = value;

  @override
  void setLimits({Size? min, Size? max}) {
    minSize = min;
    maxSize = max;
  }

  @override
  void maximize() {}

  @override
  void minimize() => minimized = true;

  @override
  void restore() {}

  @override
  bool setPinned(bool value) {
    pinned = value;
    return true;
  }
}

class _MemoryStore implements MiniBoundsStore {
  Rect? rect;

  @override
  Future<Rect?> load() async => rect;

  @override
  Future<void> save(Rect value) async => rect = value;
}

class _FakeTileProvider extends TileProvider {
  static final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}

PositionMessage _boat(String mmsi, double lat, double lon, double heading) {
  return PositionMessage(
    messageType: 1,
    mmsi: int.parse(mmsi),
    repeatIndicator: 0,
    navigationStatus: 'Under way using engine',
    latitude: lat,
    longitude: lon,
    speedOverGround: 10,
    courseOverGround: heading,
    maneuverIndicator: '',
    rateOfTurn: 0,
    heading: heading,
    timestamp: 30,
    raimEnabled: 0,
  );
}

Future<({BoatManager manager, AppSettings settings, MessageStats stats})>
_setupData() async {
  SharedPreferences.setMockInitialValues({});
  final stats = MessageStats();
  final manager = BoatManager(stats: stats);
  final settings = AppSettings();
  await settings.load();
  settings.sendToMap = true;
  settings.onboardingVersion = kOnboardingVersion;
  manager.setSendToMap(true);
  manager.updateFromMessage(_boat('227001234', 48.85, 2.35, 45));
  return (manager: manager, settings: settings, stats: stats);
}

void main() {
  testWidgets('Swipper keeps the reception alive across mini and full modes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 810));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final data = await _setupData();
    final bridge = _FakeBridge();
    final store = _MemoryStore();
    final update = UpdateNotifier();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: data.manager),
          ChangeNotifierProvider.value(value: data.settings),
          ChangeNotifierProvider.value(value: data.stats),
          ChangeNotifierProvider.value(value: update),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildAppTheme(AppTheme.dark),
          home: SwipperUi(
            version: 'test',
            miniWindowBridge: bridge,
            miniBoundsStore: store,
            miniMapTileProvider: _FakeTileProvider(),
            nativeChrome: false,
            enableTray: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final receptionFinder = find.byType(ReceptionPage, skipOffstage: false);
    final receptionBefore = tester.state<ReceptionPageState>(receptionFinder);
    final serviceBefore = receptionBefore.forwarderService;

    await tester.tap(find.byKey(const ValueKey('enter-mini-button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(bridge.rect.size, miniDefaultSize);
    expect(bridge.pinned, isFalse);
    expect(bridge.minSize, miniMinSize);
    expect(find.byKey(const ValueKey('mini-rail-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('enter-mini-button')), findsNothing);

    final receptionInMini = tester.state<ReceptionPageState>(receptionFinder);
    expect(identical(receptionInMini, receptionBefore), isTrue);
    expect(identical(receptionInMini.forwarderService, serviceBefore), isTrue);

    expect(find.byKey(const ValueKey('mini-pin-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mini-pin-button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(bridge.pinned, isTrue);
    expect(data.settings.alwaysOnTop, isTrue);
    await tester.tap(find.byKey(const ValueKey('mini-pin-button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(bridge.pinned, isFalse);
    expect(data.settings.alwaysOnTop, isFalse);

    await tester.tap(find.byKey(const ValueKey('mini-rail-5')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Stats'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('mini-expand-button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(bridge.rect, const Rect.fromLTWH(40, 30, 1024, 810));
    expect(bridge.minSize, fullMinSize);
    expect(bridge.pinned, isFalse);
    expect(find.byKey(const ValueKey('mini-rail-0')), findsNothing);
    expect(find.byKey(const ValueKey('enter-mini-button')), findsOneWidget);
    expect(
      identical(
        tester.state<ReceptionPageState>(receptionFinder),
        receptionBefore,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    data.manager.dispose();
    data.stats.dispose();
    update.dispose();
  });

  testWidgets(
    'palette follows a vessel in mini then expands on the same vessel',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 810));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final data = await _setupData();
      final bridge = _FakeBridge();
      final update = UpdateNotifier();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: data.manager),
            ChangeNotifierProvider.value(value: data.settings),
            ChangeNotifierProvider.value(value: data.stats),
            ChangeNotifierProvider.value(value: update),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: buildAppTheme(AppTheme.dark),
            home: SwipperUi(
              version: 'test',
              miniWindowBridge: bridge,
              miniBoundsStore: _MemoryStore(),
              miniMapTileProvider: _FakeTileProvider(),
              nativeChrome: false,
              enableTray: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const ValueKey('enter-mini-button')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const ValueKey('mini-command-button')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-palette')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('mini-palette-field')),
        '227001234',
      );
      await tester.pump(const Duration(milliseconds: 100));
      final vesselItem = find.byKey(
        const ValueKey('mini-palette-item-vessel-227001234'),
      );
      expect(vesselItem, findsOneWidget);
      await tester.tap(vesselItem);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const ValueKey('mini-palette')), findsNothing);
      expect(find.byKey(const ValueKey('mini-focus-chip')), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('mini-expand-button')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 350));

      expect(bridge.rect.size, const Size(1024, 810));
      expect(find.byType(BoatInfoBubble), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      data.manager.dispose();
      data.stats.dispose();
      update.dispose();
    },
  );

  testWidgets(
    'palette is available in full mode and mini routes stay in mini',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 810));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final data = await _setupData();
      final bridge = _FakeBridge();
      final update = UpdateNotifier();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: data.manager),
            ChangeNotifierProvider.value(value: data.settings),
            ChangeNotifierProvider.value(value: data.stats),
            ChangeNotifierProvider.value(value: update),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: buildAppTheme(AppTheme.dark),
            home: SwipperUi(
              version: 'test',
              miniWindowBridge: bridge,
              miniBoundsStore: _MemoryStore(),
              miniMapTileProvider: _FakeTileProvider(),
              nativeChrome: false,
              enableTray: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('titlebar-palette-button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('titlebar-palette-button')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-palette')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mini-palette-close')));
      await tester.pump(const Duration(milliseconds: 150));

      await tester.tap(find.byKey(const ValueKey('enter-mini-button')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('vtest'), findsOneWidget);
      final simY = tester.getTopLeft(find.text('Simulation')).dy;
      final kikiY = tester.getTopLeft(find.text('Kikistream.io')).dy;
      expect(simY, lessThan(kikiY));

      await tester.tap(find.byKey(const ValueKey('mini-command-button')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.enterText(
        find.byKey(const ValueKey('mini-palette-field')),
        'checksum',
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(
        find.byKey(const ValueKey('mini-palette-item-tool-checksum')),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(bridge.rect.size, miniDefaultSize);
      expect(find.byKey(const ValueKey('mini-back-button')), findsOneWidget);
      expect(find.text('Checksum'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('mini-back-button')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const ValueKey('mini-rail-1')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const ValueKey('mini-send-add')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(bridge.rect.size, miniDefaultSize);
      expect(find.text('Add destination'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      data.manager.dispose();
      data.stats.dispose();
      update.dispose();
    },
  );

  testWidgets(
    'keyboard shortcuts open the palette, switch lens and toggle mini',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 810));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final data = await _setupData();
      final bridge = _FakeBridge();
      final update = UpdateNotifier();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: data.manager),
            ChangeNotifierProvider.value(value: data.settings),
            ChangeNotifierProvider.value(value: data.stats),
            ChangeNotifierProvider.value(value: update),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: buildAppTheme(AppTheme.dark),
            home: SwipperUi(
              version: 'test',
              miniWindowBridge: bridge,
              miniBoundsStore: _MemoryStore(),
              miniMapTileProvider: _FakeTileProvider(),
              nativeChrome: false,
              enableTray: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const ValueKey('enter-mini-button')));
      await tester.pump(const Duration(milliseconds: 250));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-palette')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-palette')), findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('mini-palette')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 150));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Stats'), findsWidgets);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 250));
      expect(bridge.rect.size, const Size(1024, 810));
      expect(find.byKey(const ValueKey('mini-rail-0')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      data.manager.dispose();
      data.stats.dispose();
      update.dispose();
    },
  );
}
