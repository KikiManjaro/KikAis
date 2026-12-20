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
    mapClusterEnabled = prefs.getBool(_kCluster) ?? true;
    sendToMap = prefs.getBool(_kSendToMap) ?? false;
    decodeEnabled = prefs.getBool(_kDecodeEnabled) ?? true;
    validateChecksum = prefs.getBool(_kValidateChecksum) ?? true;
    final themeName = prefs.getString(_kTheme);
    if (themeName != null) {
      appTheme = AppTheme.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => AppTheme.dark,
      );
    }
    basemapId = prefs.getString(_kBasemap) ?? '';
    showTrails = prefs.getBool(_kShowTrails) ?? true;
    showVectors = prefs.getBool(_kShowVectors) ?? true;

    final rawTargets = prefs.getString(_kTargets);
    if (rawTargets != null && rawTargets.isNotEmpty) {
      targets = (jsonDecode(rawTargets) as List)
          .map((e) => TargetConfig.fromJson(e as Map<String, dynamic>))
          .toList();
    } else if (prefs.getString(_kHost) != null) {
      targets = [
        TargetConfig(
          id: TargetConfig.newId(),
          name: 'Default',
          protocol: _legacyProtocol(prefs.getString(_kProtocol)),
          host: prefs.getString(_kHost) ?? '127.0.0.1',
          port: prefs.getInt(_kPort) ?? 33333,
          enabled: true,
        ),
      ];
    } else {
      targets = [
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

    feedEnabled
      ..clear()
      ..addAll({
        for (final k in prefs.getKeys().where(
          (k) => k.startsWith(_kFeedPrefix),
        ))
          k.substring(_kFeedPrefix.length): prefs.getBool(k) ?? false,
      });

    final raw = prefs.getString(_kCustomFeeds);
    customFeeds = raw == null
        ? []
        : (jsonDecode(raw) as List)
              .map((e) => FeedDef.fromJson(e as Map<String, dynamic>))
              .toList();

    final simRaw = prefs.getString(_kSimulation);
    if (simRaw != null && simRaw.isNotEmpty) {
      simConfig = SimFleetConfig.fromJson(
        jsonDecode(simRaw) as Map<String, dynamic>,
      );
    }

    nmeaImportFormat = NmeaFormat.values.firstWhere(
      (f) => f.name == prefs.getString(_kImportFormat),
      orElse: () => NmeaFormat.passthrough,
    );
    nmeaImportTagSource = prefs.getString(_kImportTagSource) ?? 'KIKAIS';
    localeCode = prefs.getString(_kLocale);
    logShowFeedNames = prefs.getBool(_kLogShowFeedNames) ?? true;
    logHideStatus = prefs.getBool(_kLogHideStatus) ?? false;
    logShowTimestamp = prefs.getBool(_kLogShowTimestamp) ?? true;
    logShowIcons = prefs.getBool(_kLogShowIcons) ?? true;
    onboardingVersion = prefs.getInt(_kOnboardingVersion) ?? 0;
    changelogSeenVersion = prefs.getString(_kChangelogSeenVersion);
    alwaysOnTop = prefs.getBool(_kAlwaysOnTop) ?? false;
    mapLat = prefs.getDouble(_kMapLat);
    mapLon = prefs.getDouble(_kMapLon);
    mapZoom = prefs.getDouble(_kMapZoom);

    notifyListeners();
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
