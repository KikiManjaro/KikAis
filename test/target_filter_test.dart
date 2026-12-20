import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/target_config.dart';

const String _type1Frame = '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*5C';
const String _type5Part1 =
    r'\s:NorSat_3,c:1234\!AIVDM,2,1,3,B,55?MbV02;H;s<HtKR20EHE:0@T4@Dn2222222216L961O5Gf0NSQEp6ClRp8,0*1C';
const String _type5Part2 = '!AIVDM,2,2,3,B,88888888880,2*25';
const String _type8Part1 =
    '!AIVDM,2,1,4,B,85Mv6J002GO?;H<A>0Mv:2wv0D0p0000000000,0*00';
const String _type8Part2 = '!AIVDM,2,2,4,B,00000000000,2*00';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail(reason ?? 'condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

TargetConfig _target(Set<int> allowedTypes) => TargetConfig(
  id: 't1',
  name: 'Test',
  protocol: ForwardProtocol.udpServer,
  host: '127.0.0.1',
  port: 10110,
  allowedTypes: allowedTypes,
);

void main() {
  group('tryExtractAisMessageType', () {
    test('reads the type from the first payload character', () {
      expect(tryExtractAisMessageType(_type1Frame), 1);
      expect(tryExtractAisMessageType(_type5Part1), 5);
    });

    test('accepts a leading NMEA 4.0 tag block', () {
      expect(tryExtractAisMessageType(_type5Part1), 5);
    });

    test('returns null for non-AIS or malformed lines', () {
      expect(tryExtractAisMessageType('hello world'), isNull);
      expect(tryExtractAisMessageType('!AIVDM,1,1,,A,,0*00'), isNull);
      expect(tryExtractAisMessageType('!AIVDM,1,1,,A,015Mv6J0,0*00'), isNull);
    });
  });

  group('shouldForwardToTarget', () {
    test('empty filter allows everything', () {
      expect(shouldForwardToTarget(_type1Frame, _target(const {})), isTrue);
    });

    test('allows matching types and blocks the others', () {
      expect(shouldForwardToTarget(_type1Frame, _target(const {1})), isTrue);
      expect(shouldForwardToTarget(_type1Frame, _target(const {5})), isFalse);
    });

    test('non-AIS lines pass through', () {
      expect(shouldForwardToTarget('hello world', _target(const {1})), isTrue);
    });

    test('an explicit messageType overrides payload parsing', () {
      expect(
        shouldForwardToTarget(_type5Part2, _target(const {5}), messageType: 5),
        isTrue,
      );
      expect(
        shouldForwardToTarget(_type5Part2, _target(const {1}), messageType: 5),
        isFalse,
      );
    });
  });

  group('AisTypeTracker', () {
    test('carries the first-fragment type over to later fragments', () {
      final tracker = AisTypeTracker();
      expect(tracker.resolve(_type5Part1, scope: 'feed'), 5);
      expect(tracker.resolve(_type5Part2, scope: 'feed'), 5);
      // The message is finished, a stray fragment is unresolved.
      expect(tracker.resolve(_type5Part2, scope: 'feed'), isNull);
    });

    test('scopes the state per feed and sequential id', () {
      final tracker = AisTypeTracker();
      expect(tracker.resolve(_type5Part1, scope: 'feedA'), 5);
      expect(tracker.resolve(_type5Part2, scope: 'feedB'), isNull);
    });
  });

  test('TargetConfig round-trips and validates allowedTypes', () {
    final config = _target(const {1, 5, 18});
    final restored = TargetConfig.fromJson(config.toJson());
    expect(restored.allowedTypes, {1, 5, 18});
    expect(config.toJson()['allowedTypes'], [1, 5, 18]);

    final cleared = config.copyWith(allowedTypes: const {});
    expect(cleared.allowedTypes, isEmpty);

    final legacy = TargetConfig.fromJson({
      'id': 't1',
      'name': 'Legacy',
      'protocol': 'udpServer',
      'host': '127.0.0.1',
      'port': 10110,
    });
    expect(legacy.allowedTypes, isEmpty);

    final sanitized = TargetConfig.fromJson({
      'id': 't1',
      'name': 'Bad',
      'protocol': 'udpServer',
      'host': '127.0.0.1',
      'port': 10110,
      'allowedTypes': [0, 1, 28, 5, 'x'],
    });
    expect(sanitized.allowedTypes, {1, 5});
  });

  test('forwarder filters messages per target across fragments', () async {
    final receiver = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final received = <String>[];
    receiver.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = receiver.receive();
      if (datagram != null) {
        received.add(String.fromCharCodes(datagram.data));
      }
    });

    final service = ForwarderService(onLog: (_, _, _) {});
    service.setTargets([
      TargetConfig(
        id: 'filtered',
        name: 'Type 5 only',
        protocol: ForwardProtocol.udpClient,
        host: '127.0.0.1',
        port: receiver.port,
        allowedTypes: const {5},
      ),
    ]);
    await service.start();

    await service.ingest('feed', 'f', _type1Frame);
    await service.ingest('feed', 'f', _type5Part1);
    await service.ingest('feed', 'f', _type5Part2);
    await service.ingest('feed', 'f', _type8Part1);
    await service.ingest('feed', 'f', _type8Part2);
    await _waitFor(
      () => received.length >= 2,
      reason: 'filtered fragments never reached the target',
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(received, [_type5Part1, _type5Part2]);

    await service.stop();
    receiver.close();
  });
}
