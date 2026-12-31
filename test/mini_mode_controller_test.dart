import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/mini/mini_bounds_store.dart';
import 'package:kik_ais/mini/mini_mode_controller.dart';
import 'package:kik_ais/mini/mini_window_bridge.dart';

class _FakeBridge implements MiniWindowBridge {
  Rect rect = const Rect.fromLTWH(100, 80, 1024, 810);
  bool maximized = false;
  bool pinned = false;
  bool supportsPin = true;
  bool failPin = false;
  bool failRect = false;
  Size? minSize;
  Size? maxSize;
  final List<String> calls = [];

  @override
  bool get isSupported => true;

  @override
  bool get canPin => supportsPin;

  @override
  bool get isMaximized => maximized;

  @override
  bool get isVisible => _visible;

  bool _visible = true;

  @override
  Rect get windowRect => rect;

  @override
  void hide() => _visible = false;

  @override
  void show() => _visible = true;

  @override
  void bringToFront() {}

  @override
  void close() {}

  @override
  void setLimits({Size? min, Size? max}) {
    minSize = min;
    maxSize = max;
    calls.add('limits');
  }

  @override
  void setRect(Rect value) {
    if (failRect) throw StateError('geometry failed');
    rect = value;
    calls.add('rect:${value.left},${value.top},${value.width},${value.height}');
  }

  @override
  void maximize() {
    maximized = true;
    calls.add('maximize');
  }

  @override
  void restore() {
    maximized = false;
    calls.add('restore');
  }

  @override
  void minimize() => calls.add('minimize');

  @override
  bool setPinned(bool value) {
    calls.add('pin:$value');
    if (failPin) return false;
    pinned = value;
    return true;
  }
}

class _MemoryStore implements MiniBoundsStore {
  Rect? rect;
  int saves = 0;

  @override
  Future<Rect?> load() async => rect;

  @override
  Future<void> save(Rect value) async {
    rect = value;
    saves++;
  }
}

