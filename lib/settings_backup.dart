import 'dart:convert';

import 'ais/ais_decoder.dart' show NmeaFormat;
import 'app_settings.dart';
import 'feed_def.dart';
import 'sim_fleet.dart';
import 'target_config.dart';
import 'themes.dart';

const String kSettingsBackupFormat = 'kikais-settings';
const int kSettingsBackupVersion = 1;

/// Serialized snapshot of every user-configurable KikAis setting.
///
/// Version/installation state (`onboardingVersion`, `changelogSeenVersion`) is
/// intentionally excluded.
class SettingsBackup {
  final String appVersion;
  final AppTheme theme;
  final String? localeCode;
  final String basemapId;
  final bool alwaysOnTop;
  final bool keepInTray;
  final bool mapClusterEnabled;
  final bool sendToMap;
  final bool decodeEnabled;
  final bool validateChecksum;
  final bool showTrails;
  final bool showVectors;
  final double? mapLat;
  final double? mapLon;
  final double? mapZoom;
  final List<TargetConfig> targets;
  final Map<String, bool> feedEnabled;
  final List<FeedDef> customFeeds;
  final SimFleetConfig simConfig;
  final NmeaFormat nmeaImportFormat;
  final String nmeaImportTagSource;
  final bool logShowFeedNames;
  final bool logHideStatus;
  final bool logShowTimestamp;
  final bool logShowIcons;

  const SettingsBackup({
    required this.appVersion,
    required this.theme,
    required this.localeCode,
    required this.basemapId,
    required this.alwaysOnTop,
    required this.keepInTray,
    required this.mapClusterEnabled,
    required this.sendToMap,
    required this.decodeEnabled,
    required this.validateChecksum,
    required this.showTrails,
    required this.showVectors,
    required this.mapLat,
    required this.mapLon,
    required this.mapZoom,
    required this.targets,
    required this.feedEnabled,
    required this.customFeeds,
    required this.simConfig,
    required this.nmeaImportFormat,
    required this.nmeaImportTagSource,
    required this.logShowFeedNames,
    required this.logHideStatus,
    required this.logShowTimestamp,
    required this.logShowIcons,
  });

  factory SettingsBackup.fromSettings(
    AppSettings s, {
    required String appVersion,
  }) {
    return SettingsBackup(
      appVersion: appVersion,
      theme: s.appTheme,
      localeCode: s.localeCode,
      basemapId: s.basemapId,
      alwaysOnTop: s.alwaysOnTop,
      keepInTray: s.keepInTray,
      mapClusterEnabled: s.mapClusterEnabled,
      sendToMap: s.sendToMap,
      decodeEnabled: s.decodeEnabled,
      validateChecksum: s.validateChecksum,
      showTrails: s.showTrails,
      showVectors: s.showVectors,
      mapLat: s.mapLat,
      mapLon: s.mapLon,
      mapZoom: s.mapZoom,
      targets: List.unmodifiable(s.targets),
      feedEnabled: Map.unmodifiable(s.feedEnabled),
      customFeeds: List.unmodifiable(s.customFeeds),
      simConfig: s.simConfig,
      nmeaImportFormat: s.nmeaImportFormat,
      nmeaImportTagSource: s.nmeaImportTagSource,
      logShowFeedNames: s.logShowFeedNames,
      logHideStatus: s.logHideStatus,
      logShowTimestamp: s.logShowTimestamp,
      logShowIcons: s.logShowIcons,
    );
  }

  Map<String, dynamic> toJson() => {
    'format': kSettingsBackupFormat,
    'version': kSettingsBackupVersion,
    'appVersion': appVersion,
    'settings': {
      'theme': theme.name,
      'localeCode': localeCode,
      'basemapId': basemapId,
      'alwaysOnTop': alwaysOnTop,
      'keepInTrayOnClose': keepInTray,
      'mapClusterEnabled': mapClusterEnabled,
      'sendToMap': sendToMap,
      'decodeEnabled': decodeEnabled,
      'validateChecksum': validateChecksum,
      'showTrails': showTrails,
      'showVectors': showVectors,
      'mapLat': mapLat,
      'mapLon': mapLon,
      'mapZoom': mapZoom,
      'targets': targets.map((t) => t.toJson()).toList(),
      'feedEnabled': feedEnabled,
      'customFeeds': customFeeds.map((f) => f.toJson()).toList(),
      'simulation': simConfig.toJson(),
      'nmeaImportFormat': nmeaImportFormat.name,
      'nmeaImportTagSource': nmeaImportTagSource,
      'logShowFeedNames': logShowFeedNames,
      'logHideStatus': logHideStatus,
      'logShowTimestamp': logShowTimestamp,
      'logShowIcons': logShowIcons,
    },
  };

