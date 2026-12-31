import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:material_ui/material_ui.dart';

Widget appWindowFrame({
  required bool native,
  required double width,
  required Color color,
  required Widget child,
}) {
  if (native) {
    return WindowBorder(width: width, color: color, child: child);
  }
  return Container(
    foregroundDecoration: BoxDecoration(
      border: Border.all(color: color, width: width),
    ),
    child: child,
  );
}

Widget appWindowTitleBar({required bool native, required Widget child}) {
  return native ? WindowTitleBarBox(child: child) : child;
}

Widget appWindowDragArea({
  required bool native,
  Widget? child,
  VoidCallback? onDoubleTap,
}) {
  if (native) return MoveWindow(onDoubleTap: onDoubleTap, child: child);
  if (child == null) return const SizedBox.shrink();
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onDoubleTap: onDoubleTap,
    child: child,
  );
}
