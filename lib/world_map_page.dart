import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'app_settings.dart';
import 'basemaps.dart';
import 'boat.dart';
import 'boat_export.dart';
import 'boat_focus.dart';
import 'boat_list_panel.dart';
import 'boat_map_layer.dart';
import 'boatmanager.dart';
import 'bubble_boat.dart';
import 'l10n/country_names.dart';
import 'l10n_ext.dart';
import 'onboarding/onboarding_tour.dart';
import 'mid_countries.dart';
import 'offline_basemap.dart';
import 'themes.dart';
import 'widgets.dart';

class MapFilters {
  String? vesselType;
  String? navigationStatus;
  String? country;
  double? minSog;
  double? maxSog;
  bool onlyNamed = false;

  bool get active =>
      vesselType != null ||
      navigationStatus != null ||
      country != null ||
      minSog != null ||
      maxSog != null ||
      onlyNamed;
}

class WorldMapPage extends StatefulWidget {
  /// Overridable for tests (avoids real network tile requests).
  final TileProvider? tileProvider;

  /// Shared selection/follow state with the mini mode.
  final BoatFocusController? focus;

  const WorldMapPage({super.key, this.tileProvider, this.focus});

  @override
  State<WorldMapPage> createState() => WorldMapPageState();
}

class WorldMapPageState extends State<WorldMapPage> {
  static const LatLng _defaultCenter = LatLng(48.8566, 2.3522);
  static const double _defaultZoom = 5.0;

  final MapController _mapController = MapController();
  double _zoom = _defaultZoom;
  bool clusterEnabled = true;
  bool _showBoatList = false;
  String? _followingMmsi;
  MapFilters _filters = MapFilters();
  Boat? _selected;
  String? _hoverName;
  late BoatManager _boatManager;
  late AppSettings _settings;
  late LatLng _initialCenter;
  late double _initialZoom;
  late LatLng _cameraCenter;
  Timer? _cameraSaveTimer;
  int _focusRevision = -1;

  /// Memoized result of [_visibleBoats], keyed by [BoatManager.boatsVersion]
  /// and the current filters so unrelated rebuilds reuse the same list instance
  /// (and [BoatMapLayer] skips re-syncing every animated boat).
  List<Boat>? _cachedVisibleBoats;
  String? _cachedVisibleKey;

