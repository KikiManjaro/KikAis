import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/ais/ais_decoder.dart' show NmeaFormat;
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/feed_def.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/settings_backup.dart';
import 'package:kik_ais/sim_fleet.dart';
import 'package:kik_ais/target_config.dart';
import 'package:kik_ais/themes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('settings backup round-trips every user setting', () async {
    SharedPreferences.setMockInitialValues({});
    final source = AppSettings()
      ..appTheme = AppTheme.light
      ..localeCode = 'fr'
      ..basemapId = 'carto-dark'
      ..alwaysOnTop = true
      ..keepInTray = true
      ..mapClusterEnabled = false
      ..sendToMap = true
      ..decodeEnabled = false
      ..validateChecksum = false
      ..showTrails = false
      ..showVectors = false
      ..mapLat = 48.8566
      ..mapLon = 2.3522
      ..mapZoom = 9.5
      ..nmeaImportFormat = NmeaFormat.tag
      ..nmeaImportTagSource = 'MYSITE'
      ..logShowFeedNames = false
      ..logHideStatus = true
      ..logShowTimestamp = false
      ..logShowIcons = false;
    source.targets = [
      const TargetConfig(
        id: 't1',
        name: 'Local',
        protocol: ForwardProtocol.tcpClient,
        host: '10.0.0.1',
        port: 4000,
        allowedTypes: {1, 5},
      ),
    ];
    source.feedEnabled['US'] = true;
    source.customFeeds = const [
      FeedDef(key: 'local', displayName: 'Local', host: '1.2.3.4', port: 9999),
    ];
    source.simConfig = SimFleetConfig(seed: 11, boatCount: 25);

    final encoded = encodeSettingsBackup(source, appVersion: '2.9.3');
    final restored = AppSettings();
    await restoreSettingsBackup(restored, encoded);

    expect(restored.appTheme, AppTheme.light);
    expect(restored.localeCode, 'fr');
    expect(restored.basemapId, 'carto-dark');
    expect(restored.alwaysOnTop, isTrue);
    expect(restored.keepInTray, isTrue);
    expect(restored.mapClusterEnabled, isFalse);
    expect(restored.sendToMap, isTrue);
    expect(restored.decodeEnabled, isFalse);
    expect(restored.validateChecksum, isFalse);
    expect(restored.showTrails, isFalse);
    expect(restored.showVectors, isFalse);
    expect(restored.mapLat, 48.8566);
    expect(restored.mapLon, 2.3522);
    expect(restored.mapZoom, 9.5);
    expect(restored.targets.single.name, 'Local');
    expect(restored.targets.single.allowedTypes, {1, 5});
    expect(restored.feedEnabled['US'], isTrue);
    expect(restored.customFeeds.single.host, '1.2.3.4');
    expect(restored.simConfig.seed, 11);
    expect(restored.simConfig.boatCount, 25);
    expect(restored.nmeaImportFormat, NmeaFormat.tag);
    expect(restored.nmeaImportTagSource, 'MYSITE');
    expect(restored.logShowFeedNames, isFalse);
    expect(restored.logHideStatus, isTrue);
    expect(restored.logShowTimestamp, isFalse);
    expect(restored.logShowIcons, isFalse);

    // Also persisted to SharedPreferences.
    final loaded = AppSettings();
    await loaded.load();
    expect(loaded.appTheme, AppTheme.light);
    expect(loaded.localeCode, 'fr');
    expect(loaded.mapLat, 48.8566);
    expect(loaded.mapZoom, 9.5);
    expect(loaded.feedEnabled['US'], isTrue);
    expect(loaded.targets.single.port, 4000);
  });

  test('invalid backups throw without mutating the current settings', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings()
      ..appTheme = AppTheme.highContrast
      ..localeCode = 'de'
      ..mapZoom = 7;

    Future<void> expectRejected(String source) async {
      await expectLater(
        restoreSettingsBackup(settings, source),
        throwsFormatException,
      );
      expect(settings.appTheme, AppTheme.highContrast);
      expect(settings.localeCode, 'de');
      expect(settings.mapZoom, 7);
    }

    await expectRejected('not json');
    await expectRejected(jsonEncode({'format': 'other', 'version': 1}));
    await expectRejected(
      jsonEncode({
        'format': kSettingsBackupFormat,
        'version': 99,
        'settings': <String, dynamic>{},
      }),
    );
    await expectRejected(
      jsonEncode({
        'format': kSettingsBackupFormat,
        'version': 1,
        'settings': {'theme': 'does-not-exist'},
      }),
    );
    await expectRejected(
      jsonEncode({
        'format': kSettingsBackupFormat,
        'version': 1,
        'settings': {'alwaysOnTop': 'yes'},
      }),
    );
    await expectRejected(
      jsonEncode({
        'format': kSettingsBackupFormat,
        'version': 1,
        'settings': {
          'targets': [
            {'id': 'broken'},
          ],
        },
      }),
    );
  });
}
