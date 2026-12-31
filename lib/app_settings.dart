import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ais/ais_decoder.dart' show NmeaFormat;
import 'feed_def.dart';
import 'forwarder_service.dart';
import 'sim_fleet.dart';
import 'target_config.dart';
import 'themes.dart';

class AppSettings extends ChangeNotifier {
  static const _kHost = 'targetHost';
  static const _kPort = 'targetPort';
  static const _kProtocol = 'protocol';
  static const _kTargets = 'targets';
  static const _kCluster = 'mapClusterEnabled';
  static const _kSendToMap = 'sendToMap';
  static const _kDecodeEnabled = 'decodeEnabled';
  static const _kValidateChecksum = 'validateChecksum';
  static const _kTheme = 'theme';
  static const _kBasemap = 'basemap';
  static const _kShowTrails = 'showTrails';
  static const _kShowVectors = 'showVectors';
  static const _kCustomFeeds = 'customFeeds';
  static const _kFeedPrefix = 'feedEnabled.';
  static const _kSimulation = 'simulation';
  static const _kImportFormat = 'nmeaImportFormat';
  static const _kImportTagSource = 'nmeaImportTagSource';
  static const _kLocale = 'locale';
  static const _kLogShowFeedNames = 'logShowFeedNames';
  static const _kLogHideStatus = 'logHideStatus';
  static const _kLogShowTimestamp = 'logShowTimestamp';
  static const _kLogShowIcons = 'logShowIcons';
  static const _kOnboardingVersion = 'onboardingVersion';
  static const _kChangelogSeenVersion = 'changelogSeenVersion';
  static const _kAlwaysOnTop = 'alwaysOnTop';
  static const _kKeepInTray = 'keepInTrayOnClose';
  static const _kMapLat = 'mapLat';
  static const _kMapLon = 'mapLon';
  static const _kMapZoom = 'mapZoom';

  bool mapClusterEnabled = true;
  bool sendToMap = false;
  bool decodeEnabled = true;
  bool validateChecksum = true;
  AppTheme appTheme = AppTheme.dark;

  /// The ISO 639-1 language code of the selected UI language, or `null` to
  /// follow the operating system language. See docs/i18n.md.
  String? localeCode;

  /// Empty string means "auto" (follow the current theme).
  String basemapId = '';
  bool showTrails = true;
  bool showVectors = true;

  /// Keeps the main window above other application windows.
  bool alwaysOnTop = false;

  /// Hides the window to the system tray on close instead of quitting.
  bool keepInTray = false;

  List<TargetConfig> targets = [];
  final Map<String, bool> feedEnabled = {};
  List<FeedDef> customFeeds = [];
  SimFleetConfig simConfig = SimFleetConfig();

  /// How frames are normalized when received (all sources: network, file,
  /// serial and simulation).
  NmeaFormat nmeaImportFormat = NmeaFormat.passthrough;

  /// Source id used when [nmeaImportFormat] is [NmeaFormat.tag].
  String nmeaImportTagSource = 'KIKAIS';

  bool logShowFeedNames = true;
  bool logHideStatus = false;
  bool logShowTimestamp = true;
  bool logShowIcons = true;

  /// Version of the guided tour the user has already seen (0 = never).
  /// See `kOnboardingVersion` in `lib/onboarding/onboarding_tour.dart`.
  int onboardingVersion = 0;

  /// Last app version whose changelog has been shown or silently recorded.
  String? changelogSeenVersion;

  /// Last map camera position/zoom, restored on the next launch.
  double? mapLat;
  double? mapLon;
  double? mapZoom;

  void setImportFormat(NmeaFormat format, String tagSource) {
    if (nmeaImportFormat == format && nmeaImportTagSource == tagSource) {
      return;
    }
    nmeaImportFormat = format;
    nmeaImportTagSource = tagSource;
    notifyListeners();
    save();
  }

  void setTheme(AppTheme theme) {
    if (appTheme == theme) return;
    appTheme = theme;
    notifyListeners();
    saveTheme(theme);
  }

  /// Sets the UI language ([localeCode] is an ISO 639-1 code, `null` = system).
  void setLocale(String? code) {
    if (localeCode == code) return;
    localeCode = code;
    notifyListeners();
    saveLocale(code);
  }

