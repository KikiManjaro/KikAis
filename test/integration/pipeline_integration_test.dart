import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/ais/ais_decoder.dart';
import 'package:kik_ais/boatmanager.dart';
import 'package:kik_ais/file_feed_player.dart';
import 'package:kik_ais/forwarder_service.dart';
import 'package:kik_ais/target_config.dart';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 8),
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

List<String> _collectDatagrams(RawDatagramSocket socket) {
  final received = <String>[];
  socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram != null) {
      received.add(utf8.decode(datagram.data, allowMalformed: true).trim());
    }
  });
  return received;
}

void main() {
  test(
    'TCP feed -> forwarder -> filtered/tagged UDP targets + decoder isolate',
    () async {
      final feedServer = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final feedSockets = <Socket>[];
      final headerSeen = StringBuffer();
      final serverSub = feedServer.listen((socket) {
        feedSockets.add(socket);
        socket.listen(
          (data) => headerSeen.write(utf8.decode(data, allowMalformed: true)),
          onError: (_) {},
        );
      });

      final udpAll = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final udpType5 = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final receivedAll = _collectDatagrams(udpAll);
      final receivedType5 = _collectDatagrams(udpType5);

      final manager = BoatManager();
      await manager.startDecoder();
      final service = ForwarderService(
        onLog: (line, flag, name) {
          unawaited(manager.processMessage(line, feed: name ?? 'feed'));
        },
        reconnectDelay: const Duration(milliseconds: 20),
      );
      await service.setTargets([
        TargetConfig(
          id: 'all',
          name: 'All tagged',
          protocol: ForwardProtocol.udpClient,
          host: '127.0.0.1',
          port: udpAll.port,
          sendFormat: NmeaFormat.tag,
          tagSourceId: 'SITEA',
        ),
        TargetConfig(
          id: 'type5',
          name: 'Type 5 only',
          protocol: ForwardProtocol.udpClient,
          host: '127.0.0.1',
          port: udpType5.port,
          allowedTypes: const {5},
        ),
      ]);
      await service.addFeed(
        'integration',
        'IF',
        '127.0.0.1',
        feedServer.port,
        header: '?WATCH={"enable":true,"raw":1}',
      );
      await service.start();

      await _waitFor(
        () => feedSockets.isNotEmpty,
        reason: 'feed never connected to the TCP server',
      );

      final type1 = encodePositionReport(
        mmsi: 226545000,
        latitude: 48.85,
        longitude: 1.05,
        sog: 12.0,
        cog: 250.0,
        heading: 90.0,
      );
      final type5Lines = encodeStaticAndVoyage(
        mmsi: 227000000,
        name: 'INTEGRATION',
        callSign: 'FLO21',
        destination: 'BREST',
      ).split('\n');
      expect(type5Lines.length, greaterThan(1));

      // Deliver through a real socket in awkward chunk boundaries.
      final wire = '$type1\r\n${type5Lines.join('\r\n')}\r\n';
      final bytes = utf8.encode(wire);
      for (var i = 0; i < bytes.length; i += 17) {
        final end = math.min(i + 17, bytes.length);
        feedSockets.first.add(bytes.sublist(i, end));
      }
      await feedSockets.first.flush();

      await _waitFor(
        () => headerSeen.toString().contains('?WATCH'),
        reason: 'feed header was not sent to the server',
      );
      await _waitFor(
        () => receivedAll.length >= 3,
        reason: 'not all frames reached the tagged target',
      );
      await _waitFor(
        () => receivedType5.length >= 2,
        reason: 'type 5 fragments did not reach the filtered target',
      );
      await _waitFor(
        () => manager.boats.length >= 2,
        reason: 'decoded boats never appeared in BoatManager',
      );

      expect(receivedAll, hasLength(3));
      expect(receivedAll.every((l) => l.startsWith(r'\s:SITEA')), isTrue);
      expect(receivedAll.first, endsWith(type1));
      expect(receivedType5, type5Lines);

      final vessel = manager.boats.firstWhere((b) => b.mmsi == '227000000');
      expect(vessel.name?.trim(), 'INTEGRATION');
      expect(
        manager.boats.map((b) => b.mmsi),
        containsAll(['226545000', '227000000']),
      );
      expect(manager.stats.totalDecoded, greaterThanOrEqualTo(2));

      await service.stop();
      for (final socket in feedSockets) {
        socket.destroy();
      }
      await serverSub.cancel();
      await feedServer.close();
      udpAll.close();
      udpType5.close();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      manager.dispose();
    },
  );

  test('FileFeedPlayer replays timestamped tags into the forwarder with import '
      'stripping', () async {
    final dir = await Directory.systemTemp.createTemp('kikais_int_file');
    try {
      final type1 = encodePositionReport(
        mmsi: 226545001,
        latitude: 47.99,
        longitude: -4.1,
        sog: 6.0,
        cog: 180.0,
        heading: 180.0,
      );
      final type5Lines = encodeStaticAndVoyage(
        mmsi: 227000001,
        name: 'REPLAY',
        callSign: 'FLO22',
      ).split('\n');
      final lines = [
        '${buildTagBlock(sourceId: 'FILE', timeMs: 0)}$type1',
        '${buildTagBlock(sourceId: 'FILE', timeMs: 30)}${type5Lines[0]}',
        '${buildTagBlock(sourceId: 'FILE', timeMs: 60)}${type5Lines[1]}',
      ];
      final file = File('${dir.path}/rec.nmea');
      await file.writeAsString('${lines.join('\n')}\n');

      final targetServer = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final accepted = Completer<Socket>();
      final serverSub = targetServer.listen((socket) {
        if (!accepted.isCompleted) accepted.complete(socket);
      });
      final service = ForwarderService(onLog: (_, _, _) {});
      await service.setTargets([
        TargetConfig(
          id: 'tcp',
          name: 'TCP target',
          protocol: ForwardProtocol.tcpClient,
          host: '127.0.0.1',
          port: targetServer.port,
        ),
      ]);
      service.importFormat = NmeaFormat.strip;
      await service.start();
      final socket = await accepted.future.timeout(const Duration(seconds: 5));
      final received = <String>[];
      final socketSub = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(received.add);

      final player = FileFeedPlayer(
        path: file.path,
        intervalMs: 1000,
        loop: false,
        useTimestamps: true,
      );
      player.onSentence = (nmea) => service.ingest('file', 'FILE', nmea);
      await player.load();
      expect(player.deltasMs, [30, 30, 1000]);
      player.start();

      await _waitFor(
        () => received.length >= 3,
        reason: 'replayed frames did not reach the TCP target',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(received, [type1, ...type5Lines]);

      player.dispose();
      await socketSub.cancel();
      socket.destroy();
      await serverSub.cancel();
      await targetServer.close();
      await service.stop();
    } finally {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    }
  });

  test(
    'a 2000-frame burst reaches a TCP target complete and in order',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      final serverSub = server.listen(sockets.add);
      final service = ForwarderService(onLog: (_, _, _) {});
      await service.setTargets([
        TargetConfig(
          id: 'tcp',
          name: 'TCP target',
          protocol: ForwardProtocol.tcpClient,
          host: '127.0.0.1',
          port: server.port,
        ),
      ]);
      await service.start();
      await _waitFor(
        () => sockets.isNotEmpty,
        reason: 'TCP target never connected',
      );

      final received = <String>[];
      final socketSub = sockets.first
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(received.add);
      final frameA = encodePositionReport(
        mmsi: 226000001,
        latitude: 48.1,
        longitude: 1.1,
        sog: 1.0,
        cog: 10.0,
        heading: 10.0,
      );
      final frameB = encodePositionReport(
        mmsi: 226000002,
        latitude: 48.2,
        longitude: 1.2,
        sog: 2.0,
        cog: 20.0,
        heading: 20.0,
      );
      final expected = <String>[];
      for (var i = 0; i < 2000; i++) {
        final frame = i.isEven ? frameA : frameB;
        expected.add(frame);
        await service.ingest('feed', 'f', frame);
      }

      await _waitFor(
        () => received.length >= expected.length,
        timeout: const Duration(seconds: 15),
        reason: 'burst incomplete: ${received.length}/${expected.length}',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(received, expected);

      await socketSub.cancel();
      for (final socket in sockets) {
        socket.destroy();
      }
      await serverSub.cancel();
      await server.close();
      await service.stop();
    },
  );
}