  @override
  void initState() {
    super.initState();
    _boatManager = context.read<BoatManager>();
    _settings = context.read<AppSettings>();
    clusterEnabled = _settings.mapClusterEnabled;
    final savedLat = _settings.mapLat;
    final savedLon = _settings.mapLon;
    final savedZoom = _settings.mapZoom;
    final hasValidCamera =
        savedLat != null &&
        savedLon != null &&
        savedZoom != null &&
        savedLat >= -85 &&
        savedLat <= 85 &&
        savedLon >= -180 &&
        savedLon <= 180 &&
        savedZoom >= 2 &&
        savedZoom <= 18;
    _initialCenter = hasValidCamera
        ? LatLng(savedLat, savedLon)
        : _defaultCenter;
    _initialZoom = hasValidCamera ? savedZoom : _defaultZoom;
    _zoom = _initialZoom;
    _cameraCenter = _initialCenter;
    // Defer the BoatManager sync to the first post-frame so setSendToMap's
    // notifyListeners() doesn't fire while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_boatManager.sendToMap != _settings.sendToMap) {
        _boatManager.setSendToMap(_settings.sendToMap);
      }
    });
    _boatManager.addListener(_onBoatsChanged);
    final focus = widget.focus;
    if (focus != null) {
      _focusRevision = focus.requestRevision;
      focus.addListener(_onSharedFocusChanged);
    }
  }

  void _onSharedFocusChanged() {
    final focus = widget.focus;
    if (focus == null || focus.requestRevision == _focusRevision) return;
    _focusRevision = focus.requestRevision;
    final mmsi = focus.selectedMmsi;
    if (mmsi == null) return;
    final boat = _findBoat(mmsi);
    if (boat == null) return;
    final lat = boat.lat;
    final lon = boat.lon;
    final shouldFollow = focus.followingMmsi == mmsi;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (lat != null && lon != null) {
        try {
          final targetZoom = _zoom < 6 ? 7.0 : _zoom;
          _mapController.move(LatLng(lat, lon), targetZoom);
          _zoom = targetZoom;
        } catch (_) {}
      }
      setState(() {
        _selected = boat;
        _followingMmsi = shouldFollow ? mmsi : null;
        _showBoatList = false;
        _hoverName = null;
      });
    });
  }

  void _syncFocusFromMap() {
    widget.focus?.mirrorFromMap(
      selected: _selected?.mmsi,
      following: _followingMmsi,
    );
  }

  @override
  void dispose() {
    widget.focus?.removeListener(_onSharedFocusChanged);
    _boatManager.removeListener(_onBoatsChanged);
    if (_cameraSaveTimer?.isActive ?? false) {
      _cameraSaveTimer!.cancel();
      unawaited(
        _settings.saveMapCamera(
          _cameraCenter.latitude,
          _cameraCenter.longitude,
          _zoom,
        ),
      );
    }
    _cameraSaveTimer = null;
    _mapController.dispose();
    super.dispose();
  }

  void _scheduleCameraSave() {
    _cameraSaveTimer?.cancel();
    _cameraSaveTimer = Timer(const Duration(milliseconds: 500), () {
      _cameraSaveTimer = null;
      _settings.saveMapCamera(
        _cameraCenter.latitude,
        _cameraCenter.longitude,
        _zoom,
      );
    });
  }

  void _onBoatsChanged() {
    if (_followingMmsi == null) return;
    final boat = _findBoat(_followingMmsi!);
    if (boat?.lat == null || boat?.lon == null) return;
    try {
      _mapController.move(LatLng(boat!.lat!, boat.lon!), _zoom);
    } catch (_) {
      // Map not ready yet.
    }
  }

  Boat? _findBoat(String mmsi) {
    for (final b in _boatManager.boats) {
      if (b.mmsi == mmsi) return b;
    }
    return null;
  }

  void toggleMarkers() {
    setState(() {
      clusterEnabled = !clusterEnabled;
    });
    _settings.mapClusterEnabled = clusterEnabled;
    _settings.saveMapClusterEnabled(clusterEnabled);
  }

  void toggleCompute() {
    _boatManager.setSendToMap(!_boatManager.sendToMap);
    _settings.sendToMap = _boatManager.sendToMap;
    _settings.saveSendToMap(_boatManager.sendToMap);
  }

  void _handleClearBoats() {
    _boatManager.clearBoats();
    setState(() {
      _followingMmsi = null;
      _selected = null;
    });
    _syncFocusFromMap();
  }

  void _toggleBoatList() {
    setState(() {
      _showBoatList = !_showBoatList;
      if (_showBoatList) _selected = null;
    });
    if (_showBoatList) _syncFocusFromMap();
  }

  void _selectFromList(Boat boat) {
    final lat = boat.lat;
    final lon = boat.lon;
    if (lat == null || lon == null) return;
    try {
      _mapController.move(LatLng(lat, lon), _zoom);
    } catch (_) {
      // Map not ready yet.
    }
    setState(() {
      _selected = boat;
      _showBoatList = false;
    });
    _syncFocusFromMap();
  }

  Future<void> _exportBoats(BoatExportFormat format, List<Boat> boats) async {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final isCsv = format == BoatExportFormat.csv;
    final ext = isCsv ? 'csv' : 'json';
    try {
      final location = await getSaveLocation(
        suggestedName: 'kikais-vessels-$stamp.$ext',
        acceptedTypeGroups: [
          XTypeGroup(label: ext.toUpperCase(), extensions: [ext]),
        ],
      );
      if (location == null) return;
      final content = isCsv ? vesselsToCsv(boats) : vesselsToJson(boats);
      await File(location.path).writeAsString(content, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.mapExportSuccess(boats.length)),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.mapExportFailed),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  bool _matchesFilters(Boat boat) {
    final f = _filters;
    if (f.onlyNamed && (boat.name == null || boat.name!.isEmpty)) return false;
    if (f.vesselType != null && boat.vesselType != f.vesselType) return false;
    if (f.navigationStatus != null &&
        boat.navigationStatus != f.navigationStatus) {
      return false;
    }
    if (f.country != null && midCountryOf(boat.mmsi) != f.country) return false;
    if (f.minSog != null && (boat.sog == null || boat.sog! < f.minSog!)) {
      return false;
    }
    if (f.maxSog != null && (boat.sog == null || boat.sog! > f.maxSog!)) {
      return false;
    }
    return true;
  }

  List<Boat> _visibleBoats() {
    final filters = _filters;
    final key =
        '${_boatManager.boatsVersion}|${filters.vesselType}|${filters.navigationStatus}|${filters.country}|${filters.minSog}|${filters.maxSog}|${filters.onlyNamed}';
    if (_cachedVisibleKey == key && _cachedVisibleBoats != null) {
      return _cachedVisibleBoats!;
    }
    _cachedVisibleKey = key;
    return _cachedVisibleBoats = _boatManager.boats
        .where((b) => b.lat != null && b.lon != null && _matchesFilters(b))
        .toList();
  }

  Future<String?> _showSearchDialog() async {
    final controller = TextEditingController();
    String? selected;
    await showDialog<String>(
      context: context,
      builder: (ctx) {
        final manager = ctx.read<BoatManager>();
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final q = controller.text.trim().toLowerCase();
            final results = manager.boats.where((b) {
              if (q.isEmpty) return true;
              return (b.name?.toLowerCase().contains(q) ?? false) ||
                  b.mmsi.contains(q) ||
                  (b.imoNumber?.toString().contains(q) ?? false);
            }).toList();
            return AlertDialog(
              title: Text(ctx.l10n.mapSearchVessels),
              content: SizedBox(
                width: 420,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: ctx.l10n.mapSearchHint,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: results.isEmpty
                          ? Center(child: Text(ctx.l10n.mapNoResults))
                          : ListView.builder(
                              itemCount: results.length,
                              itemBuilder: (ctx, i) {
                                final b = results[i];
                                final parts = <String>[
                                  ctx.l10n.mapMmsi(b.mmsi),
                                  if (b.imoNumber != null)
                                    ctx.l10n.mapImo('${b.imoNumber}'),
                                  if (b.vesselType != null) b.vesselType!,
                                ];
                                return ListTile(
                                  dense: true,
                                  title: Text(b.name ?? b.mmsi),
                                  subtitle: Text(parts.join(' · ')),
                                  onTap: () {
                                    selected = b.mmsi;
                                    Navigator.pop(ctx);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(ctx.l10n.fieldCancel),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    return selected;
  }

  Future<void> _handleSearch() async {
    final mmsi = await _showSearchDialog();
    if (mmsi == null || !mounted) return;
    final boat = _findBoat(mmsi);
    if (boat == null) return;
    setState(() => _followingMmsi = mmsi);
    _syncFocusFromMap();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || boat.lat == null || boat.lon == null) return;
      try {
        _mapController.move(LatLng(boat.lat!, boat.lon!), _zoom);
      } catch (_) {}
    });
  }

  /// Opens the filter dialog for the guided tour. The tour closes it without
  /// applying anything.
  Future<void> openFiltersForTour() => _showFiltersDialog();

  Future<void> _showFiltersDialog() async {
    final manager = context.read<BoatManager>();

    final types = <String>{
      for (final b in manager.boats)
        if (b.vesselType != null && b.vesselType!.isNotEmpty) b.vesselType!,
    }.toList()..sort();
    final statuses = <String>{
      for (final b in manager.boats)
        if (b.navigationStatus != null && b.navigationStatus!.isNotEmpty)
          b.navigationStatus!,
    }.toList()..sort();
    final countries = kMidCountries.values.toSet().toList()..sort();

    var draft = MapFilters()
      ..vesselType = _filters.vesselType
      ..navigationStatus = _filters.navigationStatus
      ..country = _filters.country
      ..minSog = _filters.minSog
      ..maxSog = _filters.maxSog
      ..onlyNamed = _filters.onlyNamed;

    final minSogController = TextEditingController(
      text: _filters.minSog?.toString() ?? '',
    );
    final maxSogController = TextEditingController(
      text: _filters.maxSog?.toString() ?? '',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Widget buildDropdown<T>({
            required String label,
            required List<T> options,
            required T? value,
            required String Function(T) labelOf,
            required void Function(T?) onChanged,
          }) {
            return InputDecorator(
              decoration: InputDecoration(labelText: label, isDense: true),
              child: DropdownButton<T>(
                value: value,
                mouseCursor: WidgetStateMouseCursor.clickable,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem<T>(
                    value: null,
                    child: Text(ctx.l10n.mapAllLabel(label.toLowerCase())),
                  ),
                  for (final o in options)
                    DropdownMenuItem<T>(value: o, child: Text(labelOf(o))),
                ],
                onChanged: (v) => setDialogState(() => onChanged(v)),
              ),
            );
          }

          return onboardingStep(
            ctx,
            OnboardingStep.mapFiltersDialog,
            AlertDialog(
              title: Text(ctx.l10n.mapFilters),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buildDropdown<String>(
                        label: ctx.l10n.mapVesselType,
                        options: types,
                        value: draft.vesselType,
                        labelOf: (t) => t,
                        onChanged: (v) => draft.vesselType = v,
                      ),
                      const SizedBox(height: 12),
                      buildDropdown<String>(
                        label: ctx.l10n.mapNavigationStatus,
                        options: statuses,
                        value: draft.navigationStatus,
                        labelOf: (t) => t,
                        onChanged: (v) => draft.navigationStatus = v,
                      ),
                      const SizedBox(height: 12),
                      buildDropdown<String>(
                        label: ctx.l10n.mapCountry,
                        options: countries,
                        value: draft.country,
                        labelOf: (t) => localizedCountryName(t, ctx),
                        onChanged: (v) => draft.country = v,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: minSogController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: ctx.l10n.mapMinSog,
                              ),
                              onChanged: (_) => setDialogState(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: maxSogController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: ctx.l10n.mapMaxSog,
                              ),
                              onChanged: (_) => setDialogState(() {}),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ctx.l10n.mapOnlyNamed),
                        value: draft.onlyNamed,
                        onChanged: (v) =>
                            setDialogState(() => draft.onlyNamed = v),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    draft = MapFilters();
                    minSogController.clear();
                    maxSogController.clear();
                    setDialogState(() {});
                  },
                  child: Text(ctx.l10n.mapReset),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(ctx.l10n.fieldCancel),
                ),
                FilledButton(
                  onPressed: () {
                    draft.minSog = double.tryParse(minSogController.text);
                    draft.maxSog = double.tryParse(maxSogController.text);
                    Navigator.pop(ctx);
                  },
                  child: Text(ctx.l10n.mapApply),
                ),
              ],
            ),
          );
        },
      ),
    );

    setState(() => _filters = draft);
  }

  @override
  Widget build(BuildContext context) {
    final boatManager = context.watch<BoatManager>();
    final settings = context
        .select<
          AppSettings,
          ({
            String basemapId,
            AppTheme appTheme,
            bool showTrails,
            bool showVectors,
          })
        >(
          (s) => (
            basemapId: s.basemapId,
            appTheme: s.appTheme,
            showTrails: s.showTrails,
            showVectors: s.showVectors,
          ),
        );

    final baseMap = settings.basemapId.isEmpty
        ? baseMapById(defaultBasemapIdFor(settings.appTheme))
        : baseMapById(settings.basemapId);
    final boats = boatManager.sendToMap ? _visibleBoats() : const <Boat>[];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isHighContrast = settings.appTheme == AppTheme.highContrast;
    final offlineOcean = isHighContrast
        ? Colors.black
        : (isDark ? const Color(0xFF0E1A24) : const Color(0xFFDCEAF4));
    final offlineLand = isHighContrast
        ? const Color(0xFF1C1C1C)
        : (isDark ? const Color(0xFF263640) : const Color(0xFFE9E4D6));
    final offlineBorder = isHighContrast
        ? Colors.white
        : (isDark ? const Color(0xFF58707E) : const Color(0xFFB5AE9B));

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.tabMap),
        actions: [
          HoverTooltip(
            message: context.l10n.tooltipMapBoatList,
            child: IconButton(
              icon: Icon(
                _showBoatList ? Icons.view_list : Icons.view_list_outlined,
              ),
              color: _showBoatList
                  ? Theme.of(context).colorScheme.primary
                  : null,
              onPressed: _toggleBoatList,
            ),
          ),
          onboardingStep(
            context,
            OnboardingStep.mapSearch,
            HoverTooltip(
              message: context.l10n.tooltipMapSearch,
              child: IconButton(
                icon: const Icon(Icons.search),
                onPressed: _handleSearch,
              ),
            ),
          ),
          onboardingStep(
            context,
            OnboardingStep.mapFilters,
            HoverTooltip(
              message: context.l10n.tooltipMapFilters,
              child: IconButton(
                icon: Icon(
                  Icons.filter_list,
                  color: _filters.active
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: _showFiltersDialog,
              ),
            ),
          ),
          HoverTooltip(
            message: context.l10n.tooltipMapCluster,
            child: IconButton(
              icon: Icon(
                clusterEnabled ? Icons.scatter_plot : Icons.group_work,
              ),
              onPressed: toggleMarkers,
            ),
          ),
          onboardingStep(
            context,
            OnboardingStep.mapTrails,
            HoverTooltip(
              message: context.l10n.tooltipMapTrails,
              child: IconButton(
                icon: Icon(
                  settings.showTrails ? Icons.route : Icons.route_outlined,
                  color: settings.showTrails
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: () => _settings.setShowTrails(!settings.showTrails),
              ),
            ),
          ),
          HoverTooltip(
            message: context.l10n.tooltipMapVectors,
            child: IconButton(
              icon: Icon(
                settings.showVectors ? Icons.explore : Icons.explore_outlined,
                color: settings.showVectors
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              onPressed: () => _settings.setShowVectors(!settings.showVectors),
            ),
          ),
          onboardingStep(
            context,
            OnboardingStep.mapSendToMap,
            HoverTooltip(
              message: context.l10n.tooltipMapSendToMap,
              child: IconButton(
                icon: Icon(
                  boatManager.sendToMap
                      ? Icons.directions_boat
                      : Icons.hide_source_rounded,
                ),
                onPressed: toggleCompute,
              ),
            ),
          ),
          HoverTooltip(
            message: context.l10n.tooltipMapClear,
            child: IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: _handleClearBoats,
            ),
          ),
          HoverTooltip(
            message: context.l10n.tooltipMapBasemap,
            child: PopupMenuButton<String>(
              tooltip: '',
              icon: const Icon(Icons.layers_outlined),
              onSelected: (id) {
                switch (id) {
                  default:
                    _settings.setBasemap(id);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  value: '',
                  child: Row(
                    children: [
                      Icon(
                        settings.basemapId.isEmpty
                            ? Icons.check
                            : Icons.auto_awesome,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(context.l10n.mapAutoBasemap),
                    ],
                  ),
                ),
                for (final b in kBaseMaps)
                  PopupMenuItem<String>(
                    value: b.id,
                    child: Row(
                      children: [
                        Icon(
                          baseMap.id == b.id ? Icons.check : Icons.map_outlined,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(basemapLabel(b, context.l10n)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: _initialZoom,
              // Stop the map on pointer release instead of letting flutter_map's
              // fling inertia slide it away.
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.flingAnimation,
              ),
              backgroundColor: baseMap.offline
                  ? offlineOcean
                  : const Color(0xFFE0E0E0),
              onPositionChanged: (camera, hasGesture) {
                _zoom = camera.zoom;
                _cameraCenter = camera.center;
                _scheduleCameraSave();
              },
            ),
            children: [
              if (baseMap.offline)
                OfflineWorldLayer(
                  landColor: offlineLand,
                  borderColor: offlineBorder,
                )
              else
                TileLayer(
                  urlTemplate: baseMap.urlTemplate,
                  subdomains: baseMap.subdomains,
                  tileProvider:
                      widget.tileProvider ?? CancellableNetworkTileProvider(),
                  userAgentPackageName: 'com.kikimanjaro.kikais',
                ),
              BoatMapLayer(
                boats: boats,
                clusterEnabled: clusterEnabled,
                showTrails: settings.showTrails,
                showVectors: settings.showVectors,
                onBoatTap: (boat) {
                  setState(() => _selected = boat);
                  _syncFocusFromMap();
                },
                onClusterTap: (latLng) {
                  try {
                    _mapController.move(latLng, _zoom + 1);
                  } catch (_) {}
                },
                onBoatHover: (boat) {
                  final name = boat?.name?.trim().isNotEmpty == true
                      ? boat!.name!.trim()
                      : (boat != null
                            ? context.l10n.mapMmsiHover(boat.mmsi)
                            : null);
                  if (name != _hoverName) {
                    setState(() => _hoverName = name);
                  }
                },
              ),
              SimpleAttributionWidget(
                source: Text(
                  baseMap.attribution,
                  style: const TextStyle(fontSize: 10),
                ),
                alignment: Alignment.bottomLeft,
              ),
            ],
          ),
          if (_followingMmsi != null)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.my_location,
                          size: 16,
                          color: Colors.lightBlueAccent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.l10n.mapFollowing(_followingMmsi!),
                          style: const TextStyle(fontSize: 13),
                        ),
                        HoverTooltip(
                          message: context.l10n.tooltipClose,
                          child: IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              setState(() => _followingMmsi = null);
                              _syncFocusFromMap();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_hoverName != null)
            Positioned(
              top: 8,
              right: 12,
              child: Material(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    _hoverName!,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            right: _showBoatList ? 0 : -360,
            top: 0,
            bottom: 0,
            width: 340,
            child: IgnorePointer(
              ignoring: !_showBoatList,
              child: _showBoatList
                  ? BoatListPanel(
                      boats: boats,
                      mapCenter: _cameraCenter,
                      onSelect: _selectFromList,
                      onExport: _exportBoats,
                      onClose: _toggleBoatList,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            left: _selected != null ? 0 : -360,
            top: 0,
            bottom: 0,
            width: 340,
            child: IgnorePointer(
              ignoring: _selected == null,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(12),
                  ),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: _selected == null
                    ? const SizedBox.shrink()
                    : BoatInfoBubble(
                        boat: _selected!,
                        onClose: () {
                          setState(() => _selected = null);
                          _syncFocusFromMap();
                        },
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
