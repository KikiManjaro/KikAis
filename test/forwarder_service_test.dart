import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/forwarder_service.dart';

void main() {
  test('coalesces high-frequency feed status updates', () async {
    final service = ForwarderService(onLog: (_, _, _) {});
    var notifications = 0;
    service.feedStatuses.addListener(() => notifications++);

    for (var i = 1; i <= 100; i++) {
      service.setFeedStatus(
        'burst',
        FeedStatus(connected: true, messageCount: i),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));

    expect(notifications, lessThan(10));
    expect(service.feedStatuses.value['burst']?.messageCount, 100);
  });

  test('handles a 2000-frame burst in three target queues', () async {
    final counts = [0, 0, 0];
    final queues = [
      for (var i = 0; i < 3; i++)
        TargetSendQueue(writer: (_) async => counts[i]++),
    ];
    final stopwatch = Stopwatch()..start();
    for (var i = 0; i < 2000; i++) {
      for (final queue in queues) {
        queue.enqueue('frame$i');
      }
    }
    await Future.wait(queues.map((queue) => queue.idle));
    stopwatch.stop();

    expect(counts, [2000, 2000, 2000]);
    debugPrint(
      '2000-frame x3 target burst: ${stopwatch.elapsedMilliseconds}ms',
    );
  });

  test('send queue keeps order and drops the oldest pending lines', () async {
    final writes = <String>[];
    final release = Completer<void>();
    final queue = TargetSendQueue(
      maxPending: 2,
      writer: (line) async {
        writes.add(line);
        if (line == 'one') await release.future;
      },
    );

    queue.enqueue('one');
    queue.enqueue('two');
    queue.enqueue('three');
    queue.enqueue('four');
    release.complete();
    await queue.idle;

    expect(writes, ['one', 'three', 'four']);
    expect(queue.dropped, 1);
  });

  test('reconnects after the remote socket closes', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final connections = <Socket>[];
    final accepted = StreamController<Socket>.broadcast();
    final serverSubscription = server.listen((socket) {
      connections.add(socket);
      accepted.add(socket);
    });
    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 10),
    );

    await service.addFeed(
      'test',
      '',
      InternetAddress.loopbackIPv4.address,
      server.port,
    );
    await service.start();
    await accepted.stream.first.timeout(const Duration(seconds: 1));

    connections.first.destroy();
    await accepted.stream.first.timeout(const Duration(seconds: 1));

    expect(connections, hasLength(2));
    await service.stop();
    await accepted.close();
    await serverSubscription.cancel();
    await server.close();
    for (final socket in connections) {
      socket.destroy();
    }
  });

  test(
    'does not wait forever when a feed is removed during reconnect delay',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final service = ForwarderService(
        onLog: (_, _, _) {},
        reconnectDelay: const Duration(seconds: 1),
      );
      await service.addFeed(
        'test',
        '',
        InternetAddress.loopbackIPv4.address,
        server.port,
      );
      await service.start();
      await service.removeFeed('test');

      await service.stop().timeout(const Duration(seconds: 1));
      await server.close();
    },
  );

  test('send queue keeps draining after a writer throws', () async {
    final writes = <String>[];
    final queue = TargetSendQueue(
      writer: (line) async {
        writes.add(line);
        if (line == 'bad') throw StateError('write failed');
      },
    );
    queue.enqueue('one');
    queue.enqueue('bad');
    queue.enqueue('three');
    await queue.idle;
    expect(writes, ['one', 'bad', 'three']);
  });

  test('removeFeedStatus is not undone by the coalescing timer', () async {
    final service = ForwarderService(onLog: (_, _, _) {});
    service.setFeedStatus(
      'ghost',
      const FeedStatus(connected: true, messageCount: 1),
    );
    // Coalesced counter update schedules the 50 ms timer.
    service.setFeedStatus(
      'ghost',
      const FeedStatus(connected: true, messageCount: 2),
    );
    service.removeFeedStatus('ghost');

    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(service.feedStatuses.value.containsKey('ghost'), isFalse);
  });

  test('an immediate state change cancels a pending counter update', () async {
    final service = ForwarderService(onLog: (_, _, _) {});
    service.setFeedStatus(
      'feed',
      const FeedStatus(connected: true, messageCount: 1),
    );
    service.setFeedStatus(
      'feed',
      const FeedStatus(connected: true, messageCount: 2),
    );
    service.setFeedStatus(
      'feed',
      const FeedStatus(connected: false, error: 'down'),
    );

    await Future<void>.delayed(const Duration(milliseconds: 120));
    final status = service.feedStatuses.value['feed'];
    expect(status?.connected, isFalse);
    expect(status?.error, 'down');
    expect(status?.messageCount, 0);
  });

  test('start is idempotent and opens one connection per feed', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <Socket>[];
    final subscription = server.listen(sockets.add);
    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 10),
    );
    await service.addFeed(
      'feed',
      '',
      InternetAddress.loopbackIPv4.address,
      server.port,
    );
    await service.start();
    await service.start();
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(sockets, hasLength(1));

    await service.stop();
    for (final socket in sockets) {
      socket.destroy();
    }
    await subscription.cancel();
    await server.close();
  });

  test('a throwing log callback does not abort ingestion', () async {
    var calls = 0;
    final service = ForwarderService(
      onLog: (_, _, _) {
        calls++;
        throw StateError('log sink failed');
      },
    );
    const frame = '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*5C';
    await service.ingest('feed', 'f', frame);
    await service.ingest('feed', 'f', frame);
    expect(calls, 2);
  });

  test('feed watchdog forces a reconnect when a peer goes silent', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final connections = <Socket>[];
    final subscription = server.listen(connections.add);
    final service = ForwarderService(
      onLog: (_, _, _) {},
      reconnectDelay: const Duration(milliseconds: 10),
      feedWatchdogInterval: const Duration(milliseconds: 20),
      feedSilentTimeout: const Duration(milliseconds: 60),
    );
    await service.addFeed(
      'silent',
      '',
      InternetAddress.loopbackIPv4.address,
      server.port,
    );
    await service.start();

    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (connections.length < 2 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(connections.length, greaterThanOrEqualTo(2));

    await service.stop();
    for (final socket in connections) {
      socket.destroy();
    }
    await subscription.cancel();
    await server.close();
  });
}
