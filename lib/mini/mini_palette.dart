import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n_ext.dart';
import '../widgets.dart';
import 'mini_command.dart';
import 'mini_common.dart';

class MiniCommandPalette extends StatefulWidget {
  final List<MiniCommand> commands;
  final ValueChanged<MiniCommand> onSelected;
  final ValueChanged<MiniCommand>? onOpenInFull;
  final VoidCallback onClose;

  const MiniCommandPalette({
    super.key,
    required this.commands,
    required this.onSelected,
    this.onOpenInFull,
    required this.onClose,
  });

  @override
  State<MiniCommandPalette> createState() => _MiniCommandPaletteState();
}

class _MiniCommandPaletteState extends State<MiniCommandPalette> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'mini-palette');
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _selectedRowKey = GlobalKey();
  String _query = '';
  int _selectedIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollSelectedIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _selectedRowKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.4,
        duration: const Duration(milliseconds: 80),
      );
    });
  }

  void _move(int delta) {
    final results = searchMiniCommands(widget.commands, _query);
    if (results.isEmpty) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta) % results.length;
      if (_selectedIndex < 0) _selectedIndex += results.length;
    });
    _scrollSelectedIntoView();
  }

  void _accept(MiniCommand command, {bool openInFull = false}) {
    if (openInFull && widget.onOpenInFull != null) {
      widget.onOpenInFull!(command);
    } else {
      widget.onSelected(command);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  IconData _iconFor(MiniCommand command) {
    return switch (command.kind) {
      MiniCommandKind.vessel => Icons.directions_boat_outlined,
      MiniCommandKind.tab => switch (command.tabIndex) {
        0 => Icons.radio_outlined,
        1 => Icons.outbox_outlined,
        2 => Icons.map_outlined,
        3 => Icons.edit_note_outlined,
        4 => Icons.manage_search_outlined,
        5 => Icons.bar_chart_outlined,
        6 => Icons.bubble_chart_outlined,
        7 => Icons.menu_book_outlined,
        _ => Icons.tab_outlined,
      },
      MiniCommandKind.tool => command.tool?.icon ?? Icons.build_outlined,
      MiniCommandKind.doc => Icons.menu_book_outlined,
      MiniCommandKind.action => switch (command.action) {
        MiniAction.expand => Icons.open_in_full,
        MiniAction.mini => Icons.picture_in_picture_alt_outlined,
        MiniAction.minimize => Icons.remove,
        MiniAction.toggleReception => Icons.sensors,
        MiniAction.startSimulation ||
        MiniAction.stopSimulation => Icons.science_outlined,
        MiniAction.nextTheme => Icons.brightness_6_outlined,
        MiniAction.addSource => Icons.add,
        MiniAction.addDestination => Icons.add,
        MiniAction.checkUpdates => Icons.system_update_alt,
        MiniAction.openBackup => Icons.settings_outlined,
        MiniAction.openAbout => Icons.info_outline,
        MiniAction.openChangelog => Icons.history,
        MiniAction.hideToTray => Icons.visibility_off_outlined,
        MiniAction.toggleKeepInTray => Icons.notifications_active_outlined,
        null => Icons.bolt_outlined,
      },
    };
  }

  Color _tintFor(MiniCommand command, ColorScheme scheme) {
    return switch (command.kind) {
      MiniCommandKind.vessel => const Color(0xFF3B82F6),
      MiniCommandKind.tab => scheme.primary,
      MiniCommandKind.tool => const Color(0xFF8B5CF6),
      MiniCommandKind.doc => const Color(0xFF14B8A6),
      MiniCommandKind.action => const Color(0xFFF59E0B),
    };
  }

  InlineSpan _highlightLabel(
    MiniCommand command,
    Set<int> matched,
    TextStyle base,
    TextStyle highlight,
  ) {
    if (matched.isEmpty) return TextSpan(text: command.label, style: base);
    final spans = <TextSpan>[];
    final buffer = StringBuffer();
    bool? active;
    var runeIndex = 0;
    void flush() {
      if (buffer.isEmpty || active == null) return;
      spans.add(
        TextSpan(text: buffer.toString(), style: active ? highlight : base),
      );
      buffer.clear();
    }

    for (final rune in command.label.runes) {
      final isMatch = matched.contains(runeIndex);
      if (active != null && active != isMatch) {
        flush();
      }
      active = isMatch;
      buffer.write(String.fromCharCode(rune));
      runeIndex++;
    }
    flush();
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final results = searchMiniCommands(widget.commands, _query);
    final selected = results.isEmpty
        ? -1
        : _selectedIndex.clamp(0, results.length - 1);
    final searching = foldForSearch(_query).isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 430;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final panelMaxWidth = compact ? 640.0 : 660.0;
        final panelMaxHeight = compact
            ? constraints.maxHeight - 10
            : (constraints.maxHeight * 0.72).clamp(240.0, 560.0);
        final topInset = compact
            ? 5.0
            : (constraints.maxHeight * 0.16).clamp(36.0, 140.0);

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onClose,
                child: compact
                    ? ColoredBox(color: Colors.black.withValues(alpha: 0.55))
                    : BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.38),
                        ),
                      ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(
                  left: compact ? 5 : 24,
                  right: compact ? 5 : 24,
                  top: topInset,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: panelMaxWidth,
                      maxHeight: panelMaxHeight,
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduceMotion ? 1 : 0.97, end: 1),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 120),
                      curve: Curves.easeOutCubic,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Focus(
                        onKeyEvent: _onKey,
                        child: Material(
                          key: const ValueKey('mini-palette'),
                          color: scheme.surfaceContainerHigh.withValues(
                            alpha: 0.97,
                          ),
                          elevation: 28,
                          shadowColor: Colors.black.withValues(alpha: 0.6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.45,
                              ),
                              width: 0.8,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                height: compact ? 40 : 56,
                                child: Row(
                                  children: [
                                    SizedBox(width: compact ? 10 : 16),
                                    Icon(
                                      Icons.search,
                                      size: compact ? 17 : 22,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    SizedBox(width: compact ? 6 : 10),
                                    Expanded(
                                      child: TextField(
                                        key: const ValueKey(
                                          'mini-palette-field',
                                        ),
                                        controller: _controller,
                                        focusNode: _focusNode,
                                        autofocus: true,
                                        onChanged: (value) => setState(() {
                                          _query = value;
                                          _selectedIndex = 0;
                                        }),
                                        onSubmitted: (_) {
                                          if (selected >= 0) {
                                            _accept(
                                              results[selected].command,
                                              openInFull: HardwareKeyboard
                                                  .instance
                                                  .isControlPressed,
                                            );
                                          }
                                        },
                                        style: TextStyle(
                                          fontSize: compact ? 14 : 19,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          hintText: l10n.miniCommandsHint,
                                          hintStyle: TextStyle(
                                            fontSize: compact ? 14 : 19,
                                            color: scheme.onSurfaceVariant
                                                .withValues(alpha: 0.65),
                                            fontWeight: FontWeight.w400,
                                          ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding: EdgeInsets.zero,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: compact ? 4 : 8),
                                    if (!compact)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Text(
                                          'Ctrl+K',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    HoverTooltip(
                                      message: l10n.tooltipClose,
                                      child: IconButton(
                                        key: const ValueKey(
                                          'mini-palette-close',
                                        ),
                                        icon: Icon(
                                          Icons.close,
                                          size: compact ? 16 : 18,
                                        ),
                                        tooltip: '',
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: BoxConstraints(
                                          minWidth: compact ? 26 : 32,
                                          minHeight: compact ? 26 : 32,
                                        ),
                                        color: scheme.onSurfaceVariant,
                                        onPressed: widget.onClose,
                                      ),
                                    ),
                                    SizedBox(width: compact ? 3 : 8),
                                  ],
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                              if (results.isEmpty)
                                Flexible(
                                  child: MiniMessage(
                                    l10n.miniCommandsEmpty,
                                    icon: Icons.search_off,
                                  ),
                                )
                              else
                                Flexible(
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    shrinkWrap: true,
                                    padding: EdgeInsets.symmetric(
                                      vertical: compact ? 3 : 6,
                                    ),
                                    itemCount: results.length,
                                    itemBuilder: (context, index) {
                                      final result = results[index];
                                      final command = result.command;
                                      final isSelected = index == selected;
                                      final rowHeight = compact ? 34.0 : 44.0;
                                      final tile = compact ? 24.0 : 30.0;
                                      final tint = _tintFor(command, scheme);
                                      final showHeader =
                                          !searching &&
                                          command.group.isNotEmpty &&
                                          (index == 0 ||
                                              results[index - 1]
                                                      .command
                                                      .group !=
                                                  command.group);
                                      final baseTitleStyle = TextStyle(
                                        fontSize: compact ? 12 : 14,
                                        fontWeight: FontWeight.w500,
                                        color: isSelected
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
                                      );
                                      final highlightStyle = baseTitleStyle
                                          .copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: isSelected
                                                ? scheme.onPrimaryContainer
                                                : scheme.primary,
                                          );
                                      return Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (showHeader)
                                            Container(
                                              height: compact ? 20 : 26,
                                              alignment: Alignment.centerLeft,
                                              padding: EdgeInsets.only(
                                                left: compact ? 14 : 18,
                                                top: compact ? 2 : 5,
                                              ),
                                              child: Text(
                                                command.group.toUpperCase(),
                                                style: TextStyle(
                                                  fontSize: compact ? 8.5 : 10,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.9,
                                                  color: scheme.onSurfaceVariant
                                                      .withValues(alpha: 0.8),
                                                ),
                                              ),
                                            ),
                                          Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: compact ? 4 : 8,
                                              vertical: 1,
                                            ),
                                            child: Material(
                                              color: isSelected
                                                  ? scheme.primaryContainer
                                                        .withValues(alpha: 0.92)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: InkWell(
                                                key: ValueKey(
                                                  'mini-palette-item-${command.id}',
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                onTap: () => _accept(command),
                                                onHover: (hovering) {
                                                  if (hovering && !isSelected) {
                                                    setState(
                                                      () => _selectedIndex =
                                                          index,
                                                    );
                                                  }
                                                },
                                                child: Container(
                                                  key: isSelected
                                                      ? _selectedRowKey
                                                      : null,
                                                  height: rowHeight,
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: compact
                                                        ? 7
                                                        : 10,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Container(
                                                        width: tile,
                                                        height: tile,
                                                        decoration: BoxDecoration(
                                                          color: tint
                                                              .withValues(
                                                                alpha:
                                                                    isSelected
                                                                    ? 0.22
                                                                    : 0.16,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                compact ? 6 : 7,
                                                              ),
                                                        ),
                                                        child: Icon(
                                                          _iconFor(command),
                                                          size: compact
                                                              ? 14
                                                              : 17,
                                                          color: tint,
                                                        ),
                                                      ),
                                                      SizedBox(
                                                        width: compact ? 8 : 11,
                                                      ),
                                                      Expanded(
                                                        flex: 3,
                                                        child: Text.rich(
                                                          _highlightLabel(
                                                            command,
                                                            result.matchedRunes,
                                                            baseTitleStyle,
                                                            highlightStyle,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                      if (command
                                                          .subtitle
                                                          .isNotEmpty) ...[
                                                        SizedBox(
                                                          width: compact
                                                              ? 6
                                                              : 10,
                                                        ),
                                                        Expanded(
                                                          flex: 2,
                                                          child: Text(
                                                            command.subtitle,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            textAlign:
                                                                TextAlign.end,
                                                            style: TextStyle(
                                                              fontSize: compact
                                                                  ? 9.5
                                                                  : 11,
                                                              fontFeatures: const [
                                                                FontFeature.tabularFigures(),
                                                              ],
                                                              color: isSelected
                                                                  ? scheme
                                                                        .onPrimaryContainer
                                                                        .withValues(
                                                                          alpha:
                                                                              0.75,
                                                                        )
                                                                  : scheme
                                                                        .onSurfaceVariant,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                      if (command
                                                          .hint
                                                          .isNotEmpty) ...[
                                                        SizedBox(
                                                          width: compact
                                                              ? 6
                                                              : 10,
                                                        ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 6,
                                                                vertical: 2,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: isSelected
                                                                ? scheme
                                                                      .onPrimaryContainer
                                                                      .withValues(
                                                                        alpha:
                                                                            0.1,
                                                                      )
                                                                : scheme
                                                                      .surfaceContainerHighest,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  5,
                                                                ),
                                                          ),
                                                          child: Text(
                                                            command.hint,
                                                            style: TextStyle(
                                                              fontSize: compact
                                                                  ? 8.5
                                                                  : 9.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: isSelected
                                                                  ? scheme
                                                                        .onPrimaryContainer
                                                                  : scheme
                                                                        .onSurfaceVariant,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              if (results.isNotEmpty)
                                Container(
                                  height: compact ? 22 : 30,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                                    border: Border(
                                      top: BorderSide(
                                        color: scheme.outlineVariant.withValues(
                                          alpha: 0.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  child: Text(
                                    l10n.miniPaletteFooter,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: compact ? 8.5 : 10,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
