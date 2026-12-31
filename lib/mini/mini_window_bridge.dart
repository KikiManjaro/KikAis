import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/painting.dart';

import '../window_always_on_top.dart';

abstract class MiniWindowBridge {
  bool get isSupported;
  bool get canPin;
  bool get isMaximized;
  bool get isVisible;
  Rect get windowRect;

  void setLimits({Size? min, Size? max});
  void setRect(Rect value);
  void maximize();
  void restore();
  void minimize();
  void hide();
  void show();
  void bringToFront();
  void close();
  bool setPinned(bool value);
}

class DesktopMiniWindowBridge implements MiniWindowBridge {
  const DesktopMiniWindowBridge();

  @override
  bool get isSupported => WindowAlwaysOnTop.isSupported;

  @override
  bool get canPin => WindowAlwaysOnTop.isSupported;

  @override
  bool get isMaximized => appWindow.isMaximized;

  @override
  bool get isVisible => appWindow.isVisible;

  @override
  Rect get windowRect => appWindow.rect;

  @override
  void setLimits({Size? min, Size? max}) {
    appWindow.minSize = min;
    appWindow.maxSize = max;
  }

  @override
  void setRect(Rect value) => appWindow.rect = value;

  @override
  void maximize() => appWindow.maximize();

  @override
  void restore() => appWindow.restore();

  @override
  void minimize() => appWindow.minimize();

  @override
  void hide() => appWindow.hide();

  @override
  void show() => appWindow.show();

  @override
  void bringToFront() => WindowAlwaysOnTop.bringToFront();

  @override
  void close() => appWindow.close();

  @override
  bool setPinned(bool value) => WindowAlwaysOnTop.setPinned(value);
}
