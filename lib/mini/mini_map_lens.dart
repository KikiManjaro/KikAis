import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_settings.dart';
import '../basemaps.dart';
import '../boat.dart';
import '../boat_focus.dart';
import '../boat_map_layer.dart';
import '../boatmanager.dart';
import '../l10n_ext.dart';
import '../offline_basemap.dart';
import '../themes.dart';
import 'mini_common.dart';

class MiniMapLens extends StatefulWidget {
  final BoatFocusController focus;
  final TileProvider? tileProvider;

  const MiniMapLens({super.key, required this.focus, this.tileProvider});

  @override
  State<MiniMapLens> createState() => _MiniMapLensState();
}

class _MiniMapLensState extends State<MiniMapLens> {
  final MapController _mapController = MapController();
  double _zoom = 2.5;
  String? _lastFollowedPosition;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppSettings>();
    _zoom = settings.mapZoom ?? 2.5;
    widget.focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focus.removeListener(_onFocusChanged);
    _mapController.dispose();
    super.dispose();
  }

  Boat? _findBoat(String? mmsi, Iterable<Boat> boats) {
    if (mmsi == null) return null;
    for (final boat in boats) {
      if (boat.mmsi == mmsi) return boat;
    }
    return null;
  }

  void _moveToBoat(Boat? boat, {bool raiseZoom = false}) {
    if (boat?.lat == null || boat?.lon == null) return;
    final targetZoom = raiseZoom && _zoom < 6 ? 7.0 : _zoom;
    try {
      _mapController.move(LatLng(boat!.lat!, boat.lon!), targetZoom);
      _zoom = targetZoom;
    } catch (_) {
      // The map is not laid out yet; the next build moves again.
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final boats = context.read<BoatManager>().boats;
    final boat = _findBoat(widget.focus.selectedMmsi, boats);
    _lastFollowedPosition = boat == null
        ? null
        : '${boat.mmsi}|${boat.lat}|${boat.lon}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moveToBoat(boat, raiseZoom: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.watch<AppSettings>();
    final manager = context.watch<BoatManager>();
    final positioned = [
      for (final boat in manager.boats)
        if (boat.lat != null && boat.lon != null) boat,
    ];
    final focused = _findBoat(widget.focus.selectedMmsi, positioned);
    final boats = manager.sendToMap ? positioned : [?focused];
    final selected = _findBoat(widget.focus.selectedMmsi, boats);
    final following = _findBoat(widget.focus.followingMmsi, boats);
    if (following != null && following.lat != null && following.lon != null) {
      final position = '${following.mmsi}|${following.lat}|${following.lon}';
      if (position != _lastFollowedPosition) {
        _lastFollowedPosition = position;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _moveToBoat(following);
        });
      }
    }
    if (_lastFollowedPosition == null && selected != null) {
      _lastFollowedPosition =
          '${selected.mmsi}|${selected.lat}|${selected.lon}';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _moveToBoat(selected, raiseZoom: _zoom < 6);
      });
    }

    final baseMap = baseMapById(
      settings.basemapId.isEmpty
          ? defaultBasemapIdFor(settings.appTheme)
          : settings.basemapId,
    );
    final initialBoat = selected ?? following;
    final hasInitialBoat =
        initialBoat != null &&
        initialBoat.lat != null &&
        initialBoat.lon != null;
    final initialCenter = hasInitialBoat
        ? LatLng(initialBoat.lat!, initialBoat.lon!)
        : settings.mapLat != null && settings.mapLon != null
        ? LatLng(settings.mapLat!, settings.mapLon!)
        : const LatLng(0, 0);
    final initialZoom = hasInitialBoat ? (_zoom < 6 ? 7.0 : _zoom) : _zoom;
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

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: initialZoom,
            minZoom: 1,
            maxZoom: 18,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.flingAnimation,
            ),
            backgroundColor: baseMap.offline
                ? offlineOcean
                : const Color(0xFFE0E0E0),
            onPositionChanged: (camera, hasGesture) {
              _zoom = camera.zoom;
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
              // Clusters keep a 420 px map readable even with thousands of
              // vessels; the full map keeps the user's clustering preference.
              clusterEnabled: true,
              showTrails: settings.showTrails,
              showVectors: settings.showVectors,
              onBoatTap: (boat) => widget.focus.focus(boat.mmsi),
              onClusterTap: (latLng) {
                final next = (_zoom + 1).clamp(1.0, 18.0);
                try {
                  _mapController.move(latLng, next);
                  _zoom = next;
                } catch (_) {}
              },
            ),
          ],
        ),
        Positioned(
          left: 4,
          bottom: 2,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                child: Text(
                  baseMap.attribution,
                  style: const TextStyle(fontSize: 7, color: Colors.white70),
                ),
              ),
            ),
          ),
        ),
        if (selected != null)
          Positioned(
            left: 5,
            right: 5,
            top: 5,
            child: _SelectedVesselStrip(
              boat: selected,
              following: widget.focus.followingMmsi == selected.mmsi,
              onToggleFollow: () {
                if (widget.focus.followingMmsi == selected.mmsi) {
                  widget.focus.releaseFollow();
                } else {
                  widget.focus.focus(selected.mmsi);
                }
              },
              onClose: widget.focus.clear,
            ),
          )
        else if (boats.isEmpty)
          Positioned(
            left: 8,
            right: 8,
            top: 6,
            child: IgnorePointer(
              child: Center(child: _MapChip(text: l10n.miniNoVessels)),
            ),
          ),
      ],
    );
  }
}

class _SelectedVesselStrip extends StatelessWidget {
  final Boat boat;
  final bool following;
  final VoidCallback onToggleFollow;
  final VoidCallback onClose;

  const _SelectedVesselStrip({
    required this.boat,
    required this.following,
    required this.onToggleFollow,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final name = boat.name?.trim().isNotEmpty == true
        ? boat.name!.trim()
        : boat.mmsi;
    final sog = boat.sog == null ? '--' : boat.sog!.toStringAsFixed(1);
    final cog = boat.cog == null
        ? '---'
        : boat.cog!.round().toString().padLeft(3, '0');
    return Material(
      key: const ValueKey('mini-map-selected'),
      color: scheme.surface.withValues(alpha: 0.93),
      elevation: 3,
      shadowColor: Colors.black45,
      borderRadius: BorderRadius.circular(7),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${boat.mmsi} · $sog kn · $cog°',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            MiniIconButton(
              key: const ValueKey('mini-map-follow'),
              icon: following ? Icons.my_location : Icons.location_searching,
              tooltip: following ? l10n.miniUnfollow : l10n.miniFollow,
              onPressed: onToggleFollow,
              size: 15,
            ),
            MiniIconButton(
              key: const ValueKey('mini-map-clear'),
              icon: Icons.close,
              tooltip: l10n.tooltipClose,
              onPressed: onClose,
              size: 15,
            ),
          ],
        ),
      ),
    );
  }
}

class _MapChip extends StatelessWidget {
  final String text;

  const _MapChip({required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
