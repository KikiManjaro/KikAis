import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/reception_page.dart';

void main() {
  group('sleptSinceLastHeartbeat', () {
    final heartbeat = DateTime(2026, 12, 2, 12, 0, 0);

    test('ignores a resume before any heartbeat', () {
      expect(sleptSinceLastHeartbeat(null, heartbeat), isFalse);
    });

    test('ignores a focus switch, which keeps the heartbeat alive', () {
      expect(
        sleptSinceLastHeartbeat(
          heartbeat,
          heartbeat.add(const Duration(seconds: 2)),
        ),
        isFalse,
      );
    });

    test('ignores a gap just under the threshold', () {
      expect(
        sleptSinceLastHeartbeat(
          heartbeat,
          heartbeat.add(hardwareSleepThreshold - const Duration(seconds: 1)),
        ),
        isFalse,
      );
    });

    test('detects sleep once the threshold is reached', () {
      expect(
        sleptSinceLastHeartbeat(
          heartbeat,
          heartbeat.add(hardwareSleepThreshold),
        ),
        isTrue,
      );
    });

    test('detects a long sleep', () {
      expect(
        sleptSinceLastHeartbeat(
          heartbeat,
          heartbeat.add(const Duration(hours: 8)),
        ),
        isTrue,
      );
    });
  });
}
