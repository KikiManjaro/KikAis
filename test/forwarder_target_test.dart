import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/target_config.dart';

const String _frame = '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*5C';

TargetConfig _tcpClient(int port, {String id = 't1'}) => TargetConfig(
  id: id,
  name: 'tcp-client',
  protocol: ForwardProtocol.tcpClient,
  host: '127.0.0.1',
  port: port,
);

TargetConfig _udpClient(int port, {String id = 't1', required String host}) =>
    TargetConfig(
      id: id,
      name: 'udp-client',
      protocol: ForwardProtocol.udpClient,
      host: host,
      port: port,
    );

/// Binds a loopback TCP server and records the accepted connections and the
/// lines they receive.
class _TcpProbe {
  late final ServerSocket server;
  final List<Socket> connections = [];
  final List<String> receivedLines = [];
  StreamSubscription<Socket>? _subscription;

  int get port => server.port;

  Future<void> start({int? port}) async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, port ?? 0);
    _subscription = server.listen((socket) {
      connections.add(socket);
      socket.listen((data) {
        receivedLines.addAll(String.fromCharCodes(data).split('\n'));
      }, onError: (_) {});
    });
  }

  Future<void> stop() async {
    for (final connection in connections) {
      connection.destroy();
    }
    await _subscription?.cancel();
    await server.close();
  }
}

Future<void> _until(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<int> _freePort() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = server.port;
  await server.close();
  return port;
}

Future<int> _freeUdpPort() async {
  final server = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = server.port;
  server.close();
  return port;
}