  void setBasemap(String id) {
    if (basemapId == id) return;
    basemapId = id;
    notifyListeners();
    saveBasemap(id);
  }

  void setShowTrails(bool value) {
    if (showTrails == value) return;
    showTrails = value;
    notifyListeners();
    saveShowTrails(value);
  }

  void setShowVectors(bool value) {
    if (showVectors == value) return;
    showVectors = value;
    notifyListeners();
    saveShowVectors(value);
  }

  void setAlwaysOnTop(bool value) {
    if (alwaysOnTop == value) return;
    alwaysOnTop = value;
    notifyListeners();
    saveAlwaysOnTop(value);
  }

  void setKeepInTray(bool value) {
    if (keepInTray == value) return;
    keepInTray = value;
    notifyListeners();
    saveKeepInTray(value);
  }

  void setTargets(List<TargetConfig> value) {
    if (identical(targets, value)) return;
    targets = value;
    notifyListeners();
    saveTargets(value);
  }

  /// Lets external helpers (settings backup restore) refresh UI listeners
  /// after mutating the settings fields.
  void notifySettingsChanged() => notifyListeners();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    // SharedPreferences getters cast the stored value: a key saved with the
    // wrong type throws instead of returning null. Startup must never crash
    // because of a corrupted or hand-edited preference file.
    T safe<T>(T? Function() read, T fallback) {
      try {
        return read() ?? fallback;
      } catch (e) {
        debugPrint('Ignoring invalid preference: $e');
        return fallback;
      }
    }

    String? readString(String key) {
      try {
        return prefs.getString(key);
      } catch (e) {
        debugPrint('Ignoring invalid string preference "$key": $e');
        return null;
      }
    }

    int? readInt(String key) {
      try {
        return prefs.getInt(key);
      } catch (e) {
        debugPrint('Ignoring invalid int preference "$key": $e');
        return null;
      }
    }

    double? readDouble(String key) {
      try {
        return prefs.getDouble(key);
      } catch (e) {
        debugPrint('Ignoring invalid double preference "$key": $e');
        return null;
      }
    }

    bool readBool(String key, bool fallback) =>
        safe(() => prefs.getBool(key), fallback);