  static SettingsBackup parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } catch (e) {
      throw FormatException('Invalid JSON: $e');
    }
    if (decoded is! Map) {
      throw const FormatException('The backup root must be a JSON object.');
    }
    final root = decoded.cast<String, dynamic>();
    if (root['format'] != kSettingsBackupFormat) {
      throw const FormatException('Not a KikAis settings backup.');
    }
    final version = root['version'];
    if (version is! int || version > kSettingsBackupVersion) {
      throw FormatException('Unsupported backup version: $version');
    }
    final rawSettings = root['settings'];
    if (rawSettings is! Map) {
      throw const FormatException('Missing settings object.');
    }
    final map = rawSettings.cast<String, dynamic>();

    T read<T>(String key, T fallback) {
      final value = map[key];
      if (value == null) return fallback;
      if (value is T) return value;
      throw FormatException('Invalid value for "$key".');
    }

    double? readDouble(String key) {
      final value = map[key];
      if (value == null) return null;
      if (value is num) return value.toDouble();
      throw FormatException('Invalid value for "$key".');
    }

    AppTheme theme;
    try {
      theme = AppTheme.values.firstWhere(
        (t) => t.name == map['theme'],
        orElse: () => throw const FormatException('Invalid theme.'),
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid theme.');
    }

    NmeaFormat importFormat;
    try {
      importFormat = NmeaFormat.values.firstWhere(
        (f) => f.name == map['nmeaImportFormat'],
        orElse: () => throw const FormatException('Invalid import format.'),
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid import format.');
    }

    List<TargetConfig> targets;
    try {
      final raw = map['targets'];
      targets = raw == null
          ? const []
          : (raw as List)
                .map(
                  (e) =>
                      TargetConfig.fromJson((e as Map).cast<String, dynamic>()),
                )
                .toList();
    } catch (_) {
      throw const FormatException('Invalid targets list.');
    }

    List<FeedDef> customFeeds;
    try {
      final raw = map['customFeeds'];
      customFeeds = raw == null
          ? const []
          : (raw as List)
                .map(
                  (e) => FeedDef.fromJson((e as Map).cast<String, dynamic>()),
                )
                .toList();
    } catch (_) {
      throw const FormatException('Invalid custom feeds list.');
    }

    Map<String, bool> feedEnabled;
    try {
      final raw = map['feedEnabled'];
      feedEnabled = raw == null
          ? {}
          : {
              for (final entry in (raw as Map).entries)
                entry.key as String: entry.value as bool,
            };
    } catch (_) {
      throw const FormatException('Invalid feedEnabled map.');
    }

    SimFleetConfig simConfig;
    try {
      final raw = map['simulation'];
      simConfig = raw == null
          ? SimFleetConfig()
          : SimFleetConfig.fromJson((raw as Map).cast<String, dynamic>());
    } catch (_) {
      throw const FormatException('Invalid simulation configuration.');
    }

    final rawLocale = map['localeCode'];
    if (rawLocale != null && rawLocale is! String) {
      throw const FormatException('Invalid value for "localeCode".');
    }
    final rawAppVersion = root['appVersion'];
    if (rawAppVersion != null && rawAppVersion is! String) {
      throw const FormatException('Invalid appVersion.');
    }

    final lat = readDouble('mapLat');
    final lon = readDouble('mapLon');
    final zoom = readDouble('mapZoom');
    final hasCamera = lat != null && lon != null && zoom != null;

    return SettingsBackup(
      appVersion: rawAppVersion as String? ?? '',
      theme: theme,
      localeCode: rawLocale as String?,
      basemapId: read<String>('basemapId', ''),
      alwaysOnTop: read<bool>('alwaysOnTop', false),
      keepInTray: read<bool>('keepInTrayOnClose', false),
      mapClusterEnabled: read<bool>('mapClusterEnabled', true),
      sendToMap: read<bool>('sendToMap', false),
      decodeEnabled: read<bool>('decodeEnabled', true),
      validateChecksum: read<bool>('validateChecksum', true),
      showTrails: read<bool>('showTrails', true),
      showVectors: read<bool>('showVectors', true),
      mapLat: hasCamera ? lat : null,
      mapLon: hasCamera ? lon : null,
      mapZoom: hasCamera ? zoom : null,
      targets: targets,
      feedEnabled: feedEnabled,
      customFeeds: customFeeds,
      simConfig: simConfig,
      nmeaImportFormat: importFormat,
      nmeaImportTagSource: read<String>('nmeaImportTagSource', 'KIKAIS'),
      logShowFeedNames: read<bool>('logShowFeedNames', true),
      logHideStatus: read<bool>('logHideStatus', false),
      logShowTimestamp: read<bool>('logShowTimestamp', true),
      logShowIcons: read<bool>('logShowIcons', true),
    );
  }

  void applyTo(AppSettings s) {
    s.appTheme = theme;
    s.localeCode = localeCode;
    s.basemapId = basemapId;
    s.alwaysOnTop = alwaysOnTop;
    s.keepInTray = keepInTray;
    s.mapClusterEnabled = mapClusterEnabled;
    s.sendToMap = sendToMap;
    s.decodeEnabled = decodeEnabled;
    s.validateChecksum = validateChecksum;
    s.showTrails = showTrails;
    s.showVectors = showVectors;
    s.mapLat = mapLat;
    s.mapLon = mapLon;
    s.mapZoom = mapZoom;
    s.targets = List.of(targets);
    s.feedEnabled
      ..clear()
      ..addAll(feedEnabled);
    s.customFeeds = List.of(customFeeds);
    s.simConfig = simConfig;
    s.nmeaImportFormat = nmeaImportFormat;
    s.nmeaImportTagSource = nmeaImportTagSource;
    s.logShowFeedNames = logShowFeedNames;
    s.logHideStatus = logHideStatus;
    s.logShowTimestamp = logShowTimestamp;
    s.logShowIcons = logShowIcons;
  }
}

String encodeSettingsBackup(
  AppSettings settings, {
  required String appVersion,
}) {
  return const JsonEncoder.withIndent('  ').convert(
    SettingsBackup.fromSettings(settings, appVersion: appVersion).toJson(),
  );
}

/// Parses [source], applies it to [settings] and persists everything.
///
/// Throws [FormatException] (without touching [settings]) when the backup is
/// malformed or comes from an unsupported version.
Future<void> restoreSettingsBackup(AppSettings settings, String source) async {
  final backup = SettingsBackup.parse(source);
  backup.applyTo(settings);
  await settings.save();
  settings.notifySettingsChanged();
}
