import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/ais/ais_decoder.dart' show NmeaFormat;
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/feed_def.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/sim_fleet.dart';
import 'package:kik_ais/target_config.dart';
import 'package:kik_ais/themes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'AppSettings round-trips all values through SharedPreferences',
    () async {
      SharedPreferences.setMockInitialValues({});

      final settings = AppSettings();
      settings.mapClusterEnabled = false;
      settings.sendToMap = true;
      settings.decodeEnabled = false;
      settings.validateChecksum = false;
      settings.setTheme(AppTheme.light);
      settings.setBasemap('carto-dark');
      settings.setShowTrails(false);
      settings.setShowVectors(false);
      settings.setAlwaysOnTop(true);
      settings.setKeepInTray(true);
      settings.targets = [
        const TargetConfig(
          id: 't1',
          name: 'Local',
          protocol: ForwardProtocol.tcpClient,
          host: '10.0.0.1',
          port: 4000,
          enabled: false,
        ),
      ];
      settings.feedEnabled['US'] = true;
      settings.feedEnabled['NO'] = false;
      settings.customFeeds = [
        const FeedDef(
          key: 'local',
          displayName: 'Local',
          host: '192.168.1.5',
          port: 9999,
        ),
      ];
      settings.setImportFormat(NmeaFormat.tag, 'MYSITE');
      await settings.save();

      final loaded = AppSettings();
      await loaded.load();

      expect(loaded.mapClusterEnabled, isFalse);
      expect(loaded.sendToMap, isTrue);
      expect(loaded.decodeEnabled, isFalse);
      expect(loaded.validateChecksum, isFalse);
      expect(loaded.appTheme, AppTheme.light);
      expect(loaded.basemapId, 'carto-dark');
      expect(loaded.showTrails, isFalse);
      expect(loaded.showVectors, isFalse);
      expect(loaded.alwaysOnTop, isTrue);
      expect(loaded.keepInTray, isTrue);
      expect(loaded.targets, hasLength(1));
      expect(loaded.targets.single.name, 'Local');
      expect(loaded.targets.single.host, '10.0.0.1');
      expect(loaded.targets.single.port, 4000);
      expect(loaded.targets.single.protocol, ForwardProtocol.tcpClient);
      expect(loaded.targets.single.enabled, isFalse);
      expect(loaded.feedEnabled['US'], isTrue);
      expect(loaded.feedEnabled['NO'], isFalse);
      expect(loaded.customFeeds, hasLength(1));
      expect(loaded.customFeeds.single.host, '192.168.1.5');
      expect(loaded.customFeeds.single.port, 9999);
      expect(loaded.nmeaImportFormat, NmeaFormat.tag);
      expect(loaded.nmeaImportTagSource, 'MYSITE');
    },
  );

  test(
    'AppSettings persists the simulation configuration (seed only)',
    () async {
      SharedPreferences.setMockInitialValues({});

      final settings = AppSettings();
      settings.simConfig = SimFleetConfig(
        seed: 11,
        messageTypes: {1, 5, 4, 21},
      );
      await settings.save();

      final loaded = AppSettings();
      await loaded.load();

      expect(loaded.simConfig.seed, 11);
      expect(loaded.simConfig.messageTypes, {1, 5, 4, 21});
    },
  );

  test('AppSettings persists the changelog seen version', () async {
    SharedPreferences.setMockInitialValues({});

    final settings = AppSettings();
    expect(settings.changelogSeenVersion, isNull);
    await settings.saveChangelogSeenVersion('2.9.1');
    expect(settings.changelogSeenVersion, '2.9.1');

    final loaded = AppSettings();
    await loaded.load();
    expect(loaded.changelogSeenVersion, '2.9.1');
  });

  test('AppSettings persists the map camera', () async {
    SharedPreferences.setMockInitialValues({});

    final settings = AppSettings();
    expect(settings.mapLat, isNull);
    await settings.saveMapCamera(48.8566, 2.3522, 8.5);

    final loaded = AppSettings();
    await loaded.load();
    expect(loaded.mapLat, 48.8566);
    expect(loaded.mapLon, 2.3522);
    expect(loaded.mapZoom, 8.5);
  });

  test('AppSettings keeps defaults when nothing is stored', () async {
    SharedPreferences.setMockInitialValues({});
    final loaded = AppSettings();
    await loaded.load();
    expect(loaded.mapClusterEnabled, isTrue);
    expect(loaded.decodeEnabled, isTrue);
    expect(loaded.validateChecksum, isTrue);
    expect(loaded.appTheme, AppTheme.dark);
    expect(loaded.basemapId, '');
    expect(loaded.showTrails, isTrue);
    expect(loaded.showVectors, isTrue);
    expect(loaded.alwaysOnTop, isFalse);
    expect(loaded.keepInTray, isFalse);
    expect(loaded.customFeeds, isEmpty);
    expect(loaded.targets, hasLength(1));
    expect(loaded.targets.single.host, '127.0.0.1');
    expect(loaded.targets.single.port, 33333);
    expect(loaded.targets.single.protocol, ForwardProtocol.udpClient);
    expect(loaded.targets.single.enabled, isFalse);
    expect(loaded.nmeaImportFormat, NmeaFormat.passthrough);
    expect(loaded.nmeaImportTagSource, 'KIKAIS');
  });

  test('AppSettings migrates a legacy single target', () async {
    SharedPreferences.setMockInitialValues({
      'targetHost': '10.0.0.1',
      'targetPort': 4000,
      'protocol': 'tcpClient',
    });
    final loaded = AppSettings();
    await loaded.load();
    expect(loaded.targets, hasLength(1));
    expect(loaded.targets.single.host, '10.0.0.1');
    expect(loaded.targets.single.port, 4000);
    expect(loaded.targets.single.protocol, ForwardProtocol.tcpClient);
    expect(loaded.targets.single.enabled, isTrue);
  });

  test('AppSettings survives corrupt JSON preferences at startup', () async {
    SharedPreferences.setMockInitialValues({
      'targets': '{not valid json',
      'customFeeds': '[{"key":',
      'simulation': 'not-json',
      'nmeaImportFormat': 42,
      'nmeaImportTagSource': 12,
      'locale': true,
      'theme': 7,
      'onboardingVersion': 'oops',
      'changelogSeenVersion': 9,
      'mapLat': 'north',
      'mapLon': false,
      'mapZoom': <String, dynamic>{},
      'mapClusterEnabled': 'yes',
      'sendToMap': 1,
      'showTrails': <String, dynamic>{},
    });

    final loaded = AppSettings();
    await loaded.load();

    expect(loaded.targets, hasLength(1));
    expect(loaded.targets.single.protocol, ForwardProtocol.udpClient);
    expect(loaded.targets.single.enabled, isFalse);
    expect(loaded.customFeeds, isEmpty);
    expect(loaded.simConfig.boatCount, greaterThan(0));
    expect(loaded.nmeaImportFormat, NmeaFormat.passthrough);
    expect(loaded.nmeaImportTagSource, 'KIKAIS');
    expect(loaded.localeCode, isNull);
    expect(loaded.appTheme, AppTheme.dark);
    expect(loaded.onboardingVersion, 0);
    expect(loaded.changelogSeenVersion, isNull);
    expect(loaded.mapLat, isNull);
    expect(loaded.mapLon, isNull);
    expect(loaded.mapZoom, isNull);
    expect(loaded.mapClusterEnabled, isTrue);
    expect(loaded.sendToMap, isFalse);
    expect(loaded.showTrails, isTrue);
  });

  test('AppSettings skips individual invalid entries and keeps good ones', () async {
    SharedPreferences.setMockInitialValues({
      'targets':
          '[{"id":"ok","name":"Good","protocol":"tcpClient","host":"10.0.0.1","port":4000},'
          '{"id":"bad","name":"No port","protocol":"tcpClient","host":"10.0.0.2"},'
          '{"id":"bad2","name":"Port out of range","protocol":"udpClient","host":"10.0.0.3","port":70000},'
          '42]',
      'customFeeds':
          '[{"key":"good","displayName":"Good","type":"file","path":"/tmp/a","intervalMs":-5,"speed":0},'
          '{"displayName":"Missing key"}]',
      'simulation': '{"seed":7,"boatCount":12}',
    });

    final loaded = AppSettings();
    await loaded.load();

    expect(loaded.targets, hasLength(1));
    expect(loaded.targets.single.id, 'ok');
    expect(loaded.targets.single.host, '10.0.0.1');
    expect(loaded.customFeeds, hasLength(1));
    expect(loaded.customFeeds.single.key, 'good');
    expect(loaded.customFeeds.single.intervalMs, 1000);
    expect(loaded.customFeeds.single.speed, 1);
    expect(loaded.simConfig.seed, 7);
    expect(loaded.simConfig.boatCount, 12);
  });

  test(
    'AppSettings falls back to default targets when all are invalid',
    () async {
      SharedPreferences.setMockInitialValues({
        'targets': '{"not":"a list"}',
        'customFeeds': '{"not":"a list"}',
        'simulation': '[1,2,3]',
      });
      final loaded = AppSettings();
      await loaded.load();
      expect(loaded.targets, hasLength(1));
      expect(loaded.targets.single.protocol, ForwardProtocol.udpClient);
      expect(loaded.targets.single.port, 33333);
      expect(loaded.customFeeds, isEmpty);
      expect(loaded.simConfig.boatCount, greaterThan(0));
    },
  );
}
