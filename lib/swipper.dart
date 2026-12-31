import 'dart:async';
import 'dart:io' show Platform;

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

import 'about_dialog.dart';
import 'ais_editor_page.dart';
import 'app_settings.dart';
import 'boat_animation.dart';
import 'boat_focus.dart';
import 'boatmanager.dart';
import 'changelog.dart';
import 'changelog_dialog.dart';
import 'decoder_page.dart';
import 'decoder_tools.dart';
import 'documentation_page.dart';
import 'l10n_ext.dart';
import 'mini/mini_bounds_store.dart';
import 'mini/mini_command.dart';
import 'mini/mini_mode_controller.dart';
import 'mini/mini_palette.dart';
import 'mini/mini_runtime.dart';
import 'mini/mini_shell.dart';
import 'mini/mini_window_bridge.dart';
import 'mini/window_chrome.dart';
import 'onboarding/onboarding_finale.dart';
import 'onboarding/onboarding_tour.dart';
import 'onboarding/tour_cursor.dart';
import 'reception_page.dart';
import 'send_page.dart';
import 'settings_backup_dialog.dart';
import 'simulation_page.dart';
import 'stats_page.dart';
import 'themes.dart';
import 'tray_controller.dart';
import 'update_notifier.dart';
import 'widgets.dart';
import 'window_always_on_top.dart';
import 'world_map_page.dart';

class SwipperUi extends StatefulWidget {
  final String version;

  /// Releases to present once at startup after an update, or `null` when no
  /// "what's new" dialog should be shown.
  final ChangelogPrompt? changelogPrompt;

  final MiniWindowBridge? miniWindowBridge;
  final MiniBoundsStore? miniBoundsStore;
  final TileProvider? miniMapTileProvider;
  final bool nativeChrome;
  final bool enableTray;

  const SwipperUi({
    super.key,
    required this.version,
    this.changelogPrompt,
    this.miniWindowBridge,
    this.miniBoundsStore,
    this.miniMapTileProvider,
    this.nativeChrome = true,
    this.enableTray = true,
  });

  @override
  State<SwipperUi> createState() => _SwipperUiState();
}

class _SwipperUiState extends State<SwipperUi> {
  final BoatAnimationController boatController = BoatAnimationController();
  final ValueNotifier<bool> forwarderRunning = ValueNotifier(false);
  final PageController _pageController = PageController();
  final GlobalKey<ReceptionPageState> _receptionKey =
      GlobalKey<ReceptionPageState>();
  final GlobalKey<DecoderPageState> _decoderKey = GlobalKey<DecoderPageState>();
  final GlobalKey<SendPageState> _sendKey = GlobalKey<SendPageState>();
  final GlobalKey<WorldMapPageState> _mapKey = GlobalKey<WorldMapPageState>();
  final GlobalKey<AisEditorPageState> _editorKey =
      GlobalKey<AisEditorPageState>();
  final GlobalKey<DocumentationPageState> _docsKey =
      GlobalKey<DocumentationPageState>();
  final GlobalKey<MiniShellState> _miniShellKey = GlobalKey<MiniShellState>();
  final BoatFocusController _boatFocus = BoatFocusController();
  TrayController? _tray;
  String _traySignature = '';
  bool _trayAttempted = false;
  bool _trayStarting = false;
  late final MiniWindowBridge _windowBridge;
  late final MiniModeController _miniMode;
  late final MiniRuntime _miniRuntime;
  final FocusNode _rootFocusNode = FocusNode(debugLabel: 'swipper-root');
  List<String> _recentPaletteIds = [];
  bool _paletteOpen = false;
  bool _miniSwitching = false;

  /// Drives the guided tour; see [OnboardingController].
  late final OnboardingController _onboarding = OnboardingController(
    onTabRequested: _switchTabForTour,
    onFinished: _onboardingFinished,
    openDialog: _openTourDialog,
    closeDialog: _closeTourDialog,
  );
  bool _onboardingRegistered = false;

