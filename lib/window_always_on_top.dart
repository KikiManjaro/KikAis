import 'dart:ffi';
import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

typedef _SetWindowPosNative =
    Int32 Function(
      IntPtr hWnd,
      IntPtr hWndInsertAfter,
      Int32 x,
      Int32 y,
      Int32 cx,
      Int32 cy,
      Uint32 flags,
    );
typedef _SetWindowPosDart =
    int Function(
      int hWnd,
      int hWndInsertAfter,
      int x,
      int y,
      int cx,
      int cy,
      int flags,
    );

typedef _GtkSetKeepAboveNative =
    Void Function(Pointer<Void> window, Int32 setting);
typedef _GtkSetKeepAboveDart = void Function(Pointer<Void> window, int setting);

typedef _ObjcMsgSendNative =
    Void Function(
      Pointer<Void> receiver,
      Pointer<Void> selector,
      IntPtr argument,
    );
typedef _ObjcMsgSendDart =
    void Function(Pointer<Void> receiver, Pointer<Void> selector, int argument);

typedef _SelRegisterNameNative = Pointer<Void> Function(Pointer<Utf8> name);
typedef _SelRegisterNameDart = Pointer<Void> Function(Pointer<Utf8> name);

/// Keeps the main window above other application windows.
///
/// Uses the native window handle exposed by `bitsdojo_window`:
/// - Windows: `SetWindowPos` with `HWND_TOPMOST` / `HWND_NOTOPMOST`.
/// - Linux: `gtk_window_set_keep_above` (X11; some Wayland compositors ignore it).
/// - macOS: `-[NSWindow setLevel:]` with `NSFloatingWindowLevel`.
abstract final class WindowAlwaysOnTop {
  static const int _swpNoSize = 0x0001;
  static const int _swpNoMove = 0x0002;
  static const int _swpNoActivate = 0x0010;
  static const int _hwndTopMost = -1;
  static const int _hwndNotTopMost = -2;
  static const int _nsNormalWindowLevel = 0;
  static const int _nsFloatingWindowLevel = 3;

  static bool get isSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static bool setPinned(bool pinned) {
    if (!isSupported) return false;
    try {
      final handle = appWindow.handle;
      if (handle == null || handle == 0) return false;
      if (Platform.isWindows) return _setWindowsPinned(handle, pinned);
      if (Platform.isLinux) return _setLinuxPinned(handle, pinned);
      return _setMacPinned(handle, pinned);
    } catch (error) {
      debugPrint('WindowAlwaysOnTop: $error');
      return false;
    }
  }

  static bool _setWindowsPinned(int handle, bool pinned) {
    final user32 = DynamicLibrary.open('user32.dll');
    final setWindowPos = user32
        .lookupFunction<_SetWindowPosNative, _SetWindowPosDart>('SetWindowPos');
    final result = setWindowPos(
      handle,
      pinned ? _hwndTopMost : _hwndNotTopMost,
      0,
      0,
      0,
      0,
      _swpNoMove | _swpNoSize | _swpNoActivate,
    );
    return result != 0;
  }

  static bool _setLinuxPinned(int handle, bool pinned) {
    DynamicLibrary gtk;
    try {
      gtk = DynamicLibrary.open('libgtk-3.so.0');
    } catch (_) {
      gtk = DynamicLibrary.process();
    }
    final setKeepAbove = gtk
        .lookupFunction<_GtkSetKeepAboveNative, _GtkSetKeepAboveDart>(
          'gtk_window_set_keep_above',
        );
    setKeepAbove(Pointer<Void>.fromAddress(handle), pinned ? 1 : 0);
    return true;
  }

  static bool _setMacPinned(int handle, bool pinned) {
    DynamicLibrary objc;
    try {
      objc = DynamicLibrary.open('/usr/lib/libobjc.A.dylib');
    } catch (_) {
      objc = DynamicLibrary.process();
    }
    final msgSend = objc.lookupFunction<_ObjcMsgSendNative, _ObjcMsgSendDart>(
      'objc_msgSend',
    );
    final selRegister = objc
        .lookupFunction<_SelRegisterNameNative, _SelRegisterNameDart>(
          'sel_registerName',
        );
    final name = 'setLevel:'.toNativeUtf8(allocator: calloc);
    try {
      final selector = selRegister(name);
      msgSend(
        Pointer<Void>.fromAddress(handle),
        selector,
        pinned ? _nsFloatingWindowLevel : _nsNormalWindowLevel,
      );
    } finally {
      calloc.free(name);
    }
    return true;
  }
}
