import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart';

class TrayLabels {
  final String show;
  final String miniMode;
  final String fullMode;
  final String startReception;
  final String stopReception;
  final String alwaysOnTop;
  final String quit;
  final String tooltipRunning;
  final String tooltipIdle;

  const TrayLabels({
    required this.show,
    required this.miniMode,
    required this.fullMode,
    required this.startReception,
    required this.stopReception,
    required this.alwaysOnTop,
    required this.quit,
    required this.tooltipRunning,
    required this.tooltipIdle,
  });
}

class TrayController {
  final VoidCallback onShow;
  final VoidCallback onToggleMini;
  final VoidCallback onToggleReception;
  final VoidCallback onTogglePinned;
  final VoidCallback onQuit;

  TrayController({
    required this.onShow,
    required this.onToggleMini,
    required this.onToggleReception,
    required this.onTogglePinned,
    required this.onQuit,
  });

  TrayIcon? _icon;
  Menu? _menu;
  MenuItem? _showItem;
  MenuItem? _modeItem;
  MenuItem? _receptionItem;
  MenuItem? _pinItem;
  MenuItem? _quitItem;
  Image? _iconIdle;
  Image? _iconActive;
  bool _started = false;
  bool _running = false;
  bool _mini = false;
  bool _pinned = false;
  String? _tooltip;

  bool get isStarted => _started;

  Future<void> start(
    TrayLabels labels, {
    required bool running,
    required bool mini,
    required bool pinned,
  }) async {
    if (_started) {
      update(labels, running: running, mini: mini, pinned: pinned);
      return;
    }
    try {
      final icon = TrayIcon.create();
      if (icon == null) return;
      final menu = Menu.create();
      if (menu == null) {
        icon.dispose();
        return;
      }
      _icon = icon;
      _menu = menu;
      _iconIdle = ImageAsset.fromAsset('resources/tray_icon.png');
      _iconActive = ImageAsset.fromAsset('resources/tray_icon_active.png');

      final showItem = MenuItem.createWithLabelAndType(
        labels.show,
        MenuItemType.normal,
      );
      final modeItem = MenuItem.createWithLabelAndType(
        labels.miniMode,
        MenuItemType.normal,
      );
      final receptionItem = MenuItem.createWithLabelAndType(
        labels.startReception,
        MenuItemType.normal,
      );
      final pinItem = MenuItem.createWithLabelAndType(
        labels.alwaysOnTop,
        MenuItemType.checkbox,
      );
      final quitItem = MenuItem.createWithLabelAndType(
        labels.quit,
        MenuItemType.normal,
      );
      if (showItem == null ||
          modeItem == null ||
          receptionItem == null ||
          pinItem == null ||
          quitItem == null) {
        icon.dispose();
        menu.dispose();
        return;
      }
      _showItem = showItem
        ..addListener((event) {
          if (event is MenuItemClickedEvent) onShow();
        });
      _modeItem = modeItem
        ..addListener((event) {
          if (event is MenuItemClickedEvent) onToggleMini();
        });
      _receptionItem = receptionItem
        ..addListener((event) {
          if (event is MenuItemClickedEvent) onToggleReception();
        });
      _pinItem = pinItem
        ..addListener((event) {
          if (event is MenuItemClickedEvent) onTogglePinned();
        });
      _quitItem = quitItem
        ..addListener((event) {
          if (event is MenuItemClickedEvent) onQuit();
        });

      menu.addItem(_showItem);
      menu.addItem(_modeItem);
      menu.addItem(_receptionItem);
      menu.addItem(_pinItem);
      menu.addSeparator();
      menu.addItem(_quitItem);

      icon.addListener((event) {
        if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          onShow();
        }
      });
      icon.setContextMenu(menu);
      icon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      _started = true;
      update(labels, running: running, mini: mini, pinned: pinned);
      icon.setVisible(true);
    } catch (error) {
      debugPrint('TrayController.start: $error');
      _started = false;
    }
  }

  void update(
    TrayLabels labels, {
    required bool running,
    required bool mini,
    required bool pinned,
  }) {
    _running = running;
    _mini = mini;
    _pinned = pinned;
    if (!_started) return;
    _showItem?.label = labels.show;
    _modeItem?.label = mini ? labels.fullMode : labels.miniMode;
    _receptionItem?.label = running
        ? labels.stopReception
        : labels.startReception;
    _pinItem?.label = labels.alwaysOnTop;
    _pinItem?.state = pinned ? MenuItemState.checked : MenuItemState.unchecked;
    _pinItem?.isEnabled = true;
    _quitItem?.label = labels.quit;
    final tooltip = running ? labels.tooltipRunning : labels.tooltipIdle;
    if (_tooltip != tooltip) {
      _tooltip = tooltip;
      _icon?.setTooltip(tooltip);
    }
    final image = running ? _iconActive : _iconIdle;
    if (image != null) _icon?.icon = image;
  }

  bool get running => _running;
  bool get mini => _mini;
  bool get pinned => _pinned;

  void dispose() {
    try {
      _icon?.setVisible(false);
      _icon?.dispose();
      _menu?.dispose();
    } catch (_) {
      // The native tray may already be gone during shutdown.
    }
    _icon = null;
    _menu = null;
    _started = false;
  }
}
