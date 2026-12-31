import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'mini_bounds_store.dart';
import 'mini_window_bridge.dart';

const Size miniDefaultSize = Size(420, 320);
const Size miniMinSize = Size(320, 220);
const Size miniMaxSize = Size(720, 560);
const Size fullMinSize = Size(640, 480);
const Size fullMaxSize = Size(16384, 16384);
const double miniScreenMargin = 16;

double _clamp(double value, double lower, double upper) {
  if (upper < lower) return lower;
  return math.min(math.max(value, lower), upper);
}

Rect placeMiniRect({required Rect fullRect, Rect? remembered}) {
  final safeFull =
      fullRect.isFinite && fullRect.width > 0 && fullRect.height > 0
      ? fullRect
      : const Rect.fromLTWH(0, 0, 1024, 810);
  final availableWidth = math.max(
    miniMinSize.width,
    safeFull.width - miniScreenMargin * 2,
  );
  final availableHeight = math.max(
    miniMinSize.height,
    safeFull.height - miniScreenMargin * 2,
  );
  final maxWidth = math.min(miniMaxSize.width, availableWidth);
  final maxHeight = math.min(miniMaxSize.height, availableHeight);

  final hasRemembered = remembered != null && remembered.isFinite;
  final width = _clamp(
    hasRemembered ? remembered.width : miniDefaultSize.width,
    miniMinSize.width,
    maxWidth,
  );
  final height = _clamp(
    hasRemembered ? remembered.height : miniDefaultSize.height,
    miniMinSize.height,
    maxHeight,
  );

  final defaultLeft = safeFull.right - width - miniScreenMargin;
  final requestedLeft = hasRemembered ? remembered.left : defaultLeft;
  final requestedTop = hasRemembered
      ? remembered.top
      : safeFull.top + miniScreenMargin;
  final left = _clamp(requestedLeft, safeFull.left, safeFull.right - width);
  final top = _clamp(requestedTop, safeFull.top, safeFull.bottom - height);
  return Rect.fromLTWH(left, top, width, height);
}

class MiniModeController extends ChangeNotifier {
  MiniModeController({
    required MiniWindowBridge bridge,
    required MiniBoundsStore boundsStore,
  }) : _bridge = bridge,
       _boundsStore = boundsStore;

  final MiniWindowBridge _bridge;
  final MiniBoundsStore _boundsStore;

  bool _active = false;
  bool _busy = false;
  Object? _lastError;
  Rect? _retainedFullRect;
  bool _returnMaximized = false;
  Rect? _miniRect;

  bool get isActive => _active;
  bool get isBusy => _busy;
  bool get canEnter => _bridge.isSupported;
  bool get canPin => _bridge.canPin;
  Object? get lastError => _lastError;
  Rect? get retainedFullRect => _active ? _retainedFullRect : null;
  Rect? get miniRect => _miniRect;

  Future<bool> enter() async {
    if (_active || _busy || !_bridge.isSupported) return _active;
    _busy = true;
    _lastError = null;
    notifyListeners();

    Rect? fullRect;
    bool wasMaximized = false;
    try {
      wasMaximized = _bridge.isMaximized;
      if (wasMaximized) _bridge.restore();
      fullRect = _bridge.windowRect;
      if (!fullRect.isFinite || fullRect.width < 100 || fullRect.height < 100) {
        throw StateError('Invalid full-window geometry');
      }
      final remembered = await _boundsStore.load();
      final target = placeMiniRect(fullRect: fullRect, remembered: remembered);
      _bridge.setLimits(min: miniMinSize, max: miniMaxSize);
      _bridge.setRect(target);

      _retainedFullRect = fullRect;
      _returnMaximized = wasMaximized;
      _miniRect = target;
      _active = true;
      await _boundsStore.save(target);
    } catch (error) {
      _lastError = error;
      _active = false;
      try {
        if (wasMaximized) _bridge.restore();
        _bridge.setLimits(min: fullMinSize, max: fullMaxSize);
        if (fullRect != null) _bridge.setRect(fullRect);
        if (wasMaximized) _bridge.maximize();
      } catch (_) {
        // Best-effort rollback; the full window remains usable.
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
    return _active;
  }

  Future<void> exit() async {
    if (!_active || _busy) return;
    _busy = true;
    notifyListeners();

    final fullRect = _retainedFullRect;
    final shouldMaximize = _returnMaximized;
    try {
      final current = _bridge.windowRect;
      if (current.isFinite) await _boundsStore.save(current);
    } catch (_) {
      // Saving the mini bounds must never block returning to the full window.
    }
    try {
      if (shouldMaximize) _bridge.restore();
      // bitsdojo ignores a null maxSize on Windows and keeps the previous cap,
      // which would clamp the restored rectangle to the mini maximum.
      _bridge.setLimits(min: fullMinSize, max: fullMaxSize);
      if (fullRect != null) _bridge.setRect(fullRect);
      if (shouldMaximize) _bridge.maximize();
      _lastError = null;
    } catch (error) {
      _lastError = error;
    } finally {
      _active = false;
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    if (_active) {
      await exit();
    } else {
      await enter();
    }
  }
}
