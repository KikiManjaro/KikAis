import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/boat_focus.dart';

void main() {
  group('BoatFocusController', () {
    test('focus selects a vessel, enables follow and bumps the request', () {
      final focus = BoatFocusController();
      var notifications = 0;
      focus.addListener(() => notifications++);

      focus.focus('227001234');

      expect(focus.selectedMmsi, '227001234');
      expect(focus.followingMmsi, '227001234');
      expect(focus.requestRevision, 1);
      expect(notifications, 1);
    });

    test('focus without follow clears following', () {
      final focus = BoatFocusController()..focus('227001234');
      focus.focus('227001234', follow: false);
      expect(focus.selectedMmsi, '227001234');
      expect(focus.followingMmsi, isNull);
    });

    test('following can be released without losing the selection', () {
      final focus = BoatFocusController()..focus('227001234');
      focus.releaseFollow();
      expect(focus.selectedMmsi, '227001234');
      expect(focus.followingMmsi, isNull);
    });

    test('selection can be cleared entirely', () {
      final focus = BoatFocusController()..focus('227001234');
      focus.clear();
      expect(focus.selectedMmsi, isNull);
      expect(focus.followingMmsi, isNull);
    });

    test('state mirrored from the full map does not bump the request', () {
      final focus = BoatFocusController();
      focus.mirrorFromMap(selected: '227001234', following: '227001234');
      expect(focus.selectedMmsi, '227001234');
      expect(focus.followingMmsi, '227001234');
      expect(focus.requestRevision, 0);
    });

    test('identical state does not notify twice', () {
      final focus = BoatFocusController();
      var notifications = 0;
      focus.addListener(() => notifications++);
      focus.mirrorFromMap(selected: '1', following: null);
      focus.mirrorFromMap(selected: '1', following: null);
      expect(notifications, 1);
    });
  });
}
