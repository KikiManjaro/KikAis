import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/tray_controller.dart';

const _labels = TrayLabels(
  show: 'Show',
  miniMode: 'Mini',
  fullMode: 'Full',
  startReception: 'Start',
  stopReception: 'Stop',
  alwaysOnTop: 'Pin',
  quit: 'Quit',
  tooltipRunning: 'Running',
  tooltipIdle: 'Idle',
);

void main() {
  test('tray state updates without a native tray and disposes safely', () {
    final controller = TrayController(
      onShow: () {},
      onToggleMini: () {},
      onToggleReception: () {},
      onTogglePinned: () {},
      onQuit: () {},
    );

    expect(controller.isStarted, isFalse);
    controller.update(_labels, running: true, mini: true, pinned: false);
    expect(controller.running, isTrue);
    expect(controller.mini, isTrue);
    expect(controller.pinned, isFalse);

    controller.update(_labels, running: false, mini: false, pinned: true);
    expect(controller.running, isFalse);
    expect(controller.mini, isFalse);
    expect(controller.pinned, isTrue);

    controller.dispose();
    controller.dispose();
  });
}
