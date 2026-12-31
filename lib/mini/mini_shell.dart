import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_settings.dart';
import '../boat.dart';
import '../boat_focus.dart';
import '../boatmanager.dart';
import '../decoder_tools.dart';
import '../documentation_page.dart';
import '../l10n_ext.dart';
import '../message_stats.dart';
import '../themes.dart';
import '../tools/binary_inspector_tool.dart';
import '../tools/checksum_tool.dart';
import '../tools/eta_calculator_tool.dart';
import '../tools/mmsi_lookup_tool.dart';
import '../tools/nmea_decoder_tool.dart';
import '../tools/radio_range_tool.dart';
import '../tools/speed_converter_tool.dart';
import '../tools/text_to_binary_tool.dart';
import '../widgets.dart';
import 'mini_common.dart';
import 'mini_data_lenses.dart';
import 'mini_map_lens.dart';
import 'mini_runtime.dart';
import 'mini_study_lenses.dart';
import 'window_chrome.dart';

const List<IconData> _tabIcons = [
  Icons.radio_outlined,
  Icons.outbox_outlined,
  Icons.map_outlined,
  Icons.edit_note_outlined,
  Icons.manage_search_outlined,
  Icons.bar_chart_outlined,
  Icons.bubble_chart_outlined,
  Icons.menu_book_outlined,
];

const List<IconData> _selectedTabIcons = [
  Icons.radio,
  Icons.outbox,
  Icons.map,
  Icons.edit_note,
  Icons.manage_search,
  Icons.bar_chart,
  Icons.bubble_chart,
  Icons.menu_book,
];

class MiniShell extends StatefulWidget {
  final int currentIndex;
  final MiniRuntime runtime;
  final BoatFocusController boatFocus;
  final bool pinned;
  final bool canPin;
  final bool canMinimize;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onExpand;
  final VoidCallback onMinimize;
  final VoidCallback? onTogglePin;
  final TileProvider? mapTileProvider;
  final bool nativeChrome;
  final String version;

  const MiniShell({
    super.key,
    required this.currentIndex,
    required this.runtime,
    required this.boatFocus,
    required this.pinned,
    required this.canPin,
    required this.canMinimize,
    required this.onTabSelected,
    required this.onExpand,
    required this.onMinimize,
    this.onTogglePin,
    this.mapTileProvider,
    this.nativeChrome = true,
    this.version = '',
  });

  @override
  State<MiniShell> createState() => MiniShellState();
}

class MiniShellState extends State<MiniShell> {
  final Set<int> _visited = {};
  DecoderTool? _activeTool;
  int? _activeDocsChapter;
  int? _activeEditorType;

  bool get _hasRoute =>
      _activeTool != null ||
      _activeDocsChapter != null ||
      _activeEditorType != null;

  DecoderTool? get activeTool => _activeTool;
  int? get activeDocsChapter => _activeDocsChapter;
  int? get activeEditorType => _activeEditorType;

  void openTool(DecoderTool tool) {
    setState(() {
      _activeDocsChapter = null;
      _activeEditorType = null;
      _activeTool = tool;
    });
  }

  void openDocsChapter(int index) {
    setState(() {
      _activeTool = null;
      _activeEditorType = null;
      _activeDocsChapter = index;
    });
  }

  void openEditor(int type) {
    setState(() {
      _activeTool = null;
      _activeDocsChapter = null;
      _activeEditorType = type;
    });
  }

  void closeRoute() {
    if (!_hasRoute) return;
    setState(() {
      _activeTool = null;
      _activeDocsChapter = null;
      _activeEditorType = null;
    });
  }

  @override
  void initState() {
    super.initState();
    _visited.add(widget.currentIndex);
  }

  @override
  void didUpdateWidget(MiniShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.add(widget.currentIndex);
    if (oldWidget.currentIndex != widget.currentIndex && _hasRoute) {
      _activeTool = null;
      _activeDocsChapter = null;
      _activeEditorType = null;
    }
  }

