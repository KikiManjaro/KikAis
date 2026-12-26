import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import 'boat.dart';
import 'l10n_ext.dart';
import 'widgets.dart';

enum BoatSortMode { name, distance, speed, type }

enum BoatExportFormat { csv, json }

/// Side panel listing the vessels currently displayed on the map.
class BoatListPanel extends StatefulWidget {
  final List<Boat> boats;
  final LatLng mapCenter;
  final ValueChanged<Boat> onSelect;
  final void Function(BoatExportFormat format, List<Boat> boats) onExport;
  final VoidCallback onClose;

  const BoatListPanel({
    super.key,
    required this.boats,
    required this.mapCenter,
    required this.onSelect,
    required this.onExport,
    required this.onClose,
  });

  @override
  State<BoatListPanel> createState() => _BoatListPanelState();
}

class _BoatListPanelState extends State<BoatListPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  BoatSortMode _sort = BoatSortMode.name;
  static const Distance _distance = Distance();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  double _distanceKm(Boat boat) {
    final lat = boat.lat;
    final lon = boat.lon;
    if (lat == null || lon == null) return double.infinity;
    return _distance.as(
      LengthUnit.Kilometer,
      widget.mapCenter,
      LatLng(lat, lon),
    );
  }

  String _formatDistance(double km) {
    if (!km.isFinite) return '';
    if (km < 1) return '${(km * 1000).round()} m';
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }

  List<Boat> _displayedBoats() {
    final q = _query.trim().toLowerCase();
    final list = widget.boats.where((b) {
      if (q.isEmpty) return true;
      if (b.mmsi.toLowerCase().contains(q)) return true;
      if ((b.name ?? '').toLowerCase().contains(q)) return true;
      if ((b.callSign ?? '').toLowerCase().contains(q)) return true;
      if (b.imoNumber?.toString().contains(q) ?? false) return true;
      return false;
    }).toList();

    int compareNullable(num? a, num? b) {
      if (a == null && b == null) return 0;
      if (a == null) return 1;
      if (b == null) return -1;
      return b.compareTo(a);
    }

    switch (_sort) {
      case BoatSortMode.name:
        list.sort(
          (a, b) => (a.name ?? a.mmsi).toLowerCase().compareTo(
            (b.name ?? b.mmsi).toLowerCase(),
          ),
        );
      case BoatSortMode.distance:
        list.sort((a, b) => _distanceKm(a).compareTo(_distanceKm(b)));
      case BoatSortMode.speed:
        list.sort((a, b) => compareNullable(a.sog, b.sog));
      case BoatSortMode.type:
        list.sort((a, b) {
          final typeA = a.vesselType ?? a.kind.name;
          final typeB = b.vesselType ?? b.kind.name;
          final byType = typeA.toLowerCase().compareTo(typeB.toLowerCase());
          if (byType != 0) return byType;
          return (a.name ?? a.mmsi).toLowerCase().compareTo(
            (b.name ?? b.mmsi).toLowerCase(),
          );
        });
    }
    return list;
  }

  IconData _kindIcon(BoatKind kind) => switch (kind) {
    BoatKind.vessel => Icons.directions_boat_outlined,
    BoatKind.aircraft => Icons.flight_outlined,
    BoatKind.aton => Icons.sailing_outlined,
    BoatKind.station => Icons.cell_tower_outlined,
  };

  String _sortLabel(BuildContext context, BoatSortMode mode) {
    final l10n = context.l10n;
    return switch (mode) {
      BoatSortMode.name => l10n.mapBoatSortName,
      BoatSortMode.distance => l10n.mapBoatSortDistance,
      BoatSortMode.speed => l10n.mapBoatSortSpeed,
      BoatSortMode.type => l10n.mapBoatSortType,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final boats = _displayedBoats();

    return Material(
      color: scheme.surface,
      elevation: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
            child: Row(
              children: [
                Icon(Icons.view_list_outlined, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.mapBoatListTitle,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${boats.length}',
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                HoverTooltip(
                  message: l10n.tooltipClose,
                  child: IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onClose,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.mapBoatSearchHint,
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                HoverTooltip(
                  message: l10n.mapBoatSort,
                  child: PopupMenuButton<BoatSortMode>(
                    tooltip: '',
                    icon: const Icon(Icons.sort, size: 20),
                    initialValue: _sort,
                    onSelected: (mode) => setState(() => _sort = mode),
                    itemBuilder: (context) => [
                      for (final mode in BoatSortMode.values)
                        PopupMenuItem<BoatSortMode>(
                          value: mode,
                          child: Row(
                            children: [
                              Icon(
                                mode == _sort
                                    ? Icons.check
                                    : Icons.remove_red_eye_outlined,
                                size: 16,
                                color: mode == _sort ? scheme.primary : null,
                              ),
                              const SizedBox(width: 8),
                              Text(_sortLabel(context, mode)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
            child: Row(
              children: [
                const Spacer(),
                HoverTooltip(
                  message: l10n.tooltipMapExportCsv,
                  child: TextButton.icon(
                    onPressed: () =>
                        widget.onExport(BoatExportFormat.csv, boats),
                    icon: const Icon(Icons.table_chart_outlined, size: 16),
                    label: Text(l10n.mapBoatExportCsv),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ),
                HoverTooltip(
                  message: l10n.tooltipMapExportJson,
                  child: TextButton.icon(
                    onPressed: () =>
                        widget.onExport(BoatExportFormat.json, boats),
                    icon: const Icon(Icons.data_object, size: 16),
                    label: Text(l10n.mapBoatExportJson),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: boats.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.mapBoatListEmpty,
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: boats.length,
                    itemBuilder: (context, index) {
                      final boat = boats[index];
                      final distance = _formatDistance(_distanceKm(boat));
                      final displayName = boat.name?.trim().isNotEmpty == true
                          ? boat.name!.trim()
                          : boat.mmsi;
                      final subtitleParts = <String>[
                        if (displayName != boat.mmsi) boat.mmsi,
                        if (boat.vesselType != null &&
                            boat.vesselType!.isNotEmpty)
                          boat.vesselType!,
                      ];
                      return InkWell(
                        onTap: () => widget.onSelect(boat),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  _kindIcon(boat.kind),
                                  size: 19,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (subtitleParts.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitleParts.join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    boat.sog == null
                                        ? '—'
                                        : '${boat.sog!.toStringAsFixed(1)} kn',
                                    style: textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (distance.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      distance,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