void main() {
  group('placeMiniRect', () {
    const full = Rect.fromLTWH(0, 0, 1920, 1080);

    test('places the default size at the top-right of the full window', () {
      final placed = placeMiniRect(fullRect: full, remembered: null);
      expect(placed.size, miniDefaultSize);
      expect(placed.right, full.right - miniScreenMargin);
      expect(placed.top, full.top + miniScreenMargin);
    });

    test('reuses a remembered rectangle that still fits', () {
      const remembered = Rect.fromLTWH(300, 200, 500, 360);
      expect(placeMiniRect(fullRect: full, remembered: remembered), remembered);
    });

    test('pulls a remembered rectangle back inside the full window', () {
      const remembered = Rect.fromLTWH(5000, -400, 500, 360);
      final placed = placeMiniRect(fullRect: full, remembered: remembered);
      expect(placed.size, const Size(500, 360));
      expect(placed.right, lessThanOrEqualTo(full.right));
      expect(placed.left, greaterThanOrEqualTo(full.left));
      expect(placed.top, greaterThanOrEqualTo(full.top));
      expect(placed.bottom, lessThanOrEqualTo(full.bottom));
    });

    test('clamps remembered size to the mini bounds', () {
      const tiny = Rect.fromLTWH(10, 10, 50, 40);
      expect(placeMiniRect(fullRect: full, remembered: tiny).size, miniMinSize);
      const huge = Rect.fromLTWH(10, 10, 2000, 1500);
      final placed = placeMiniRect(fullRect: full, remembered: huge);
      expect(placed.width, lessThanOrEqualTo(miniMaxSize.width));
      expect(placed.height, lessThanOrEqualTo(miniMaxSize.height));
      expect(placed.left, greaterThanOrEqualTo(full.left));
      expect(placed.top, greaterThanOrEqualTo(full.top));
    });

    test('ignores a non-finite remembered rectangle', () {
      const broken = Rect.fromLTWH(double.nan, 0, 400, 300);
      final placed = placeMiniRect(fullRect: full, remembered: broken);
      expect(placed.size, miniDefaultSize);
      expect(placed.topLeft.isFinite, isTrue);
    });
  });

  group('MiniModeController', () {
    late _FakeBridge bridge;
    late _MemoryStore store;
    late MiniModeController controller;

    setUp(() {
      bridge = _FakeBridge();
      store = _MemoryStore();
      controller = MiniModeController(bridge: bridge, boundsStore: store);
    });

    test(
      'enter shrinks and remembers the full rectangle without forcing pin',
      () async {
        final entered = await controller.enter();

        expect(entered, isTrue);
        expect(controller.isActive, isTrue);
        expect(bridge.pinned, isFalse);
        expect(bridge.minSize, miniMinSize);
        expect(bridge.maxSize, miniMaxSize);
        expect(bridge.rect.size, miniDefaultSize);
        expect(bridge.rect.right, 1024 + 100 - miniScreenMargin);
        expect(
          controller.retainedFullRect,
          const Rect.fromLTWH(100, 80, 1024, 810),
        );
        expect(store.saves, 1);
      },
    );

    test('enter from a maximized window restores before capturing', () async {
      bridge.maximized = true;
      await controller.enter();

      expect(
        bridge.calls.indexOf('restore'),
        lessThan(bridge.calls.indexOf('limits')),
      );
      expect(
        controller.retainedFullRect,
        const Rect.fromLTWH(100, 80, 1024, 810),
      );
    });

    test(
      'exit restores geometry and maximization, leaving pin untouched',
      () async {
        bridge.maximized = true;
        await controller.enter();
        await controller.exit();

        expect(controller.isActive, isFalse);
        expect(bridge.rect, const Rect.fromLTWH(100, 80, 1024, 810));
        expect(bridge.maximized, isTrue);
        expect(bridge.pinned, isFalse);
        expect(bridge.minSize, fullMinSize);
        expect(bridge.maxSize, fullMaxSize);
      },
    );

    test(
      'enter and exit preserve a pinned window and never call setPinned',
      () async {
        bridge.pinned = true;
        await controller.enter();
        expect(bridge.pinned, isTrue);
        await controller.exit();
        expect(bridge.pinned, isTrue);
        expect(bridge.calls.where((c) => c.startsWith('pin:')), isEmpty);
      },
    );

    test('a geometry failure rolls back to the full window', () async {
      var rectCalls = 0;
      final failAfterCapture = _FailingAfterCaptureBridge(bridge, () {
        rectCalls++;
        return rectCalls > 0;
      });
      final failing = MiniModeController(
        bridge: failAfterCapture,
        boundsStore: store,
      );

      final entered = await failing.enter();

      expect(entered, isFalse);
      expect(failing.isActive, isFalse);
      expect(failing.lastError, isNotNull);
      expect(failAfterCapture.minSize, fullMinSize);
      expect(failAfterCapture.maxSize, fullMaxSize);
      expect(failAfterCapture.rect, const Rect.fromLTWH(100, 80, 1024, 810));
      expect(failAfterCapture.pinned, isFalse);
    });

    test('re-entering reuses the last mini rectangle', () async {
      await controller.enter();
      bridge.setRect(const Rect.fromLTWH(150, 150, 520, 380));
      await controller.exit();

      await controller.enter();
      expect(bridge.rect, const Rect.fromLTWH(150, 150, 520, 380));
    });

    test('toggle flips between full and mini', () async {
      await controller.toggle();
      expect(controller.isActive, isTrue);
      await controller.toggle();
      expect(controller.isActive, isFalse);
    });
  });
}

class _FailingAfterCaptureBridge extends _FakeBridge {
  _FailingAfterCaptureBridge(this.inner, this._failNextRect);

  final _FakeBridge inner;
  final bool Function() _failNextRect;
  int _rectWrites = 0;

  @override
  Rect get rect => inner.rect;

  @override
  bool get isMaximized => inner.maximized;

  @override
  set maximized(bool value) => inner.maximized = value;

  @override
  bool get pinned => inner.pinned;

  @override
  set pinned(bool value) => inner.pinned = value;

  @override
  Size? get minSize => inner.minSize;

  @override
  set minSize(Size? value) => inner.minSize = value;

  @override
  Size? get maxSize => inner.maxSize;

  @override
  set maxSize(Size? value) => inner.maxSize = value;

  @override
  void setRect(Rect value) {
    _rectWrites++;
    if (_failNextRect() && _rectWrites == 1) {
      throw StateError('cannot resize');
    }
    inner.setRect(value);
  }

  @override
  void setLimits({Size? min, Size? max}) => inner.setLimits(min: min, max: max);

  @override
  void maximize() => inner.maximize();

  @override
  void restore() => inner.restore();

  @override
  bool setPinned(bool value) => inner.setPinned(value);
}