void main() {
  test(
    'tcp client reconnects after the server closes the connection',
    () async {
      final probe = _TcpProbe();
      await probe.start();
      final service = ForwarderService(
        onLog: (_, _, _) {},
        reconnectDelay: const Duration(milliseconds: 20),
      );
      await service.setTargets([_tcpClient(probe.port)]);
      await service.start();
      await _until(() => probe.connections.isNotEmpty);
      expect(probe.connections, hasLength(1));

      probe.connections.first.destroy();
      await _until(() => probe.connections.length >= 2);

      await service.sendRaw(_frame);
      await _until(() => probe.receivedLines.any((l) => l.contains('AIVDM')));

      await service.stop();
      await probe.stop();
    },
  );

  test(
    'a dead tcp client target raises no unhandled error and no spam',
    () async {
      final probe = _TcpProbe();
      await probe.start();
      final unhandled = <Object>[];
      final statuses = <LogMessage>[];
      await runZonedGuarded(() async {
        final service = ForwarderService(
          onLog: (_, _, _) {},
          onStatus: statuses.add,
          reconnectDelay: const Duration(milliseconds: 500),
        );
        await service.setTargets([_tcpClient(probe.port)]);
        await service.start();
        await _until(() => probe.connections.isNotEmpty);
        probe.connections.first.destroy();

        for (var i = 0; i < 200; i++) {
          await service.sendRaw(_frame);
          if (i % 20 == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await service.stop();
      }, (error, _) => unhandled.add(error));

      expect(unhandled, isEmpty);
      expect(
        statuses.where((m) => m.key == 'sendError'),
        hasLength(lessThanOrEqualTo(2)),
      );
      await probe.stop();
    },
  );

  test('tcp client connects when the server appears after startup', () async {
    final port = await _freePort();
    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 20),
    );
    await service.setTargets([_tcpClient(port)]);
    await service.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final probe = _TcpProbe();
    await probe.start(port: port);

    await _until(() => probe.connections.isNotEmpty);
    await service.sendRaw(_frame);
    await _until(() => probe.receivedLines.any((l) => l.contains('AIVDM')));

    await service.stop();
    await probe.stop();
  });

  test('target reconnection stops when the forwarder stops', () async {
    final port = await _freePort();
    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 20),
    );
    await service.setTargets([_tcpClient(port)]);
    await service.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await service.stop();

    final probe = _TcpProbe();
    await probe.start(port: port);
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(probe.connections, isEmpty);

    await probe.stop();
  });

  test('udp client sends to a hostname target', () async {
    final server = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final received = <Datagram>[];
    final subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = server.receive();
      if (datagram != null) received.add(datagram);
    });

    final statuses = <LogMessage>[];
    final service = ForwarderService(
      onLog: (_, _, _) {},
      onStatus: statuses.add,
    );
    await service.setTargets([_udpClient(server.port, host: 'localhost')]);
    await service.start();
    await _until(() => statuses.any((m) => m.key == 'targetConnected'));
    await service.sendRaw(_frame);
    await _until(() => received.isNotEmpty);
    expect(String.fromCharCodes(received.first.data), contains('AIVDM'));

    await service.stop();
    await subscription.cancel();
    server.close();
  });

  test('udp client logs a send failure once, not per frame', () async {
    final unhandled = <Object>[];
    final statuses = <LogMessage>[];
    await runZonedGuarded(() async {
      final service = ForwarderService(
        onLog: (_, _, _) {},
        onStatus: statuses.add,
      );
      await service.setTargets([
        _udpClient(33333, host: 'no-such-host-kikais.invalid'),
      ]);
      await service.start();
      for (var i = 0; i < 100; i++) {
        await service.sendRaw(_frame);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await service.stop();
    }, (error, _) => unhandled.add(error));

    expect(unhandled, isEmpty);
    expect(
      statuses.where((m) => m.key == 'sendError'),
      hasLength(lessThanOrEqualTo(2)),
    );
  });

  test('udp client keeps delivering after the server restarts', () async {
    final port = await _freeUdpPort();
    var firstReceived = 0;
    var server = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      port,
    );
    var subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      if (server.receive() != null) firstReceived++;
    });

    final statuses = <LogMessage>[];
    final service = ForwarderService(
      onLog: (_, _, _) {},
      onStatus: statuses.add,
    );
    await service.setTargets([_udpClient(port, host: '127.0.0.1')]);
    await service.start();
    await _until(() => statuses.any((m) => m.key == 'targetConnected'));
    await service.sendRaw(_frame);
    await _until(() => firstReceived >= 1);

    await subscription.cancel();
    server.close();

    for (var i = 0; i < 20; i++) {
      await service.sendRaw(_frame);
    }

    var secondReceived = 0;
    server = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, port);
    subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      if (server.receive() != null) secondReceived++;
    });
    await service.sendRaw(_frame);
    await _until(() => secondReceived >= 1);

    await service.stop();
    await subscription.cancel();
    server.close();
  });

  test(
    'tcp server target drops a dead client without unhandled errors',
    () async {
      final port = await _freePort();
      final unhandled = <Object>[];
      var aReceivedLength = -1;
      var completed = false;
      Socket? clientA;

      await runZonedGuarded(() async {
        final service = ForwarderService(onLog: (_, _, _) {});
        await service.setTargets([
          TargetConfig(
            id: 't1',
            name: 'tcp-server',
            protocol: ForwardProtocol.tcpServer,
            host: '0.0.0.0',
            port: port,
          ),
        ]);
        await service.start();

        clientA = await Socket.connect(InternetAddress.loopbackIPv4, port);
        final clientB = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
        );
        // Give the target time to accept both connections.
        await Future<void>.delayed(const Duration(milliseconds: 300));

        final aReceived = <int>[];
        clientA!.listen(aReceived.addAll, onError: (_) {});
        clientB.destroy();

        for (var i = 0; i < 200; i++) {
          await service.sendRaw(_frame);
          if (i % 20 == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await service.stop();
        aReceivedLength = aReceived.length;
        completed = true;
      }, (error, _) => unhandled.add(error));

      expect(completed, isTrue);
      expect(unhandled, isEmpty);
      expect(aReceivedLength, greaterThan(0));
      clientA?.destroy();
    },
  );

  test('setTargets recreates a target whose endpoint changed', () async {
    final probeA = _TcpProbe();
    final probeB = _TcpProbe();
    await probeA.start();
    await probeB.start();

    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 20),
    );
    final target = _tcpClient(probeA.port);
    await service.setTargets([target]);
    await service.start();
    await _until(() => probeA.connections.isNotEmpty);

    await service.setTargets([
      target.copyWith(host: '127.0.0.1', port: probeB.port),
    ]);
    await _until(() => probeB.connections.isNotEmpty);

    await service.sendRaw(_frame);
    await _until(() => probeB.receivedLines.any((l) => l.contains('AIVDM')));

    await service.stop();
    await probeA.stop();
    await probeB.stop();
  });
}