    mapClusterEnabled = readBool(_kCluster, true);
    sendToMap = readBool(_kSendToMap, false);
    decodeEnabled = readBool(_kDecodeEnabled, true);
    validateChecksum = readBool(_kValidateChecksum, true);
    final themeName = readString(_kTheme);
    appTheme = AppTheme.dark;
    if (themeName != null) {
      appTheme = AppTheme.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => AppTheme.dark,
      );
    }
    basemapId = readString(_kBasemap) ?? '';
    showTrails = readBool(_kShowTrails, true);
    showVectors = readBool(_kShowVectors, true);

    targets = _loadTargets(readString, readInt);

    feedEnabled
      ..clear()
      ..addAll({
        for (final k in prefs.getKeys().where(
          (k) => k.startsWith(_kFeedPrefix),
        ))
          k.substring(_kFeedPrefix.length): readBool(k, false),
      });

    customFeeds = _loadCustomFeeds(readString(_kCustomFeeds));
    simConfig = _loadSimConfig(readString(_kSimulation));

    nmeaImportFormat = NmeaFormat.values.firstWhere(
      (f) => f.name == readString(_kImportFormat),
      orElse: () => NmeaFormat.passthrough,
    );
    nmeaImportTagSource = readString(_kImportTagSource) ?? 'KIKAIS';
    localeCode = readString(_kLocale);
    logShowFeedNames = readBool(_kLogShowFeedNames, true);
    logHideStatus = readBool(_kLogHideStatus, false);
    logShowTimestamp = readBool(_kLogShowTimestamp, true);
    logShowIcons = readBool(_kLogShowIcons, true);
    onboardingVersion = readInt(_kOnboardingVersion) ?? 0;
    changelogSeenVersion = readString(_kChangelogSeenVersion);
    alwaysOnTop = readBool(_kAlwaysOnTop, false);
    keepInTray = readBool(_kKeepInTray, false);
    mapLat = readDouble(_kMapLat);
    mapLon = readDouble(_kMapLon);
    mapZoom = readDouble(_kMapZoom);

    notifyListeners();
  }

  List<TargetConfig> _loadTargets(
    String? Function(String) readString,
    int? Function(String) readInt,
  ) {
    final rawTargets = readString(_kTargets);
    if (rawTargets != null && rawTargets.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawTargets);
        if (decoded is List) {
          final parsed = <TargetConfig>[];
          for (final entry in decoded) {
            if (entry is! Map) continue;
            try {
              parsed.add(TargetConfig.fromJson(entry.cast<String, dynamic>()));
            } catch (e) {
              debugPrint('Ignoring invalid saved target: $e');
            }
          }
          if (parsed.isNotEmpty) return parsed;
        }
      } catch (e) {
        debugPrint('Ignoring corrupt saved targets: $e');
      }
    }
    final legacyHost = readString(_kHost);
    if (legacyHost != null) {
      final port = readInt(_kPort) ?? 33333;
      return [
        TargetConfig(
          id: TargetConfig.newId(),
          name: 'Default',
          protocol: _legacyProtocol(readString(_kProtocol)),
          host: legacyHost,
          port: port >= 1 && port <= 65535 ? port : 33333,
          enabled: true,
        ),
      ];
    }
    return [
      TargetConfig(
        id: TargetConfig.newId(),
        name: 'Default',
        protocol: ForwardProtocol.udpClient,
        host: '127.0.0.1',
        port: 33333,
        enabled: false,
      ),
    ];
  }

  List<FeedDef> _loadCustomFeeds(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final feeds = <FeedDef>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          feeds.add(FeedDef.fromJson(entry.cast<String, dynamic>()));
        } catch (e) {
          debugPrint('Ignoring invalid saved custom feed: $e');
        }
      }
      return feeds;
    } catch (e) {
      debugPrint('Ignoring corrupt saved custom feeds: $e');
      return [];
    }
  }

  SimFleetConfig _loadSimConfig(String? raw) {
    if (raw == null || raw.isEmpty) return SimFleetConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return SimFleetConfig.fromJson(decoded.cast<String, dynamic>());
      }
    } catch (e) {
      debugPrint('Ignoring corrupt saved simulation config: $e');
    }
    return SimFleetConfig();
  }

  /// Fallback for the legacy single-target preferences and for a protocol
  /// name we no longer know: send to the stored endpoint rather than silently
  /// turning the app into a listening server.
  ForwardProtocol _legacyProtocol(String? name) {
    if (name == null) return ForwardProtocol.udpClient;
    return ForwardProtocol.values.firstWhere(
      (p) => p.name == name,
      orElse: () => ForwardProtocol.udpClient,
    );
  }

  /// Persists only the enabled state of a single feed. Toggling a feed from
  /// the UI is a hot path: a full [save] rewrites every preference, and on
  /// Windows each write is synchronous disk I/O on the UI isolate, which
  /// visibly stalls the frame.
  Future<void> saveFeedEnabled(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFeedPrefix + key, value);
  }

  Future<void> saveTheme(AppTheme value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, value.name);
  }

  Future<void> saveLocale(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(_kLocale);
    } else {
      await prefs.setString(_kLocale, value);
    }
  }

  Future<void> saveBasemap(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBasemap, value);
  }

  Future<void> saveShowTrails(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kShowTrails, value);
  }

  Future<void> saveShowVectors(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kShowVectors, value);
  }

  /// Records that the guided tour has been seen. Granular on purpose: it is
  /// called from the tour flow and must not rewrite every preference.
  Future<void> saveOnboardingVersion(int value) async {
    onboardingVersion = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kOnboardingVersion, value);
  }

  Future<void> saveAlwaysOnTop(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAlwaysOnTop, value);
  }

  Future<void> saveKeepInTray(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kKeepInTray, value);
  }

  /// Persists the map camera so it can be restored on the next launch.
  Future<void> saveMapCamera(
    double latitude,
    double longitude,
    double zoom,
  ) async {
    mapLat = latitude;
    mapLon = longitude;
    mapZoom = zoom;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kMapLat, latitude);
    await prefs.setDouble(_kMapLon, longitude);
    await prefs.setDouble(_kMapZoom, zoom);
  }

  /// Records the app version whose changelog has been seen. Granular so a
  /// startup update never rewrites every preference on Windows.
  Future<void> saveChangelogSeenVersion(String value) async {
    changelogSeenVersion = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kChangelogSeenVersion, value);
  }

  Future<void> saveMapClusterEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCluster, value);
  }

  Future<void> saveSendToMap(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSendToMap, value);
  }

  Future<void> saveTargets(List<TargetConfig> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kTargets,
      jsonEncode(value.map((t) => t.toJson()).toList()),
    );
  }

  Future<void> saveSimConfig(SimFleetConfig value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSimulation, jsonEncode(value.toJson()));
  }

  void setLogShowFeedNames(bool value) {
    if (logShowFeedNames == value) return;
    logShowFeedNames = value;
    notifyListeners();
    _saveLogFilters();
  }

  void setLogHideStatus(bool value) {
    if (logHideStatus == value) return;
    logHideStatus = value;
    notifyListeners();
    _saveLogFilters();
  }

  void setLogShowTimestamp(bool value) {
    if (logShowTimestamp == value) return;
    logShowTimestamp = value;
    notifyListeners();
    _saveLogFilters();
  }

  void setLogShowIcons(bool value) {
    if (logShowIcons == value) return;
    logShowIcons = value;
    notifyListeners();
    _saveLogFilters();
  }

  Future<void> _saveLogFilters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kLogShowFeedNames, logShowFeedNames);
    await prefs.setBool(_kLogHideStatus, logHideStatus);
    await prefs.setBool(_kLogShowTimestamp, logShowTimestamp);
    await prefs.setBool(_kLogShowIcons, logShowIcons);
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCluster, mapClusterEnabled);
    await prefs.setBool(_kSendToMap, sendToMap);
    await prefs.setBool(_kDecodeEnabled, decodeEnabled);
    await prefs.setBool(_kValidateChecksum, validateChecksum);
    await prefs.setString(_kTheme, appTheme.name);
    await prefs.setString(_kBasemap, basemapId);
    await prefs.setBool(_kShowTrails, showTrails);
    await prefs.setBool(_kShowVectors, showVectors);
    await prefs.setString(
      _kTargets,
      jsonEncode(targets.map((t) => t.toJson()).toList()),
    );
    final staleFeedKeys = prefs
        .getKeys()
        .where(
          (k) =>
              k.startsWith(_kFeedPrefix) &&
              !feedEnabled.containsKey(k.substring(_kFeedPrefix.length)),
        )
        .toList();
    for (final key in staleFeedKeys) {
      await prefs.remove(key);
    }
    for (final e in feedEnabled.entries) {
      await prefs.setBool(_kFeedPrefix + e.key, e.value);
    }
    await prefs.setString(
      _kCustomFeeds,
      jsonEncode(customFeeds.map((f) => f.toJson()).toList()),
    );
    await prefs.setString(_kSimulation, jsonEncode(simConfig.toJson()));
    await prefs.setString(_kImportFormat, nmeaImportFormat.name);
    await prefs.setString(_kImportTagSource, nmeaImportTagSource);
    await prefs.setBool(_kLogShowFeedNames, logShowFeedNames);
    await prefs.setBool(_kLogHideStatus, logHideStatus);
    await prefs.setBool(_kLogShowTimestamp, logShowTimestamp);
    await prefs.setBool(_kLogShowIcons, logShowIcons);
    await prefs.setBool(_kAlwaysOnTop, alwaysOnTop);
    await prefs.setBool(_kKeepInTray, keepInTray);
    if (mapLat != null && mapLon != null && mapZoom != null) {
      await prefs.setDouble(_kMapLat, mapLat!);
      await prefs.setDouble(_kMapLon, mapLon!);
      await prefs.setDouble(_kMapZoom, mapZoom!);
    } else {
      await prefs.remove(_kMapLat);
      await prefs.remove(_kMapLon);
      await prefs.remove(_kMapZoom);
    }
    if (localeCode == null) {
      await prefs.remove(_kLocale);
    } else {
      await prefs.setString(_kLocale, localeCode!);
    }
  }
}