  Widget _lens(int index) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    return switch (index) {
      0 => ReceptionLens(runtime: widget.runtime),
      1 => SendLens(runtime: widget.runtime),
      2 => MiniMapLens(
        focus: widget.boatFocus,
        tileProvider: widget.mapTileProvider,
      ),
      3 => EditorLens(
        runtime: widget.runtime,
        onPickType: openEditor,
        onOpenEditor: () => openEditor(1),
      ),
      4 => ToolsLens(runtime: widget.runtime, onOpenTool: openTool),
      5 => const StatsLens(),
      6 => SimulationLens(runtime: widget.runtime),
      7 => DocsLens(runtime: widget.runtime, onOpenChapter: openDocsChapter),
      _ => const SizedBox.shrink(),
    };
  }

  String? _routeTitle(BuildContext context) {
    final l10n = context.l10n;
    if (_activeTool != null) return _activeTool!.title(l10n);
    if (_activeDocsChapter != null) {
      final chapters = documentationChapters(l10n);
      if (_activeDocsChapter! >= 0 && _activeDocsChapter! < chapters.length) {
        return chapters[_activeDocsChapter!].title;
      }
      return l10n.tabDocs;
    }
    if (_activeEditorType != null) return l10n.tabEditor;
    return null;
  }

  Widget _buildRoute(BuildContext context) {
    final tool = _activeTool;
    if (tool != null) {
      return _MiniToolRoute(tool: tool);
    }
    final chapter = _activeDocsChapter;
    if (chapter != null) {
      return DocumentationPage(
        key: ValueKey('mini-docs-route-$chapter'),
        onOpenTab: (_) {},
        compactChapter: chapter,
      );
    }
    final editorType = _activeEditorType;
    if (editorType != null) {
      final builder = widget.runtime.editorBuilder;
      if (builder == null) return const SizedBox.shrink();
      return KeyedSubtree(
        key: ValueKey('mini-editor-route-$editorType'),
        child: builder(editorType),
      );
    }
    return const SizedBox.shrink();
  }

  void _selectTab(int index) {
    if (_hasRoute) closeRoute();
    widget.onTabSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final routeTitle = _routeTitle(context);
    return appWindowFrame(
      native: widget.nativeChrome,
      width: 1,
      color: scheme.outlineVariant,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Column(
          children: [
            _MiniTopStrip(
              runtime: widget.runtime,
              focus: widget.boatFocus,
              pinned: widget.pinned,
              onTogglePin: widget.onTogglePin,
              canMinimize: widget.canMinimize,
              onExpand: widget.onExpand,
              onMinimize: widget.onMinimize,
              onOpenPalette: widget.runtime.onOpenPalette,
              onShowMap: () => _selectTab(2),
              nativeChrome: widget.nativeChrome,
              version: widget.version,
              routeTitle: routeTitle,
              onBack: _hasRoute ? closeRoute : null,
            ),
            const MiniDivider(),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: _hasRoute,
                    child: TickerMode(
                      enabled: !_hasRoute,
                      child: IndexedStack(
                        index: widget.currentIndex,
                        children: [
                          for (var i = 0; i < 8; i++)
                            TickerMode(
                              enabled: i == widget.currentIndex,
                              child: _lens(i),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_hasRoute) _buildRoute(context),
                ],
              ),
            ),
            const MiniDivider(),
            SizedBox(
              height: 34,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 8; i++)
                      _MiniRailButton(
                        key: ValueKey('mini-rail-$i'),
                        icon: _tabIcons[i],
                        selectedIcon: _selectedTabIcons[i],
                        tooltip: _tabLabel(context, i),
                        selected: i == widget.currentIndex,
                        onPressed: () => _selectTab(i),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniToolRoute extends StatelessWidget {
  final DecoderTool tool;

  const _MiniToolRoute({required this.tool});

  @override
  Widget build(BuildContext context) {
    return switch (tool) {
      DecoderTool.decoder => const NmeaDecoderTool(),
      DecoderTool.checksum => const ChecksumTool(),
      DecoderTool.mmsi => const MmsiLookupTool(),
      DecoderTool.speed => const SpeedConverterTool(),
      DecoderTool.binary => const BinaryInspectorTool(),
      DecoderTool.eta => const EtaCalculatorTool(),
      DecoderTool.radio => const RadioRangeTool(),
      DecoderTool.textToBinary => const TextToBinaryTool(),
    };
  }
}

String _tabLabel(BuildContext context, int index) {
  final l10n = context.l10n;
  return switch (index) {
    0 => l10n.tabReception,
    1 => l10n.tabSend,
    2 => l10n.tabMap,
    3 => l10n.tabEditor,
    4 => l10n.tabTools,
    5 => l10n.tabStats,
    6 => l10n.tabSimulation,
    7 => l10n.tabDocs,
    _ => '',
  };
}

class _MiniRailButton extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  const _MiniRailButton({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: HoverTooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          selected: selected,
          label: tooltip,
          child: Material(
            color: selected
                ? scheme.primaryContainer.withValues(alpha: 0.8)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onPressed,
              child: SizedBox(
                width: 30,
                height: 28,
                child: Icon(
                  selected ? selectedIcon : icon,
                  size: 17,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  const _TopIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 16,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return HoverTooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(5),
            onTap: onPressed,
            child: SizedBox(
              width: 28,
              height: 28,
              child: Icon(
                icon,
                size: size,
                color: enabled
                    ? (color ?? scheme.onSurfaceVariant)
                    : scheme.onSurfaceVariant.withValues(alpha: 0.35),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniUtilityMenu extends StatelessWidget {
  final MiniRuntime runtime;

  const _MiniUtilityMenu({required this.runtime});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final settings = context.watch<AppSettings>();
    final currentTheme = settings.appTheme;
    final localeCode = settings.localeCode;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        visualDensity: VisualDensity.compact,
      ),
      alignmentOffset: const Offset(-170, 2),
      menuChildren: [
        MenuItemButton(
          key: const ValueKey('mini-menu-update'),
          leadingIcon: const Icon(Icons.system_update_alt, size: 16),
          onPressed: runtime.onCheckUpdates,
          child: Text(
            l10n.updateCheckForUpdates,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SubmenuButton(
          leadingIcon: const Icon(Icons.language, size: 16),
          menuChildren: [
            MenuItemButton(
              onPressed: () => settings.setLocale(null),
              leadingIcon: Icon(
                localeCode == null ? Icons.check : Icons.language,
                size: 16,
              ),
              child: Text(
                l10n.languageSystem,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            for (final code in kSupportedLocaleCodes)
              MenuItemButton(
                onPressed: () => settings.setLocale(code),
                leadingIcon: Icon(
                  code == localeCode ? Icons.check : Icons.language,
                  size: 16,
                ),
                child: Text(
                  languageDisplayName(l10n, code),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
          child: Text(l10n.menuLanguage, style: const TextStyle(fontSize: 12)),
        ),
        SubmenuButton(
          leadingIcon: const Icon(Icons.brightness_6, size: 16),
          menuChildren: [
            for (final theme in AppTheme.values)
              MenuItemButton(
                onPressed: () => settings.setTheme(theme),
                leadingIcon: Icon(
                  theme == currentTheme ? Icons.check : theme.icon,
                  size: 16,
                ),
                child: Text(
                  themeDisplayName(l10n, theme),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
          child: Text(l10n.menuTheme, style: const TextStyle(fontSize: 12)),
        ),
        const Divider(height: 1),
        MenuItemButton(
          leadingIcon: const Icon(Icons.settings_outlined, size: 16),
          onPressed: runtime.onOpenBackup,
          child: Text(l10n.menuBackup, style: const TextStyle(fontSize: 12)),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.history, size: 16),
          onPressed: runtime.onOpenChangelog,
          child: Text(
            l10n.tooltipChangelog,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.info_outline, size: 16),
          onPressed: runtime.onOpenAbout,
          child: Text(l10n.tooltipAbout, style: const TextStyle(fontSize: 12)),
        ),
        const Divider(height: 1),
        MenuItemButton(
          key: const ValueKey('mini-menu-keep-in-tray'),
          leadingIcon: Icon(
            settings.keepInTray
                ? Icons.check_box
                : Icons.check_box_outline_blank,
            size: 16,
          ),
          onPressed: () => settings.setKeepInTray(!settings.keepInTray),
          child: Text(
            l10n.menuKeepInTray,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        if (settings.keepInTray && runtime.onHideToTray != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.visibility_off_outlined, size: 16),
            onPressed: runtime.onHideToTray,
            child: Text(l10n.trayHide, style: const TextStyle(fontSize: 12)),
          ),
      ],
      builder: (context, controller, child) => _TopIconButton(
        key: const ValueKey('mini-more-button'),
        icon: Icons.more_horiz,
        tooltip: l10n.miniMoreTooltip,
        onPressed: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        },
      ),
    );
  }
}

class _MiniTopStrip extends StatelessWidget {
  final MiniRuntime runtime;
  final BoatFocusController focus;
  final bool pinned;
  final VoidCallback? onTogglePin;
  final bool canMinimize;
  final VoidCallback onExpand;
  final VoidCallback onMinimize;
  final VoidCallback onOpenPalette;
  final VoidCallback onShowMap;
  final bool nativeChrome;
  final String version;
  final String? routeTitle;
  final VoidCallback? onBack;

  const _MiniTopStrip({
    required this.runtime,
    required this.focus,
    required this.pinned,
    required this.onTogglePin,
    required this.canMinimize,
    required this.onExpand,
    required this.onMinimize,
    required this.onOpenPalette,
    required this.onShowMap,
    required this.nativeChrome,
    required this.version,
    required this.routeTitle,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final appColors =
        Theme.of(context).extension<AppColors>() ?? AppColors.dark;
    final versionText = version.isEmpty ? '' : 'v$version';
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          const SizedBox(width: 6),
          const ImageIcon(AssetImage('resources/FireBoat2.png'), size: 16),
          const SizedBox(width: 4),
          Text(
            'KikAis',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          if (versionText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: HoverTooltip(
                message: l10n.tooltipChangelog,
                child: InkWell(
                  key: const ValueKey('mini-version-button'),
                  borderRadius: BorderRadius.circular(4),
                  onTap: runtime.onOpenChangelog,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      versionText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 6),
          ValueListenableBuilder<bool>(
            valueListenable: runtime.receptionRunning,
            builder: (context, running, _) => Semantics(
              label: running
                  ? l10n.tooltipReceptionStop
                  : l10n.tooltipReceptionStart,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: running ? appColors.success : scheme.outline,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 5),
          if (onBack != null)
            _TopIconButton(
              key: const ValueKey('mini-back-button'),
              icon: Icons.arrow_back,
              tooltip: l10n.miniBackTooltip,
              onPressed: onBack,
              size: 15,
            ),
          if (onBack != null) const SizedBox(width: 1),
          Expanded(
            child: onBack != null
                ? Text(
                    routeTitle ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : appWindowDragArea(
                    native: nativeChrome,
                    onDoubleTap: onExpand,
                    child: ListenableBuilder(
                      listenable: focus,
                      builder: (context, _) {
                        context.select<BoatManager, int>((b) => b.boatsVersion);
                        final boats = context.read<BoatManager>().boats;
                        final boat = _focusedBoat(boats, focus.selectedMmsi);
                        if (boat != null) {
                          return GestureDetector(
                            key: const ValueKey('mini-focus-chip'),
                            behavior: HitTestBehavior.opaque,
                            onTap: onShowMap,
                            child: HoverTooltip(
                              message:
                                  '${boat.name?.trim().isNotEmpty == true ? boat.name!.trim() : boat.mmsi} · ${boat.mmsi}',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.my_location,
                                    size: 12,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '${boat.name?.trim().isNotEmpty == true ? boat.name!.trim() : boat.mmsi}'
                                      '  ${boat.sog == null ? '--' : boat.sog!.toStringAsFixed(1)}kn'
                                      '  ${boat.cog == null ? '---' : boat.cog!.round().toString().padLeft(3, '0')}°',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ),
                            ),
                          );
                        }
                        final stats = context.select<MessageStats, double>(
                          (s) => s.messagesPerSecond,
                        );
                        final vessels = boats.length;
                        return IgnorePointer(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${l10n.statsPerSecond(stats.toStringAsFixed(0))} · $vessels',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
          _TopIconButton(
            key: const ValueKey('mini-command-button'),
            icon: Icons.search,
            tooltip: l10n.tooltipMiniCommands,
            onPressed: onOpenPalette,
          ),
          if (onTogglePin != null)
            _TopIconButton(
              key: const ValueKey('mini-pin-button'),
              icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
              tooltip: l10n.tooltipAlwaysOnTop,
              onPressed: onTogglePin,
              size: 15,
              color: pinned ? scheme.primary : null,
            ),
          _MiniUtilityMenu(runtime: runtime),
          _TopIconButton(
            key: const ValueKey('mini-expand-button'),
            icon: Icons.open_in_full,
            tooltip: l10n.tooltipMiniExpand,
            onPressed: onExpand,
            size: 15,
          ),
          if (canMinimize)
            _TopIconButton(
              key: const ValueKey('mini-minimize-button'),
              icon: Icons.remove,
              tooltip: l10n.tooltipMiniMinimize,
              onPressed: onMinimize,
            ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Boat? _focusedBoat(List<Boat> boats, String? mmsi) {
    if (mmsi == null) return null;
    for (final boat in boats) {
      if (boat.mmsi == mmsi) return boat;
    }
    return null;
  }
}
