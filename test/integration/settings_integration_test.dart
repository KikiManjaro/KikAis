import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/app_settings.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/settings_backup.dart';
import 'package:kik_ais/target_config.dart';
import 'package:kik_ais/themes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'corrupt preferences load safely, then a backup restores and persists',
    () async {
      SharedPreferences.setMockInitialValues({
        'targets': '{broken json',
        'customFeeds': 'not-a-list',
        'simulation': '[]',
        'theme': 5,
        'mapLat': 'north',
        'feedEnabled.BROKEN': 'not-a-bool',
      });

      final settings = AppSettings();
      await settings.load();
      expect(settings.targets, hasLength(1));
      expect(settings.targets.single.protocol, ForwardProtocol.udpClient);
      expect(settings.targets.single.enabled, isFalse);
      expect(settings.customFeeds, isEmpty);
      expect(settings.appTheme, AppTheme.dark);
      expect(settings.mapLat, isNull);

      final source = AppSettings()
        ..appTheme = AppTheme.highContrast
        ..localeCode = 'fr'
        ..mapClusterEnabled = false;
      source.targets = [
        const TargetConfig(
          id: 'restored',
          name: 'Restored target',
          protocol: ForwardProtocol.tcpClient,
          host: '10.0.0.9',
          port: 4000,
          allowedTypes: {1, 5},
        ),
      ];
      final backup = encodeSettingsBackup(source, appVersion: '2.9.4');
      await restoreSettingsBackup(settings, backup);

      final reloaded = AppSettings();
      await reloaded.load();
      expect(reloaded.appTheme, AppTheme.highContrast);
      expect(reloaded.localeCode, 'fr');
      expect(reloaded.mapClusterEnabled, isFalse);
      expect(reloaded.targets, hasLength(1));
      expect(reloaded.targets.single.name, 'Restored target');
      expect(reloaded.targets.single.port, 4000);
      expect(reloaded.targets.single.allowedTypes, {1, 5});
    },
  );
}