  /// One key per navigation destination: the tour "clicks" them for real so the
  /// tab-bar animation is visible between two steps.
  final List<GlobalKey> _tabKeys = List.generate(
    8,
    (i) => GlobalKey(debugLabel: 'tab-$i'),
  );
  int _syntheticPointer = 9000;
  late final BoatAnimation boat;
  late final ReceptionPage receptionPage;
  late final SendPage sendPage;
  late final WorldMapPage mapPage;
  late final AisEditorPage editorPage;
  late final DecoderPage decoderPage;
  late final StatsPage statsPage;
  late final SimulationPage simulationPage;
  late final DocumentationPage documentationPage;

  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _windowBridge = widget.miniWindowBridge ?? const DesktopMiniWindowBridge();
    _miniMode = MiniModeController(
      bridge: _windowBridge,
      boundsStore:
          widget.miniBoundsStore ?? const SharedPreferencesMiniBoundsStore(),
    );
    _miniRuntime = MiniRuntime(
      reception: () => _receptionKey.currentState,
      send: () => _sendKey.currentState,
      decoder: () => _decoderKey.currentState,
      receptionRunning: forwarderRunning,
      onSelectTab: (index) => setState(() => _currentIndex = index),
      onExpand: () => unawaited(_expandMini()),
      onOpenPalette: _openPalette,
      onAddSource: () => unawaited(_openAddSource()),
      onAddDestination: () => unawaited(_openAddDestination()),
      onEditDestination: (target) =>
          _sendKey.currentState?.openEditDestination(target),
      editorBuilder: (type) => AisEditorPage(
        embedded: true,
        initialType: type,
        running: forwarderRunning,
        onSimulateReception: (sentence) async {
          await _receptionKey.currentState?.injectReception(sentence);
        },
      ),
      onCheckUpdates: () => unawaited(_checkForUpdates()),
      onOpenBackup: () => unawaited(_openSettingsBackup()),
      onOpenAbout: () => unawaited(_openAbout()),
      onOpenChangelog: () => unawaited(_showFullChangelog()),
      onHideToTray: () => unawaited(_hideToTray()),
    );
    boat = BoatAnimation(controller: boatController);
    receptionPage = ReceptionPage(
      boatController,
      key: _receptionKey,
      running: forwarderRunning,
    );
    sendPage = SendPage(
      key: _sendKey,
      serviceGetter: () => _receptionKey.currentState?.forwarderService,
      running: forwarderRunning,
    );
    mapPage = WorldMapPage(
      key: _mapKey,
      focus: _boatFocus,
      tileProvider: widget.miniMapTileProvider,
    );
    editorPage = AisEditorPage(
      key: _editorKey,
      running: forwarderRunning,
      onSimulateReception: (sentence) async {
        await _receptionKey.currentState?.injectReception(sentence);
      },
    );
    decoderPage = DecoderPage(key: _decoderKey);
    statsPage = const StatsPage();
    simulationPage = SimulationPage(
      simGetter: () => _receptionKey.currentState?.simService,
      onGoToReception: () => setState(() => _currentIndex = 0),
    );
    documentationPage = DocumentationPage(
      key: _docsKey,
      onOpenTab: (i) => setState(() => _currentIndex = i),
      onOpenInDecoder: (sentence) {
        setState(() => _currentIndex = 4);
        _decoderKey.currentState?.loadSentences(sentence);
      },
    );
    unawaited(_loadPaletteRecents());
    forwarderRunning.addListener(_onForwarderRunningChanged);
    if (widget.enableTray) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_syncTrayLifecycle());
      });
    }
    if (widget.changelogPrompt != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Let the bitsdojo window appear before stacking a modal over it.
        Future<void>.delayed(
          const Duration(milliseconds: 600),
          _showStartupChangelog,
        );
      });
    }
  }

  @override
  void dispose() {
    unregisterOnboardingShowcase();
    forwarderRunning.removeListener(_onForwarderRunningChanged);
    _tray?.dispose();
    _tray = null;
    _onboarding.dispose();
    _miniMode.dispose();
    _boatFocus.dispose();
    _rootFocusNode.dispose();
    boatController.dispose();
    forwarderRunning.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_onboardingRegistered) return;
    _onboardingRegistered = true;
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    registerOnboardingShowcase(
      onComplete: () => _onboarding.advance(),
      onDismiss: () {
        // A dismissal that the controller triggered itself is a transition,
        // not the user skipping the tour.
        if (_onboarding.isSwitching) return;
        _onboarding.finish();
      },
      actions: [
        // "Skip" sits on the left of the tooltip, "Next" on the right. Keeping
        // both inside the bubble avoids the floating button masking the text
        // when the tooltip is parked at the bottom of the window.
        TooltipActionButton(
          type: TooltipDefaultActionType.skip,
          name: l10n.onboardingSkip,
          onTap: () => _onboarding.finish(),
          backgroundColor: scheme.surfaceContainerHighest,
          textStyle: TextStyle(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        TooltipActionButton(
          type: TooltipDefaultActionType.next,
          name: l10n.onboardingNext,
          // Drive the sequence ourselves: the package advances a single-key run
          // by dismissing it, while the tour needs to switch tabs first.
          onTap: () => _onboarding.advance(),
          backgroundColor: scheme.primary,
          textStyle: TextStyle(
            color: scheme.onPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          tailIcon: ActionButtonIcon(
            icon: Icon(Icons.arrow_forward, size: 16, color: scheme.onPrimary),
          ),
        ),
      ],
      actionConfig: TooltipActionConfig(
        position: TooltipActionPosition.inside,
        alignment: MainAxisAlignment.spaceBetween,
        actionGap: 16,
        gapBetweenContentAndAction: 14,
      ),
    );

    // First run only: the flag is independent of the app version, so an update
    // never replays the tour. The title-bar button replays it on demand.
    if (context.read<AppSettings>().onboardingVersion >= kOnboardingVersion) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The bitsdojo window is shown in `doWhenWindowReady`; measuring the
      // targets before that would produce an overlay on an unmapped window.
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (mounted) _onboarding.start();
      });
    });
  }

  Future<void> _showStartupChangelog() async {
    final prompt = widget.changelogPrompt;
    if (!mounted || prompt == null) return;
    // Never stack the changelog over the guided tour.
    if (context.read<AppSettings>().onboardingVersion < kOnboardingVersion) {
      return;
    }
    final List<ChangelogEntry> all;
    try {
      all = await ChangelogData.entries;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final entries = changesBetween(all, prompt.fromVersion, prompt.toVersion);
    if (entries.isEmpty) return;
    final from = prompt.fromVersion;
    await showChangelogDialog(
      context,
      entries: entries,
      title: context.l10n.changelogTitle(prompt.toVersion),
      subtitle: from == null
          ? null
          : context.l10n.changelogSince(baseVersion(from)),
    );
  }

  TrayLabels _trayLabels() {
    final l10n = context.l10n;
    return TrayLabels(
      show: l10n.trayShow,
      miniMode: l10n.onboardingMiniTitle,
      fullMode: l10n.miniOpenFull,
      startReception: l10n.trayStartReception,
      stopReception: l10n.trayStopReception,
      alwaysOnTop: l10n.trayAlwaysOnTop,
      quit: l10n.trayQuit,
      tooltipRunning: l10n.trayTooltipRunning,
      tooltipIdle: l10n.trayTooltipIdle,
    );
  }

  Future<void> _syncTrayLifecycle() async {
    if (!widget.enableTray || !mounted) return;
    final wanted = context.read<AppSettings>().keepInTray;
    if (wanted == _trayAttempted) {
      if (!wanted && _tray != null) {
        _tray!.dispose();
        _tray = null;
        _traySignature = '';
        if (mounted) setState(() {});
      }
      return;
    }
    _trayAttempted = wanted;
    if (!wanted) {
      if (_tray != null) {
        _tray!.dispose();
        _tray = null;
        _traySignature = '';
        if (mounted) setState(() {});
      }
      return;
    }
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return;
    }
    _trayStarting = true;
    try {
      await _startTray();
    } finally {
      _trayStarting = false;
    }
  }

  Future<void> _startTray() async {
    if (!mounted ||
        _tray != null ||
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return;
    }
    final tray = TrayController(
      onShow: _showFromTray,
      onToggleMini: () => unawaited(_toggleMiniFromTray()),
      onToggleReception: () => unawaited(_toggleReceptionNow()),
      onTogglePinned: _togglePinnedFromTray,
      onQuit: _quitFromTray,
    );
    await tray.start(
      _trayLabels(),
      running: forwarderRunning.value,
      mini: _miniMode.isActive,
      pinned: context.read<AppSettings>().alwaysOnTop,
    );
    if (!tray.isStarted) {
      tray.dispose();
      return;
    }
    if (!mounted) {
      tray.dispose();
      return;
    }
    _tray = tray;
    _traySignature = '';
    _syncTrayNow();
    setState(() {});
  }

  void _syncTrayNow() {
    final tray = _tray;
    if (tray == null || !mounted) return;
    final settings = context.read<AppSettings>();
    final running = forwarderRunning.value;
    final mini = _miniMode.isActive;
    final pinned = settings.alwaysOnTop;
    final labels = _trayLabels();
    final signature = [
      labels.show,
      labels.miniMode,
      labels.fullMode,
      labels.startReception,
      labels.stopReception,
      labels.alwaysOnTop,
      labels.quit,
      labels.tooltipRunning,
      labels.tooltipIdle,
      running,
      mini,
      pinned,
    ].join('|');
    if (signature == _traySignature) return;
    _traySignature = signature;
    tray.update(labels, running: running, mini: mini, pinned: pinned);
  }

  void _onForwarderRunningChanged() {
    _syncTrayNow();
  }

  void _showFromTray() {
    _windowBridge.show();
    _windowBridge.bringToFront();
  }

  Future<void> _toggleMiniFromTray() async {
    await _setMini(!_miniMode.isActive);
    if (!mounted) return;
    _windowBridge.show();
    _windowBridge.bringToFront();
    _syncTrayNow();
  }

  void _togglePinnedFromTray() => _toggleAlwaysOnTop();

  void _toggleAlwaysOnTop() {
    if (!mounted) return;
    final settings = context.read<AppSettings>();
    final next = !settings.alwaysOnTop;
    _windowBridge.setPinned(next);
    settings.setAlwaysOnTop(next);
    _syncTrayNow();
  }

  void _quitFromTray() {
    _tray?.dispose();
    _tray = null;
    _windowBridge.close();
  }

  Future<void> _hideToTray() async {
    final tray = _tray;
    if (tray == null || !tray.isStarted) {
      _windowBridge.minimize();
      return;
    }
    _windowBridge.hide();
  }

  void _handleWindowClose() {
    final tray = _tray;
    if (tray != null && tray.isStarted) {
      unawaited(_hideToTray());
    } else {
      _windowBridge.close();
    }
  }

  Future<void> _loadPaletteRecents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('paletteRecentIds');
      if (stored == null || !mounted) return;
      setState(() => _recentPaletteIds = List.of(stored));
    } catch (_) {
      // Recent commands are a convenience; ignore storage failures.
    }
  }

  void _rememberPaletteCommand(MiniCommand command) {
    final next = [
      command.id,
      for (final id in _recentPaletteIds)
        if (id != command.id) id,
    ].take(5).toList();
    if (listEquals(next, _recentPaletteIds)) return;
    _recentPaletteIds = next;
    unawaited(
      SharedPreferences.getInstance()
          .then<void>((prefs) async {
            await prefs.setStringList('paletteRecentIds', next);
          })
          .catchError((_) {}),
    );
  }

  Future<void> _checkForUpdates() async {
    if (!mounted) return;
    final update = context.read<UpdateNotifier>();
    if (update.updateAvailable) {
      await _handleUpdatePressed();
      return;
    }
    await update.checkForUpdates();
    if (!mounted) return;
    if (!update.updateAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            update.lastError == null
                ? context.l10n.updateUpToDate
                : context.l10n.updateCheckFailed,
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleUpdatePressed() async {
    final update = context.read<UpdateNotifier>();
    final changelog = await update.loadAvailableChangelog();
    if (!mounted) return;
    if (changelog == null) {
      // No published changelog available: keep the direct updater flow.
      await update.checkForUpdates();
      return;
    }
    final install = await showChangelogDialog(
      context,
      entries: changelog.entries,
      title: context.l10n.changelogTitle(changelog.version),
      subtitle: context.l10n.changelogUpdateAvailable(
        baseVersion(widget.version),
      ),
      primaryActionLabel: context.l10n.changelogUpdateNow,
      primaryActionIcon: Icons.system_update_alt,
    );
    if (install == true) {
      await update.checkForUpdates();
    }
  }

  Future<void> _openSettingsBackup() async {
    final restored = await showSettingsBackupDialog(
      context,
      appVersion: baseVersion(widget.version),
    );
    if (restored != true || !mounted) return;
    final settings = context.read<AppSettings>();
    WindowAlwaysOnTop.setPinned(settings.alwaysOnTop);
    final manager = context.read<BoatManager>();
    manager.setDecodeEnabled(settings.decodeEnabled);
    manager.setValidateChecksum(settings.validateChecksum);
    manager.setSendToMap(settings.sendToMap);
    await _receptionKey.currentState?.applyRestoredSettings();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.settingsBackupRestoreSuccess),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openAbout() =>
      showAboutKikAisDialog(context, version: widget.version);

  Future<void> _showFullChangelog() async {
    final List<ChangelogEntry> all;
    try {
      all = await ChangelogData.entries;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    await showChangelogDialog(
      context,
      entries: all,
      title: context.l10n.changelogAllTitle,
      subtitle: 'KikAis v${baseVersion(widget.version)}',
    );
  }

  Future<void> _onboardingFinished(bool completed) async {
    if (!mounted) return;
    final settings = context.read<AppSettings>();
    if (settings.onboardingVersion < kOnboardingVersion) {
      await settings.saveOnboardingVersion(kOnboardingVersion);
    }
    if (!completed || !mounted) return;
    setState(() => _currentIndex = 0);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    showOnboardingFinale(context);
  }

  /// Opens one of the app's real dialogs so the tour can show it. Nothing is
  /// applied: the tour closes it with [Navigator.pop].
  Future<void> _openTourDialog(OnboardingDialog dialog) async {
    switch (dialog) {
      case OnboardingDialog.addSource:
        unawaited(
          _receptionKey.currentState?.openAddSourceForTour() ??
              Future<void>.value(),
        );
      case OnboardingDialog.mapFilters:
        unawaited(
          _mapKey.currentState?.openFiltersForTour() ?? Future<void>.value(),
        );
      case OnboardingDialog.sendDestination:
        unawaited(
          _sendKey.currentState?.openAddDestinationForTour() ??
              Future<void>.value(),
        );
      case OnboardingDialog.none:
        return;
    }
    // Let the route be pushed and laid out before the step is measured.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _closeTourDialog() async {
    if (!mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) navigator.pop();
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Switches the visible page for the tour the way a user would: by tapping
  /// the real destination, so the tab-bar indicator animates instead of the
  /// page snapping to the new index.
  ///
  /// Falls back to a direct index change when the destination cannot be
  /// located or the synthetic tap does not land (the tour must never stall).
  Future<void> _switchTabForTour(int index) async {
    if (!mounted || index == _currentIndex) return;
    // The previous overlay was dismissed by the controller; wait for its
    // removal to reach the render tree, otherwise the tap hits its barrier.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    // Show the click: glide the cursor onto the tab, pulse, then press it.
    final rect = _tabRect(index);
    if (rect != null) {
      _onboarding.cursor.moveTo(rect.center);
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      _onboarding.cursor.click();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
    }

    if (!_tapTabDestination(index)) {
      setState(() => _currentIndex = index);
      return;
    }
    // Let the tap resolve before the next step measures its target.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (_currentIndex != index) setState(() => _currentIndex = index);
  }

  Rect? _tabRect(int index) {
    if (index < 0 || index >= _tabKeys.length) return null;
    final box = _tabKeys[index].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  bool _tapTabDestination(int index) {
    final rect = _tabRect(index);
    if (rect == null) return false;
    final binding = GestureBinding.instance;
    final pointer = _syntheticPointer++;
    final center = rect.center;
    binding.handlePointerEvent(
      PointerDownEvent(
        pointer: pointer,
        position: center,
        kind: PointerDeviceKind.touch,
      ),
    );
    binding.handlePointerEvent(
      PointerUpEvent(
        pointer: pointer,
        position: center,
        kind: PointerDeviceKind.touch,
      ),
    );
    return true;
  }

  Future<void> _setMini(bool active) async {
    if (_miniSwitching || active == _miniMode.isActive) return;
    if (active && !_miniMode.canEnter) return;
    _miniSwitching = true;
    try {
      if (active) {
        _paletteOpen = false;
        if (_onboarding.isRunning) await _onboarding.finish();
        if (!mounted) return;
        await _miniMode.enter();
      } else {
        _paletteOpen = false;
        await _miniMode.exit();
      }
      if (mounted) {
        setState(() {});
        _restoreRootFocus();
        _syncTrayNow();
      }
    } finally {
      _miniSwitching = false;
    }
  }

  void _openPalette() {
    if (_paletteOpen) return;
    setState(() => _paletteOpen = true);
  }

  void _restoreRootFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _rootFocusNode.requestFocus();
    });
  }

  void _closePalette() {
    if (!_paletteOpen) return;
    setState(() => _paletteOpen = false);
    _restoreRootFocus();
  }

  void _handleEscape() {
    if (_paletteOpen) _closePalette();
  }

  Future<void> _toggleReceptionNow() async {
    final reception = _receptionKey.currentState;
    if (reception == null) return;
    if (forwarderRunning.value) {
      await reception.stopReception();
    } else {
      await reception.startReception();
    }
  }

  Future<void> _expandTo(int tabIndex, VoidCallback reveal) async {
    if (!mounted) return;
    setState(() {
      _currentIndex = tabIndex;
      _paletteOpen = false;
    });
    if (_miniMode.isActive) await _setMini(false);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reveal();
    });
  }

  Future<void> _expandMini() async {
    final shell = _miniShellKey.currentState;
    final tool = shell?.activeTool;
    final docs = shell?.activeDocsChapter;
    final editor = shell?.activeEditorType;
    await _setMini(false);
    if (!mounted) return;
    if (tool != null) {
      await _expandTo(4, () => _decoderKey.currentState?.selectTool(tool));
    } else if (docs != null) {
      await _expandTo(7, () => _docsKey.currentState?.openChapter(docs));
    } else if (editor != null) {
      await _expandTo(3, () => _editorKey.currentState?.openType(editor));
    }
  }

  Future<void> _openTool(DecoderTool tool) async {
    if (_miniMode.isActive) {
      _miniShellKey.currentState?.openTool(tool);
      return;
    }
    await _expandTo(4, () => _decoderKey.currentState?.selectTool(tool));
  }

  Future<void> _openDocsChapter(int index) async {
    if (_miniMode.isActive) {
      _miniShellKey.currentState?.openDocsChapter(index);
      return;
    }
    await _expandTo(7, () => _docsKey.currentState?.openChapter(index));
  }

  Future<void> _openAddSource() async {
    if (_miniMode.isActive) {
      unawaited(
        _receptionKey.currentState?.openAddSourceDialog() ??
            Future<void>.value(),
      );
      return;
    }
    await _expandTo(
      0,
      () => unawaited(
        _receptionKey.currentState?.openAddSourceDialog() ??
            Future<void>.value(),
      ),
    );
  }

  Future<void> _openAddDestination() async {
    if (forwarderRunning.value) return;
    if (_miniMode.isActive) {
      unawaited(
        _sendKey.currentState?.openAddDestinationDialog() ??
            Future<void>.value(),
      );
      return;
    }
    await _expandTo(
      1,
      () => unawaited(
        _sendKey.currentState?.openAddDestinationDialog() ??
            Future<void>.value(),
      ),
    );
  }

  Future<void> _runPaletteAction(MiniAction? action) async {
    switch (action) {
      case MiniAction.expand:
        await _expandMini();
      case MiniAction.mini:
        await _setMini(true);
      case MiniAction.minimize:
        _windowBridge.minimize();
      case MiniAction.toggleReception:
        await _toggleReceptionNow();
      case MiniAction.startSimulation:
        if (!forwarderRunning.value) await _toggleReceptionNow();
        final reception = _receptionKey.currentState;
        if (reception == null) return;
        final enabled = reception.feedEnabled[kSimulationFeedKey] == true;
        if (!(enabled && reception.sim.isRunning)) {
          await reception.toggleSimFeed(true);
        }
      case MiniAction.stopSimulation:
        await _receptionKey.currentState?.toggleSimFeed(false);
      case MiniAction.nextTheme:
        if (!mounted) return;
        final settings = context.read<AppSettings>();
        final themes = AppTheme.values;
        final next =
            themes[(themes.indexOf(settings.appTheme) + 1) % themes.length];
        settings.setTheme(next);
      case MiniAction.addSource:
        await _openAddSource();
      case MiniAction.addDestination:
        await _openAddDestination();
      case MiniAction.checkUpdates:
        await _checkForUpdates();
      case MiniAction.openBackup:
        await _openSettingsBackup();
      case MiniAction.openAbout:
        await _openAbout();
      case MiniAction.openChangelog:
        await _showFullChangelog();
      case MiniAction.hideToTray:
        await _hideToTray();
      case MiniAction.toggleKeepInTray:
        if (!mounted) return;
        final settings = context.read<AppSettings>();
        settings.setKeepInTray(!settings.keepInTray);
      case null:
        return;
    }
  }

  Future<void> _executeCommand(
    MiniCommand command, {
    bool openInFull = false,
  }) async {
    if (!mounted) return;
    setState(() => _paletteOpen = false);
    _restoreRootFocus();
    _rememberPaletteCommand(command);
    final mini = _miniMode.isActive;
    switch (command.kind) {
      case MiniCommandKind.vessel:
        final mmsi = command.mmsi;
        if (mmsi == null) return;
        if (mini && openInFull) {
          await _setMini(false);
          if (!mounted) return;
        } else if (mini) {
          _miniShellKey.currentState?.closeRoute();
        }
        _boatFocus.focus(mmsi);
        setState(() => _currentIndex = 2);
      case MiniCommandKind.tab:
        final index = command.tabIndex;
        if (index == null) return;
        if (mini && openInFull) {
          setState(() => _currentIndex = index);
          await _expandMini();
        } else {
          if (mini) _miniShellKey.currentState?.closeRoute();
          setState(() => _currentIndex = index);
        }
      case MiniCommandKind.tool:
        final tool = command.tool;
        if (tool == null) return;
        if (mini && openInFull) {
          await _setMini(false);
          if (!mounted) return;
          await _expandTo(4, () => _decoderKey.currentState?.selectTool(tool));
        } else {
          await _openTool(tool);
        }
      case MiniCommandKind.doc:
        final chapter = command.chapterIndex;
        if (chapter == null) return;
        if (mini && openInFull) {
          await _setMini(false);
          if (!mounted) return;
          await _expandTo(7, () => _docsKey.currentState?.openChapter(chapter));
        } else {
          await _openDocsChapter(chapter);
        }
      case MiniCommandKind.action:
        await _runPaletteAction(command.action);
    }
  }

  List<MiniCommand> _buildPaletteCommands(
    BuildContext context,
    BoatManager manager,
    AppSettings settings,
    bool running,
  ) {
    final l10n = context.l10n;
    final mini = _miniMode.isActive;
    final actionGroup = l10n.paletteActions;
    final nextTheme =
        AppTheme.values[(AppTheme.values.indexOf(settings.appTheme) + 1) %
            AppTheme.values.length];
    final simRunning = _receptionKey.currentState?.sim.isRunning ?? false;
    final actions = <MiniCommand>[
      MiniCommand(
        id: 'action-reception',
        kind: MiniCommandKind.action,
        label: running ? l10n.receptionStop : l10n.receptionStart,
        subtitle: l10n.tabReception,
        group: actionGroup,
        action: MiniAction.toggleReception,
        keywords: [
          l10n.tabReception,
          l10n.tooltipReceptionStart,
          l10n.tooltipReceptionStop,
          'reception',
          'diffusion',
          'pause',
          'resume',
          'start',
          'stop',
        ],
      ),
      if (mini)
        MiniCommand(
          id: 'action-expand',
          kind: MiniCommandKind.action,
          label: l10n.miniOpenFull,
          group: actionGroup,
          action: MiniAction.expand,
          keywords: const [
            'full',
            'plein',
            'agrandir',
            'expand',
            'window',
            'fenetre',
          ],
        )
      else
        MiniCommand(
          id: 'action-mini',
          kind: MiniCommandKind.action,
          label: l10n.onboardingMiniTitle,
          subtitle: l10n.tooltipMiniMode,
          group: actionGroup,
          action: MiniAction.mini,
          keywords: const ['mini', 'hud', 'compact', 'reduire'],
        ),
      MiniCommand(
        id: 'action-minimize',
        kind: MiniCommandKind.action,
        label: l10n.tooltipMiniMinimize,
        group: actionGroup,
        action: MiniAction.minimize,
        keywords: const ['minimize', 'minimiser', 'reduire', 'taskbar'],
      ),
      if (running)
        MiniCommand(
          id: 'action-simulation',
          kind: MiniCommandKind.action,
          label: simRunning
              ? l10n.miniSimulationStop
              : l10n.miniSimulationStart,
          subtitle: l10n.tabSimulation,
          group: actionGroup,
          action: simRunning
              ? MiniAction.stopSimulation
              : MiniAction.startSimulation,
          keywords: const ['simulation', 'sim', 'flotte', 'fleet'],
        ),
      MiniCommand(
        id: 'action-add-source',
        kind: MiniCommandKind.action,
        label: l10n.receptionAddSource,
        subtitle: l10n.tabReception,
        group: actionGroup,
        action: MiniAction.addSource,
        keywords: const ['source', 'flux', 'feed', 'add', 'ajouter', 'nouveau'],
      ),
      if (!running)
        MiniCommand(
          id: 'action-add-destination',
          kind: MiniCommandKind.action,
          label: l10n.sendAddDestination,
          subtitle: l10n.tabSend,
          group: actionGroup,
          action: MiniAction.addDestination,
          keywords: const [
            'destination',
            'cible',
            'target',
            'udp',
            'tcp',
            'add',
            'ajouter',
          ],
        ),
      MiniCommand(
        id: 'action-theme',
        kind: MiniCommandKind.action,
        label:
            '${l10n.menuTheme} · ${themeDisplayName(context.l10n, nextTheme)}',
        subtitle: l10n.tooltipTheme,
        group: actionGroup,
        action: MiniAction.nextTheme,
        keywords: const [
          'theme',
          'thème',
          'dark',
          'light',
          'contrast',
          'sombre',
          'clair',
          'apparence',
        ],
      ),
      MiniCommand(
        id: 'action-update',
        kind: MiniCommandKind.action,
        label: l10n.updateCheckForUpdates,
        group: actionGroup,
        action: MiniAction.checkUpdates,
        keywords: const [
          'ping',
          'update',
          'mise a jour',
          'maj',
          'verifier',
          'check',
        ],
      ),
      MiniCommand(
        id: 'action-backup',
        kind: MiniCommandKind.action,
        label: l10n.menuBackup,
        group: actionGroup,
        action: MiniAction.openBackup,
        keywords: const [
          'backup',
          'sauvegarde',
          'restore',
          'restaurer',
          'settings',
          'export',
          'import',
        ],
      ),
      MiniCommand(
        id: 'action-changelog',
        kind: MiniCommandKind.action,
        label: l10n.tooltipChangelog,
        group: actionGroup,
        action: MiniAction.openChangelog,
        keywords: const ['changelog', 'nouveautes', 'version', 'release'],
      ),
      MiniCommand(
        id: 'action-about',
        kind: MiniCommandKind.action,
        label: l10n.tooltipAbout,
        group: actionGroup,
        action: MiniAction.openAbout,
        keywords: const ['about', 'a propos', 'info', 'licence', 'license'],
      ),
      MiniCommand(
        id: 'action-keep-in-tray',
        kind: MiniCommandKind.action,
        label: l10n.menuKeepInTray,
        subtitle: l10n.settingsKeepInTrayHint,
        group: actionGroup,
        action: MiniAction.toggleKeepInTray,
        keywords: const [
          'tray',
          'systray',
          'notification',
          'notifications',
          'close',
          'fermeture',
          'fermer',
          'reduire',
          'minimize',
        ],
      ),
      if (settings.keepInTray && _miniRuntime.onHideToTray != null)
        MiniCommand(
          id: 'action-hide-tray',
          kind: MiniCommandKind.action,
          label: l10n.trayHide,
          group: actionGroup,
          action: MiniAction.hideToTray,
          keywords: const ['tray', 'notifications', 'cacher', 'hide', 'zone'],
        ),
    ];
    final tabLabels = [
      l10n.tabReception,
      l10n.tabSend,
      l10n.tabMap,
      l10n.tabEditor,
      l10n.tabTools,
      l10n.tabStats,
      l10n.tabSimulation,
      l10n.tabDocs,
    ];
    final tabKeywords = <List<String>>[
      const ['reception', 'flux', 'feed', 'radio'],
      const ['send', 'envoi', 'destination', 'forward', 'transmission'],
      const ['map', 'carte', 'carte', 'vessels', 'navires'],
      const ['editor', 'editeur', 'compose', 'composer', 'message'],
      const ['tools', 'outils', 'outil', 'tool'],
      const ['stats', 'statistiques', 'statistique'],
      const ['simulation', 'sim', 'flotte', 'fleet'],
      const ['docs', 'documentation', 'aide', 'help', 'guide'],
    ];
    final tabs = <MiniCommand>[
      for (var i = 0; i < tabLabels.length; i++)
        MiniCommand(
          id: 'tab-$i',
          kind: MiniCommandKind.tab,
          label: tabLabels[i],
          group: l10n.paletteNavigation,
          tabIndex: i,
          keywords: tabKeywords[i],
        ),
    ];
    final tools = <MiniCommand>[
      for (final tool in DecoderTool.values)
        MiniCommand(
          id: 'tool-${tool.name}',
          kind: MiniCommandKind.tool,
          label: tool.title(l10n),
          subtitle: l10n.tabTools,
          group: l10n.tabTools,
          tool: tool,
          keywords: [tool.key, tool.subtitle(l10n)],
        ),
    ];
    final chapters = documentationChapters(l10n);
    final docs = <MiniCommand>[
      for (var i = 0; i < chapters.length; i++)
        MiniCommand(
          id: 'doc-$i',
          kind: MiniCommandKind.doc,
          label: chapters[i].title,
          subtitle: l10n.tabDocs,
          group: l10n.tabDocs,
          chapterIndex: i,
          keywords: chapters[i].keywords,
        ),
    ];
    final boats = manager.boats;
    final vessels = <MiniCommand>[
      for (final boat in boats)
        MiniCommand(
          id: 'vessel-${boat.mmsi}',
          kind: MiniCommandKind.vessel,
          label: boat.name?.trim().isNotEmpty == true
              ? boat.name!.trim()
              : boat.mmsi,
          subtitle: boat.mmsi,
          group: l10n.miniVessels,
          hint: l10n.miniFollow,
          mmsi: boat.mmsi,
          keywords: [
            boat.mmsi,
            if (boat.callSign != null) boat.callSign!,
            if (boat.imoNumber != null) '${boat.imoNumber}',
            boat.kind.name,
          ],
        ),
    ];
    final all = [...actions, ...tabs, ...tools, ...docs, ...vessels];
    final byId = {for (final command in all) command.id: command};

    final usedIds = <String>{};
    final ordered = <MiniCommand>[];
    for (final id in _recentPaletteIds) {
      final command = byId[id];
      if (command == null || !usedIds.add(id)) continue;
      ordered.add(command.withGroup(l10n.paletteRecent));
    }

    final suggestions = <String>[
      'action-reception',
      if (mini) 'action-expand' else 'action-mini',
      if (running) 'action-simulation' else 'action-add-source',
      if (!running) 'action-add-destination',
      'tab-2',
      if (boats.isNotEmpty) 'vessel-${boats.first.mmsi}',
      'tool-decoder',
      'action-update',
    ];
    for (final id in suggestions) {
      final command = byId[id];
      if (command == null || !usedIds.add(id)) continue;
      ordered.add(command.withGroup(l10n.paletteSuggestions));
    }
    for (final command in all) {
      if (usedIds.add(command.id)) ordered.add(command);
    }
    return ordered;
  }

  Widget _buildPaletteOverlay(BuildContext context) {
    return Consumer2<BoatManager, AppSettings>(
      builder: (context, manager, settings, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: forwarderRunning,
          builder: (context, running, _) {
            return MiniCommandPalette(
              commands: _buildPaletteCommands(
                context,
                manager,
                settings,
                running,
              ),
              onSelected: (command) => unawaited(_executeCommand(command)),
              onOpenInFull: (command) =>
                  unawaited(_executeCommand(command, openInFull: true)),
              onClose: _closePalette,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_tray != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncTrayNow());
    }
    final settings = context
        .select<
          AppSettings,
          ({AppTheme theme, String? locale, bool alwaysOnTop, bool keepInTray})
        >(
          (s) => (
            theme: s.appTheme,
            locale: s.localeCode,
            alwaysOnTop: s.alwaysOnTop,
            keepInTray: s.keepInTray,
          ),
        );
    if (widget.enableTray &&
        settings.keepInTray != _trayAttempted &&
        !_trayStarting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_syncTrayLifecycle());
      });
    }
    final update = context.watch<UpdateNotifier>();
    final currentTheme = settings.theme;
    final localeCode = settings.locale;
    final alwaysOnTop = settings.alwaysOnTop;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final fullShell = appWindowFrame(
      native: widget.nativeChrome,
      width: 3,
      color: Theme.of(context).colorScheme.surface,
      child: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(
          children: [
            // Zero-size host for the tour's fake cursor overlay.
            TourCursorHost(
              controller: _onboarding.cursor,
              canDragWindow: () => !_onboarding.isTitleBarStep,
            ),
            appWindowTitleBar(
              native: widget.nativeChrome,
              child: Row(
                children: [
                  onboardingStep(
                    context,
                    OnboardingStep.intro,
                    Row(
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(4.0),
                          child: ImageIcon(
                            AssetImage('resources/FireBoat2.png'),
                            size: 26,
                          ),
                        ),
                        Text(
                          'KikAis',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: onSurface,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (update.updateAvailable)
                          _UpdateBadge(
                            version: update.availableVersion,
                            onPressed: _handleUpdatePressed,
                          ),
                        HoverTooltip(
                          message: context.l10n.tooltipChangelog,
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: _showFullChangelog,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  'v${widget.version}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: onSurface.withValues(alpha: 0.6),
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        boat,
                        appWindowDragArea(native: widget.nativeChrome),
                      ],
                    ),
                  ),
                  _TitleBarAction(
                    actionKey: const ValueKey('titlebar-palette-button'),
                    icon: Icons.search,
                    tooltip: context.l10n.tooltipMiniCommands,
                    onPressed: _openPalette,
                  ),
                  if (update.updatesSupported)
                    if (update.checking)
                      const _TitleBarBusyIndicator()
                    else
                      _TitleBarAction(
                        icon: Icons.system_update_alt,
                        tooltip: context.l10n.tooltipUpdate,
                        onPressed: _checkForUpdates,
                      ),
                  onboardingStep(
                    context,
                    OnboardingStep.replayTour,
                    _TitleBarAction(
                      icon: Icons.school_outlined,
                      tooltip: context.l10n.onboardingReplayTooltip,
                      onPressed: () => _onboarding.start(),
                    ),
                  ),
                  _TitleBarAction(
                    icon: Icons.settings_outlined,
                    tooltip: context.l10n.tooltipSettingsBackup,
                    onPressed: _openSettingsBackup,
                  ),
                  _TitleBarAction(
                    icon: Icons.info_outline,
                    tooltip: context.l10n.tooltipAbout,
                    onPressed: _openAbout,
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: PopupMenuButton<String?>(
                      tooltip: '',
                      padding: EdgeInsets.zero,
                      position: PopupMenuPosition.under,
                      onSelected: (code) =>
                          context.read<AppSettings>().setLocale(code),
                      itemBuilder: (context) => [
                        PopupMenuItem<String?>(
                          value: null,
                          child: Row(
                            children: [
                              const Icon(Icons.settings_suggest, size: 18),
                              const SizedBox(width: 8),
                              Text(context.l10n.languageSystem),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        for (final code in kSupportedLocaleCodes)
                          PopupMenuItem<String?>(
                            value: code,
                            child: Row(
                              children: [
                                Icon(
                                  code == localeCode
                                      ? Icons.check
                                      : Icons.language,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(languageDisplayName(context.l10n, code)),
                              ],
                            ),
                          ),
                      ],
                      child: HoverTooltip(
                        message: context.l10n.tooltipLanguage,
                        child: _TitleBarGlyph(
                          icon: Icons.language,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: PopupMenuButton<AppTheme>(
                      tooltip: '',
                      padding: EdgeInsets.zero,
                      position: PopupMenuPosition.under,
                      onSelected: (t) =>
                          context.read<AppSettings>().setTheme(t),
                      itemBuilder: (context) => [
                        for (final t in AppTheme.values)
                          PopupMenuItem<AppTheme>(
                            value: t,
                            child: Row(
                              children: [
                                Icon(
                                  t == currentTheme ? Icons.check : t.icon,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(themeDisplayName(context.l10n, t)),
                              ],
                            ),
                          ),
                      ],
                      child: HoverTooltip(
                        message: context.l10n.tooltipTheme,
                        child: _TitleBarGlyph(
                          icon: Icons.brightness_6,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ),
                  if (WindowAlwaysOnTop.isSupported)
                    _TitleBarAction(
                      icon: alwaysOnTop
                          ? Icons.push_pin
                          : Icons.push_pin_outlined,
                      tooltip: context.l10n.tooltipAlwaysOnTop,
                      color: alwaysOnTop
                          ? Theme.of(context).colorScheme.primary
                          : onSurface,
                      onPressed: _toggleAlwaysOnTop,
                    ),
                  if (_miniMode.canEnter)
                    onboardingStep(
                      context,
                      OnboardingStep.miniMode,
                      _TitleBarAction(
                        actionKey: const ValueKey('enter-mini-button'),
                        icon: Icons.picture_in_picture_alt_outlined,
                        tooltip: context.l10n.tooltipMiniMode,
                        onPressed: () => unawaited(_setMini(true)),
                      ),
                    ),
                  if (widget.nativeChrome)
                    WindowButtons(
                      onClose: _tray != null ? _handleWindowClose : null,
                    ),
                ],
              ),
            ),
            Expanded(
              child: Scaffold(
                body: Listener(
                  onPointerSignal: (pointerSignal) {
                    if (pointerSignal is PointerScrollEvent) {
                      if (pointerSignal.scrollDelta.dx > 0) {
                        setState(() {
                          _currentIndex = (_currentIndex + 1).clamp(0, 7);
                        });
                      } else if (pointerSignal.scrollDelta.dx < 0) {
                        setState(() {
                          _currentIndex = (_currentIndex - 1).clamp(0, 7);
                        });
                      }
                    }
                  },
                  child: IndexedStack(
                    index: _currentIndex,
                    children: [
                      receptionPage,
                      sendPage,
                      mapPage,
                      editorPage,
                      decoderPage,
                      statsPage,
                      simulationPage,
                      documentationPage,
                    ],
                  ),
                ),
                bottomNavigationBar: onboardingStep(
                  context,
                  OnboardingStep.tabs,
                  NavigationBar(
                    selectedIndex: _currentIndex,
                    onDestinationSelected: (index) =>
                        setState(() => _currentIndex = index),
                    destinations: [
                      NavigationDestination(
                        key: _tabKeys[0],
                        icon: const Icon(Icons.radio_outlined),
                        selectedIcon: const Icon(Icons.radio),
                        label: context.l10n.tabReception,
                      ),
                      NavigationDestination(
                        key: _tabKeys[1],
                        icon: const Icon(Icons.outbox_outlined),
                        selectedIcon: const Icon(Icons.outbox),
                        label: context.l10n.tabSend,
                      ),
                      NavigationDestination(
                        key: _tabKeys[2],
                        icon: const Icon(Icons.map_outlined),
                        selectedIcon: const Icon(Icons.map),
                        label: context.l10n.tabMap,
                      ),
                      NavigationDestination(
                        key: _tabKeys[3],
                        icon: const Icon(Icons.edit_note_outlined),
                        selectedIcon: const Icon(Icons.edit_note),
                        label: context.l10n.tabEditor,
                      ),
                      NavigationDestination(
                        key: _tabKeys[4],
                        icon: const Icon(Icons.manage_search_outlined),
                        selectedIcon: const Icon(Icons.manage_search),
                        label: context.l10n.tabTools,
                      ),
                      NavigationDestination(
                        key: _tabKeys[5],
                        icon: const Icon(Icons.bar_chart_outlined),
                        selectedIcon: const Icon(Icons.bar_chart),
                        label: context.l10n.tabStats,
                      ),
                      NavigationDestination(
                        key: _tabKeys[6],
                        icon: const Icon(Icons.bubble_chart_outlined),
                        selectedIcon: const Icon(Icons.bubble_chart),
                        label: context.l10n.tabSimulation,
                      ),
                      NavigationDestination(
                        key: _tabKeys[7],
                        icon: const Icon(Icons.menu_book_outlined),
                        selectedIcon: const Icon(Icons.menu_book),
                        label: context.l10n.tabDocs,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final miniActive = _miniMode.isActive;
    final fullRect = _miniMode.retainedFullRect;
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true):
          _openPalette,
      const SingleActivator(
        LogicalKeyboardKey.keyM,
        control: true,
        shift: true,
      ): () =>
          unawaited(miniActive ? _expandMini() : _setMini(true)),
      const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
      for (var i = 0; i < 8; i++)
        SingleActivator(_digitKey(i + 1), control: true): () {
          if (miniActive) _miniShellKey.currentState?.closeRoute();
          setState(() => _currentIndex = i);
        },
    };

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        focusNode: _rootFocusNode,
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _FullShellHost(
              retained: miniActive,
              retainedRect: fullRect,
              child: fullShell,
            ),
            if (miniActive)
              Positioned.fill(
                child: MiniShell(
                  key: _miniShellKey,
                  currentIndex: _currentIndex,
                  runtime: _miniRuntime,
                  boatFocus: _boatFocus,
                  pinned: alwaysOnTop,
                  canPin: _miniMode.canPin,
                  canMinimize: _miniMode.canEnter,
                  onTogglePin: _toggleAlwaysOnTop,
                  onTabSelected: (index) =>
                      setState(() => _currentIndex = index),
                  onExpand: () => unawaited(_expandMini()),
                  onMinimize: _windowBridge.minimize,
                  mapTileProvider: widget.miniMapTileProvider,
                  nativeChrome: widget.nativeChrome,
                  version: widget.version,
                ),
              ),
            if (_paletteOpen)
              Positioned.fill(child: _buildPaletteOverlay(context)),
          ],
        ),
      ),
    );
  }
}

LogicalKeyboardKey _digitKey(int value) {
  return switch (value) {
    1 => LogicalKeyboardKey.digit1,
    2 => LogicalKeyboardKey.digit2,
    3 => LogicalKeyboardKey.digit3,
    4 => LogicalKeyboardKey.digit4,
    5 => LogicalKeyboardKey.digit5,
    6 => LogicalKeyboardKey.digit6,
    7 => LogicalKeyboardKey.digit7,
    _ => LogicalKeyboardKey.digit8,
  };
}

class _FullShellHost extends StatelessWidget {
  final bool retained;
  final Rect? retainedRect;
  final Widget child;

  const _FullShellHost({
    required this.retained,
    required this.retainedRect,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = retained ? retainedRect : null;
        final width = rect?.width ?? constraints.maxWidth;
        final height = rect?.height ?? constraints.maxHeight;
        return ClipRect(
          clipBehavior: retained ? Clip.hardEdge : Clip.none,
          child: ExcludeSemantics(
            excluding: retained,
            child: ExcludeFocus(
              excluding: retained,
              child: TickerMode(
                enabled: !retained,
                child: Offstage(
                  offstage: retained,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: width,
                    maxWidth: width,
                    minHeight: height,
                    maxHeight: height,
                    child: SizedBox(width: width, height: height, child: child),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

const double _titleBarActionWidth = 34;
const double _titleBarActionHeight = 32;

class _TitleBarGlyph extends StatelessWidget {
  final IconData icon;
  final Color? color;

  const _TitleBarGlyph({required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _titleBarActionWidth,
      height: _titleBarActionHeight,
      child: Icon(
        icon,
        size: 18,
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

class _TitleBarAction extends StatelessWidget {
  final Key? actionKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  const _TitleBarAction({
    this.actionKey,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return HoverTooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: actionKey,
            borderRadius: BorderRadius.circular(6),
            onTap: onPressed,
            child: _TitleBarGlyph(icon: icon, color: color),
          ),
        ),
      ),
    );
  }
}

class _TitleBarBusyIndicator extends StatelessWidget {
  const _TitleBarBusyIndicator();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: _titleBarActionWidth,
      height: _titleBarActionHeight,
      child: Center(
        child: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

final buttonColors = WindowButtonColors(
  iconNormal: Colors.lightBlue,
  mouseOver: Colors.lightBlueAccent,
  mouseDown: Colors.blue,
  iconMouseOver: Colors.blueGrey,
  iconMouseDown: Colors.lightBlueAccent,
);

/// A small green pill shown next to the version number when a newer version is
/// available. Clicking it launches the update (foreground check, which on
/// Windows shows the updater UI and installs when confirmed).
class _UpdateBadge extends StatelessWidget {
  final String? version;
  final VoidCallback onPressed;

  const _UpdateBadge({required this.version, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final label = version == null || version!.isEmpty
        ? context.l10n.updateNewVersion('')
        : context.l10n.updateNewVersion(version!);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          mouseCursor: WidgetStateMouseCursor.clickable,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF2E7D32),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF4CAF50)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.system_update_alt,
                  size: 12,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final closeButtonColors = WindowButtonColors(
  mouseOver: const Color(0xFFD32F2F),
  mouseDown: const Color(0xFFB71C1C),
  iconNormal: const Color(0xFF805306),
  iconMouseOver: Colors.white,
);

class WindowButtons extends StatelessWidget {
  final VoidCallback? onClose;

  const WindowButtons({super.key, this.onClose});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        MinimizeWindowButton(colors: buttonColors),
        MaximizeWindowButton(colors: buttonColors),
        if (onClose != null)
          WindowButton(
            key: const ValueKey('window-close-button'),
            colors: closeButtonColors,
            onPressed: onClose,
            iconBuilder: (ctx) =>
                Icon(Icons.close, size: 16, color: ctx.iconColor),
          )
        else
          CloseWindowButton(colors: closeButtonColors),
      ],
    );
  }
}
