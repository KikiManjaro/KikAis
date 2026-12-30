import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'perf_probe.dart';

import 'ais/ais_decoder.dart' show NmeaFormat, NmeaSentence, applyNmeaFormat;
import 'ais/src/nmea/nmea_format.dart' show nmeaLines;
import 'target_config.dart';

enum ForwardProtocol { udpServer, tcpClient, udpClient, tcpServer }

typedef LogCallback =
    void Function(String message, String? starter, String? name);
typedef StatusCallback = void Function(LogMessage message);

/// A structured, localizable status message shown in the reception log.
/// [fallback] is the English text used when no localization is available.
class LogMessage {
  final String key;
  final Map<String, Object?> args;
  final String fallback;

  const LogMessage(this.key, this.args, this.fallback);
}

/// Serializes writes to one target without allowing a slow destination to
/// block the feed pipeline indefinitely.
class TargetSendQueue {
  final int maxPending;
  final Future<void> Function(String line) writer;
  final List<String> _pending = [];
  Future<void> _idle = Future<void>.value();
  bool _draining = false;
  int dropped = 0;

  TargetSendQueue({required this.writer, this.maxPending = 2048})
    : assert(maxPending > 0);

  Future<void> get idle => _idle;

  void enqueue(String line) {
    if (_pending.length >= maxPending) {
      _pending.removeAt(0);
      dropped++;
    }
    _pending.add(line);
    if (_draining) return;
    _draining = true;
    final completer = Completer<void>();
    _idle = completer.future;
    unawaited(_drain(completer));
  }

  Future<void> _drain(Completer<void> completer) async {
    try {
      while (_pending.isNotEmpty) {
        final line = _pending.removeAt(0);
        try {
          await writer(line);
        } catch (_) {
          // Keep draining after a failed write so later frames are not stuck.
        }
      }
    } finally {
      _draining = false;
      completer.complete();
    }
  }
}

typedef DataCallback =
    Future<void> Function(String feedName, String flag, String line);

/// Time after which a silent UDP peer is forgotten.
const Duration kUdpPeerTimeout = Duration(seconds: 60);

/// Maximum number of simultaneous UDP peers a listening target remembers.
const int kMaxUdpPeers = 32;

class FeedStatus {
  final bool connecting;
  final bool connected;
  final String? error;
  final int messageCount;
  final DateTime? lastMessageAt;

  const FeedStatus({
    this.connecting = false,
    this.connected = false,
    this.error,
    this.messageCount = 0,
    this.lastMessageAt,
  });

  FeedStatus copyWith({
    bool? connecting,
    bool? connected,
    String? error,
    bool clearError = false,
    int? messageCount,
    DateTime? lastMessageAt,
  }) => FeedStatus(
    connecting: connecting ?? this.connecting,
    connected: connected ?? this.connected,
    error: clearError ? null : (error ?? this.error),
    messageCount: messageCount ?? this.messageCount,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
  );
}

/// Whether [line] may be forwarded to [config]. A target without an
/// [TargetConfig.allowedTypes] filter accepts everything; non-AIS and
/// unparseable lines pass through so status and metadata lines are not lost.
/// [messageType] overrides parsing when the type is already known (for
/// example on the second fragment of a multi-part message).
bool shouldForwardToTarget(
  String line,
  TargetConfig config, {
  int? messageType,
}) {
  if (config.allowedTypes.isEmpty) return true;
  final type = messageType ?? tryExtractAisMessageType(line);
  if (type == null) return true;
  return config.allowedTypes.contains(type);
}

/// Extracts the AIS message type (the first 6 payload bits) from a single
/// NMEA sentence without decoding the whole message. Returns null for
/// non-AIS lines and malformed payloads. Fragments after the first do not
/// carry the type; use [AisTypeTracker] for multi-fragment traffic.
int? tryExtractAisMessageType(String line) {
  final sentence = NmeaSentence.tryParse(line.trim());
  if (sentence == null) return null;
  return _aisTypeFromPayload(sentence.payload);
}

int? _aisTypeFromPayload(String payload) {
  if (payload.isEmpty) return null;
  final c = payload.codeUnitAt(0);
  final int value;
  if (c >= 48 && c <= 87) {
    value = c - 48;
  } else if (c >= 96 && c <= 119) {
    value = c - 56;
  } else {
    return null;
  }
  return value >= 1 && value <= 27 ? value : null;
}

/// Tracks the message type of in-flight multi-fragment messages so that
/// fragments 2..n are filtered like their first fragment. Entries expire
/// after a short delay if a message never completes.
class AisTypeTracker {
  static const _ttl = Duration(seconds: 10);
  final Map<String, _PendingType> _pending = {};

  int? resolve(String line, {String scope = ''}) {
    final sentence = NmeaSentence.tryParse(line.trim());
    if (sentence == null) return null;
    if (sentence.fragmentCount <= 1) {
      return _aisTypeFromPayload(sentence.payload);
    }
    final key =
        '$scope|${sentence.talker}|${sentence.sequentialId}|'
        '${sentence.channel}|${sentence.fragmentCount}';
    final now = DateTime.now();
    if (sentence.fragmentNumber == 1) {
      _prune(now);
      final type = _aisTypeFromPayload(sentence.payload);
      _pending[key] = _PendingType(type, now.add(_ttl));
      return type;
    }
    final pending = _pending[key];
    if (pending == null || pending.expiresAt.isBefore(now)) {
      _pending.remove(key);
      return null;
    }
    if (sentence.fragmentNumber >= sentence.fragmentCount) {
      _pending.remove(key);
    }
    return pending.type;
  }

  void clear() => _pending.clear();

  void _prune(DateTime now) {
    _pending.removeWhere((_, entry) => entry.expiresAt.isBefore(now));
  }
}

class _PendingType {
  final int? type;
  final DateTime expiresAt;

  const _PendingType(this.type, this.expiresAt);
}

/// Receives AIS frames from feeds (reception) and forwards them to every
/// enabled [TargetConfig] (send).
class ForwarderService {
  static const _statusUpdateInterval = Duration(milliseconds: 50);
  final LogCallback onLog;
  final StatusCallback? onStatus;
  final Duration reconnectDelay;

  /// How often a feed checks whether it has been silent for too long.
  final Duration feedWatchdogInterval;

  /// Silence after which a feed socket is forcibly reconnected.
  final Duration feedSilentTimeout;

  ForwarderService({
    required this.onLog,
    this.onStatus,
    this.reconnectDelay = const Duration(seconds: 5),
    this.feedWatchdogInterval = const Duration(seconds: 15),
    this.feedSilentTimeout = const Duration(seconds: 45),
  });

  void _status(LogMessage m) {
    if (onStatus != null) {
      onStatus!(m);
    } else {
      onLog(m.fallback, null, null);
    }
  }

  final Map<String, _FeedConnection> _feeds = {};
  final ValueNotifier<Map<String, FeedStatus>> feedStatuses = ValueNotifier({});
  final Map<String, _TargetConnection> _targets = {};
  final Map<String, Future<void>> _targetLoops = {};
  final Map<String, FeedStatus> _pendingStatuses = {};
  final AisTypeTracker _typeTracker = AisTypeTracker();
  Timer? _statusUpdateTimer;

  bool get _hasTypeFilters =>
      _targets.values.any((t) => t.config.allowedTypes.isNotEmpty);

  List<TargetConfig> configuredTargets = [];
  bool _running = false;
  bool _stopping = false;

  /// How frames are normalized when they enter the pipeline (import): keep
  /// them as received, strip their tag blocks, or tag them.
  NmeaFormat importFormat = NmeaFormat.passthrough;

  /// Source id used when [importFormat] is [NmeaFormat.tag].
  String importTagSourceId = 'KIKAIS';

  /// Stores the configured destinations and, while running, connects /
  /// disconnects the corresponding transports. Connections are attempted in
  /// the background: a dead endpoint must not block this call, and the
  /// reconnect loop keeps retrying until the forwarder stops.
  Future<void> setTargets(List<TargetConfig> list) async {
    configuredTargets = List.of(list);
    if (!_running) return;

    for (final id in List.of(_targets.keys)) {
      final existing = _targets[id]!;
      final found = configuredTargets.where((c) => c.id == id).toList();
      if (found.isEmpty ||
          !found.first.enabled ||
          !existing.config.configEquals(found.first)) {
        _targetLoops.remove(id);
        unawaited(_targets.remove(id)?.disconnect());
      }
    }
    for (final t in configuredTargets) {
      if (t.enabled && !_targets.containsKey(t.id)) {
        final conn = _TargetConnection(t, onLog, _status);
        _targets[t.id] = conn;
        final loop = _connectTarget(conn);
        _targetLoops[t.id] = loop;
        unawaited(loop);
      }
    }
  }

  Future<void> start() async {
    if (_running) return;
    _stopping = false;
    _running = true;
    await setTargets(configuredTargets);
    for (final feed in List.of(_feeds.values)) {
      unawaited(_connectFeed(feed));
    }
  }

  Future<void> stop() async {
    _stopping = true;
    _running = false;
    _status(const LogMessage('stopping', {}, 'Stopping forwarder...'));
    for (var feed in _feeds.values) {
      await feed.disconnect();
    }
    _feeds.clear();
    for (final t in _targets.values) {
      await t.disconnect();
    }
    _targets.clear();
    // Wait for the connect loops to settle: an in-flight Socket.connect must
    // not outlive stop(), or it could complete against whatever listens on
    // the port next.
    for (final loop in _targetLoops.values) {
      await loop;
    }
    _targetLoops.clear();
    _typeTracker.clear();
    _statusUpdateTimer?.cancel();
    _statusUpdateTimer = null;
    _pendingStatuses.clear();
    feedStatuses.value = {};
    _status(const LogMessage('stopped', {}, 'Forwarder stopped.'));
  }

  /// Forwards raw NMEA lines to every connected target, applying each
  /// target's configured frame format. Multi-fragment messages arrive as
  /// several lines and are forwarded one sentence at a time.
  Future<void> _send(String line) async {
    final tracker = _hasTypeFilters ? AisTypeTracker() : null;
    for (final frame in nmeaLines(line)) {
      final type = tracker?.resolve(frame, scope: 'raw');
      for (final t in _targets.values) {
        if (!shouldForwardToTarget(frame, t.config, messageType: type)) {
          continue;
        }
        final out = applyNmeaFormat(
          frame,
          t.config.sendFormat,
          sourceId: t.config.tagSourceId ?? t.config.name,
        );
        if (out.isNotEmpty) t.send(out);
      }
    }
  }

  Future<void> sendRaw(String nmea) => _send(nmea);

  /// Injects a raw NMEA line into the pipeline as if it came from [feedName]
  /// (used by the simulation tab): it is forwarded to the enabled targets,
  /// logged and decoded exactly like a real feed frame.
  Future<void> ingest(String feedName, String flag, String line) =>
      _handleData(feedName, flag, line);

  Future<void> addFeed(
    String name,
    String flag,
    String host,
    int port, {
    String? header,
  }) async {
    if (_feeds.containsKey(name)) return;

    final feed = _FeedConnection(
      name,
      flag,
      host,
      port,
      header,
      watchdogInterval: feedWatchdogInterval,
      silentTimeout: feedSilentTimeout,
    );
    _feeds[name] = feed;
    feedStatuses.value = {...feedStatuses.value, name: feed.status};
    feed.statusNotifier.addListener(
      () => _publishFeedStatus(name, feed.status),
    );

    if (_running && !_stopping) {
      unawaited(_connectFeed(feed));
    }

    _status(
      LogMessage('feedAdded', {
        'name': name,
        'host': host,
        'port': port,
      }, 'Feed added: $name ($host:$port)'),
    );
  }

  Future<void> removeFeed(String name) async {
    final feed = _feeds.remove(name);
    if (feed != null) {
      _pendingStatuses.remove(name);
      _cancelStatusTimerIfIdle();
      await feed.disconnect();
      feed.statusNotifier.dispose();
      feedStatuses.value = Map.of(feedStatuses.value)..remove(name);
      _status(LogMessage('feedRemoved', {'name': name}, 'Feed removed: $name'));
    }
  }

  /// Updates the displayed status of a source that is not backed by a socket
  /// connection (e.g. file feeds), so its tile reuses the same dot semantics.
  void setFeedStatus(String name, FeedStatus status) {
    _publishFeedStatus(name, status);
  }

  void _publishFeedStatus(String name, FeedStatus status) {
    final previous = feedStatuses.value[name];
    if (previous == null ||
        previous.connected != status.connected ||
        previous.connecting != status.connecting ||
        previous.error != status.error) {
      // An immediate state change supersedes any coalesced counter update.
      _pendingStatuses.remove(name);
      _cancelStatusTimerIfIdle();
      feedStatuses.value = {...feedStatuses.value, name: status};
      return;
    }
    _pendingStatuses[name] = status;
    _statusUpdateTimer ??= Timer(_statusUpdateInterval, () {
      _statusUpdateTimer = null;
      if (_pendingStatuses.isEmpty) return;
      feedStatuses.value = {...feedStatuses.value, ..._pendingStatuses};
      _pendingStatuses.clear();
    });
  }

  void _cancelStatusTimerIfIdle() {
    if (_pendingStatuses.isEmpty) {
      _statusUpdateTimer?.cancel();
      _statusUpdateTimer = null;
    }
  }

  void removeFeedStatus(String name) {
    _pendingStatuses.remove(name);
    _cancelStatusTimerIfIdle();
    feedStatuses.value = Map.of(feedStatuses.value)..remove(name);
  }

  Future<void> _connectFeed(_FeedConnection feed) async {
    while (!_stopping && !feed.isDisposed) {
      try {
        await feed.connect(_handleData);
        _status(
          LogMessage('feedConnected', {
            'name': feed.name,
          }, 'Feed ${feed.name} connected.'),
        );
        await feed.closed;
        if (_stopping || feed.isDisposed) break;
        _status(
          LogMessage('feedDisconnected', {
            'name': feed.name,
          }, 'Feed ${feed.name} disconnected. Reconnecting in 5s...'),
        );
        await Future<void>.delayed(reconnectDelay);
      } catch (e) {
        if (_stopping || feed.isDisposed) break;
        _status(
          LogMessage('feedConnectFailed', {
            'name': feed.name,
            'error': '$e',
          }, 'Failed to connect feed ${feed.name}: $e. Retrying in 5s...'),
        );
        await Future<void>.delayed(reconnectDelay);
      }
    }
  }

  /// Connects [conn] and keeps it connected: when the transport drops (remote
  /// closed the connection, a write failed, the socket errored) it is rebuilt
  /// after [reconnectDelay]. The loop exits when the forwarder stops or the
  /// target is removed.
  Future<void> _connectTarget(_TargetConnection conn) async {
    var firstAttempt = true;
    while (!_stopping && !conn.isDisposed) {
      final name = conn.config.name;
      try {
        await conn.connect();
        if (_stopping || conn.isDisposed) break;
        conn.resetSendError();
        if (firstAttempt) {
          _status(
            LogMessage(
              'targetConnected',
              {
                'name': name,
                'protocol': conn.config.protocol,
                'host': conn.config.host,
                'port': conn.config.port,
              },
              'Target $name connected '
                  '(${protocolLabel(conn.config.protocol)} '
                  '${conn.config.host}:${conn.config.port}).',
            ),
          );
        } else {
          _status(
            LogMessage('sendRecovered', {
              'name': name,
            }, 'Target $name is accepting frames again.'),
          );
        }
        firstAttempt = false;
        await conn.closed;
        if (_stopping || conn.isDisposed) break;
        _status(
          LogMessage('targetDisconnected', {
            'name': name,
          }, 'Target $name disconnected. Reconnecting in 5s...'),
        );
        await Future<void>.delayed(reconnectDelay);
      } catch (e) {
        if (_stopping || conn.isDisposed) break;
        _status(
          LogMessage('targetConnectFailed', {
            'name': name,
            'error': '$e',
          }, 'Failed to connect target $name: $e'),
        );
        await Future<void>.delayed(reconnectDelay);
      }
    }
  }

  Future<void> _handleData(String feedName, String flag, String line) async {
    final sw = Stopwatch()..start();
    PerfProbe.pendingHandleData++;
    try {
      for (final frame in nmeaLines(line)) {
        final normalized = applyNmeaFormat(
          frame,
          importFormat,
          sourceId: importTagSourceId,
        );
        if (normalized.isEmpty) continue;

        final type = _hasTypeFilters
            ? _typeTracker.resolve(normalized, scope: feedName)
            : null;
        for (final t in _targets.values) {
          if (!shouldForwardToTarget(normalized, t.config, messageType: type)) {
            continue;
          }
          final out = applyNmeaFormat(
            normalized,
            t.config.sendFormat,
            sourceId: t.config.tagSourceId ?? t.config.name,
          );
          if (out.isNotEmpty) t.send(out);
        }
        try {
          onLog(normalized, flag, feedName);
        } catch (e) {
          // A faulty log sink must not tear down the socket listener or
          // stop the remaining frames of this batch from being forwarded.
          debugPrint('Forwarder log callback failed: $e');
        }
      }
    } finally {
      sw.stop();
      PerfProbe.pendingHandleData--;
      PerfProbe.recordHandleData(sw.elapsedMicroseconds);
    }
  }
}

class _UdpPeer {
  final InternetAddress address;
  final int port;
  DateTime lastSeen;

  _UdpPeer(this.address, this.port, this.lastSeen);

  String get label => '${address.address}:$port';
}

class _TargetConnection {
  final TargetConfig config;
  final LogCallback onLog;
  final StatusCallback onStatus;

  RawDatagramSocket? _udp;
  Socket? _tcp;
  ServerSocket? _server;
  StreamSubscription<RawSocketEvent>? _udpSubscription;
  StreamSubscription<Uint8List>? _tcpSubscription;
  final List<Socket> _clients = [];
  late final TargetSendQueue _sendQueue;

  /// Peers that talked to a [ForwardProtocol.udpServer] target. A datagram TCP
  /// client is unknown in advance, so the first datagram we receive from an
  /// address registers it as a destination for the frames we forward.
  final Map<String, _UdpPeer> _udpPeers = {};
  Timer? _peerPurge;

  /// Resolved UDP destination, kept for the life of the connection so frames
  /// never trigger a DNS lookup (which would throw per frame on a bad host).
  InternetAddress? _udpTarget;
  final Completer<void> _closedCompleter = Completer<void>();
  bool _disposed = false;
  bool _sendErrorReported = false;

  Future<void> get closed => _closedCompleter.future;
  bool get isDisposed => _disposed;

  _TargetConnection(this.config, this.onLog, this.onStatus) {
    _sendQueue = TargetSendQueue(writer: _write);
  }

  Future<void> connect() async {
    _cleanupSockets();
    switch (config.protocol) {
      case ForwardProtocol.udpServer:
        _udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          config.port,
          // Exclusive bind: a port already taken must fail loudly instead of
          // silently sharing the socket with another listener.
          reuseAddress: false,
        );
        if (_abandon()) return;
        _udpSubscription = _udp!.listen(
          _onUdpEvent,
          onError: (Object _) => _completeClosed(),
        );
        _peerPurge = Timer.periodic(
          const Duration(seconds: 30),
          (_) => _purgePeers(),
        );
        onStatus(
          LogMessage('udpListening', {
            'name': config.name,
            'port': config.port,
          }, 'Target ${config.name}: UDP listening on port ${config.port}'),
        );
      case ForwardProtocol.udpClient:
        _udpTarget = await _resolveUdpTarget();
        if (_abandon()) return;
        _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        if (_abandon()) return;
        _udpSubscription = _udp!.listen(
          (_) {},
          onError: (Object _) => _completeClosed(),
        );
      case ForwardProtocol.tcpClient:
        _tcp = await Socket.connect(config.host, config.port);
        if (_abandon()) return;
        _tcpSubscription = _tcp!.listen(
          (_) {},
          onDone: _onTcpClosed,
          onError: (Object _) => _onTcpClosed(),
        );
      case ForwardProtocol.tcpServer:
        _server = await ServerSocket.bind(InternetAddress.anyIPv4, config.port);
        if (_abandon()) return;
        onStatus(
          LogMessage(
            'tcpListening',
            {'name': config.name, 'port': config.port},
            'Target ${config.name}: TCP server listening on port '
                '${config.port}',
          ),
        );
        _server!.listen((client) {
          _clients.add(client);
          // A write to a peer that just vanished completes `done` with a
          // Broken pipe error; without a listener that becomes an unhandled
          // zone error even though the read stream already has an onError.
          client.done.then((_) {}, onError: (Object _) {});
          onStatus(
            LogMessage(
              'tcpClientConnected',
              {
                'name': config.name,
                'address': client.remoteAddress.address,
                'port': client.remotePort,
              },
              'Target ${config.name}: client connected '
                  '${client.remoteAddress.address}:${client.remotePort}',
            ),
          );
          client.listen(
            (_) {},
            onDone: () {
              _clients.remove(client);
              onStatus(
                LogMessage('tcpClientDisconnected', {
                  'name': config.name,
                }, 'Target ${config.name}: client disconnected'),
              );
            },
            onError: (Object e) {
              _clients.remove(client);
              onStatus(
                LogMessage('tcpClientError', {
                  'name': config.name,
                  'error': '$e',
                }, 'Target ${config.name}: client error $e'),
              );
            },
          );
        });
    }
  }

  /// Resolves the UDP destination once at connect time. Literals are used as
  /// is; hostnames are looked up with a preference for IPv4, because a
  /// loopback server is usually bound to 127.0.0.1 while `lookup` may return
  /// ::1 first.
  Future<InternetAddress> _resolveUdpTarget() async {
    final literal = InternetAddress.tryParse(config.host);
    if (literal != null) return literal;
    final addresses = await InternetAddress.lookup(config.host);
    if (addresses.isEmpty) {
      throw SocketException('No address found for host ${config.host}');
    }
    for (final address in addresses) {
      if (address.type == InternetAddressType.IPv4) return address;
    }
    return addresses.first;
  }

  /// [disconnect] won the race with a pending [connect]: drop the transport
  /// we just created so no socket outlives the connection.
  bool _abandon() {
    if (!_disposed) return false;
    _cleanupSockets();
    return true;
  }

  void _onTcpClosed() {
    final tcp = _tcp;
    _tcp = null;
    tcp?.destroy();
    _completeClosed();
  }

  void _completeClosed() {
    if (!_closedCompleter.isCompleted) {
      _closedCompleter.complete();
    }
  }

  void _cleanupSockets() {
    _peerPurge?.cancel();
    _peerPurge = null;
    _udpSubscription?.cancel();
    _udpSubscription = null;
    _udp?.close();
    _udp = null;
    _tcpSubscription?.cancel();
    _tcpSubscription = null;
    _tcp?.destroy();
    _tcp = null;
    _server?.close();
    _server = null;
    _udpTarget = null;
  }

  /// Registers or refreshes the peer that just sent us a datagram.
  void _onUdpEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _udp?.receive();
    if (datagram == null) return;
    final now = DateTime.now();
    final key = '${datagram.address.address}:${datagram.port}';
    final known = _udpPeers[key];
    if (known != null) {
      known.lastSeen = now;
      return;
    }
    if (_udpPeers.length >= kMaxUdpPeers) {
      final oldest = _udpPeers.values.reduce(
        (a, b) => a.lastSeen.isBefore(b.lastSeen) ? a : b,
      );
      _udpPeers.remove(oldest.label);
    }
    final peer = _UdpPeer(datagram.address, datagram.port, now);
    _udpPeers[key] = peer;
    onStatus(
      LogMessage('udpPeerAdded', {
        'name': config.name,
        'address': peer.address.address,
        'port': peer.port,
      }, 'Target ${config.name}: UDP peer ${peer.label} registered'),
    );
  }

  void _purgePeers() {
    final limit = DateTime.now().subtract(kUdpPeerTimeout);
    for (final peer in List<_UdpPeer>.of(_udpPeers.values)) {
      if (peer.lastSeen.isBefore(limit)) _dropPeer(peer);
    }
  }

  void _dropPeer(_UdpPeer peer) {
    if (_udpPeers.remove(peer.label) == null) return;
    onStatus(
      LogMessage('udpPeerRemoved', {
        'name': config.name,
        'address': peer.address.address,
        'port': peer.port,
      }, 'Target ${config.name}: UDP peer ${peer.label} dropped'),
    );
  }

  void send(String line) {
    _sendQueue.enqueue(line);
  }

  /// Writes one frame to a TCP socket. `flush()` is intentionally not called
  /// here: while a flush is pending, Dart binds the sink and any further
  /// `write()` throws `StreamSink is bound to a stream`, dropping frames
  /// during bursts. The socket event loop sends buffered writes on its own.
  void _writeTcpLine(Socket socket, String line) {
    socket.write('$line\n');
  }

  Future<void> _write(String line) async {
    try {
      switch (config.protocol) {
        case ForwardProtocol.udpServer:
          final limit = DateTime.now().subtract(kUdpPeerTimeout);
          for (final peer in List<_UdpPeer>.of(_udpPeers.values)) {
            if (peer.lastSeen.isBefore(limit)) {
              _dropPeer(peer);
              continue;
            }
            _udp?.send(line.codeUnits, peer.address, peer.port);
          }
        case ForwardProtocol.udpClient:
          // The address was resolved at connect time; a missing target means
          // the connection is down and the reconnect loop already reported it.
          final udp = _udp;
          final target = _udpTarget;
          if (udp != null && target != null) {
            udp.send(line.codeUnits, target, config.port);
          }
        case ForwardProtocol.tcpClient:
          // Never block the pipeline on a slow downstream; the socket event
          // loop buffers writes (see [_writeTcpLine]).
          final tcp = _tcp;
          if (tcp != null) _writeTcpLine(tcp, line);
        case ForwardProtocol.tcpServer:
          for (final client in List<Socket>.of(_clients)) {
            _writeTcpLine(client, line);
          }
      }
    } catch (e) {
      _reportSendError(e);
    }
  }

  /// Logs a send failure at most once per outage; [resetSendError] re-arms it
  /// on the next successful connection so a dead target does not flood the log.
  void _reportSendError(Object error) {
    if (_disposed || _sendErrorReported) return;
    _sendErrorReported = true;
    onStatus(
      LogMessage('sendError', {
        'name': config.name,
        'error': '$error',
      }, 'Target ${config.name} send error: $error'),
    );
  }

  void resetSendError() {
    _sendErrorReported = false;
  }

  Future<void> disconnect() async {
    if (_disposed) return;
    _disposed = true;
    _cleanupSockets();
    // Clear before destroying: destroy() fires each client's onDone
    // synchronously and the handler removes from _clients, which would throw
    // a concurrent modification if we iterated the list itself.
    final clients = List<Socket>.of(_clients);
    _clients.clear();
    _udpPeers.clear();
    for (final client in clients) {
      client.destroy();
    }
    _completeClosed();
  }
}

class _FeedConnection {
  final String name;
  final String flag;
  final String host;
  final int port;
  final String? header;

  final StringBuffer _buffer = StringBuffer();
  final ValueNotifier<FeedStatus> statusNotifier = ValueNotifier(
    const FeedStatus(connecting: true),
  );
  Completer<void> _closedCompleter = Completer<void>();
  Socket? _socket;
  StreamSubscription<List<int>>? _subscription;
  Timer? _watchdog;
  DateTime? _connectedAt;
  bool _disposed = false;
  final Duration watchdogInterval;
  final Duration silentTimeout;

  /// Hard cap for a partial line held between two TCP chunks. A peer that
  /// never sends a newline must not grow the buffer without bound.
  static const int _maxBufferedChars = 64 * 1024;

  FeedStatus get status => statusNotifier.value;
  Future<void> get closed => _closedCompleter.future;
  bool get isDisposed => _disposed;

  _FeedConnection(
    this.name,
    this.flag,
    this.host,
    this.port,
    this.header, {
    this.watchdogInterval = const Duration(seconds: 15),
    this.silentTimeout = const Duration(seconds: 45),
  });

  Future<void> connect(DataCallback onData) async {
    _closedCompleter = Completer<void>();
    _setStatus(const FeedStatus(connecting: true));
    try {
      _socket = await Socket.connect(host, port);
      if (_disposed) {
        _socket?.destroy();
        _socket = null;
        _completeClosed();
        return;
      }
      if (header != null) {
        _socket!.write(header!);
      }
      // Enable TCP keepalive to detect dead connections quickly after sleep
      try {
        _socket!.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}
      try {
        // SO_KEEPALIVE
        _socket!.setRawOption(
          RawSocketOption.fromBool(RawSocketOption.levelSocket, 0x0008, true),
        );
        if (Platform.isWindows) {
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 3, 30),
          ); // TCP_KEEPIDLE
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 17, 10),
          ); // TCP_KEEPINTVL
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 10, 3),
          ); // TCP_KEEPCNT (Winsock)
        } else {
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 4, 30),
          ); // TCP_KEEPIDLE
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 5, 10),
          ); // TCP_KEEPINTVL
          _socket!.setRawOption(
            RawSocketOption.fromInt(6, 6, 3),
          ); // TCP_KEEPCNT
        }
      } catch (_) {}

      _setStatus(const FeedStatus(connected: true));
      _connectedAt = DateTime.now();

      // Watchdog: force reconnect if no data for [silentTimeout]
      _watchdog?.cancel();
      _watchdog = Timer.periodic(watchdogInterval, (_) {
        if (_disposed) return;
        final last = statusNotifier.value.lastMessageAt ?? _connectedAt;
        if (last != null &&
            statusNotifier.value.connected &&
            DateTime.now().difference(last) > silentTimeout) {
          debugPrint(
            '[FEED] $name: silent for ${DateTime.now().difference(last).inSeconds}s, forcing reconnect',
          );
          try {
            _socket?.destroy();
          } catch (_) {}
        }
      });

      _subscription = _socket!.listen(
        (data) {
          if (PerfProbe.pendingHandleData > 100) {
            PerfProbe.recordBacklog();
          }
          _buffer.write(String.fromCharCodes(data));
          final lines = _buffer.toString().split('\n');
          final lineCount = lines.length - 1;
          PerfProbe.recordChunk(data.length, lineCount);
          _buffer.clear();
          final tail = lines.removeLast();
          if (tail.length <= _maxBufferedChars) {
            _buffer.write(tail);
          } else {
            debugPrint(
              '[FEED] $name: dropping oversized partial line '
              '(${tail.length} chars)',
            );
          }
          for (final line in lines) {
            final trimmed = line.trim();
            if (trimmed.isEmpty) continue;
            onData(name, flag, trimmed);
            if (trimmed.contains('!')) {
              _setStatus(
                status.copyWith(
                  connected: true,
                  messageCount: status.messageCount + 1,
                  lastMessageAt: DateTime.now(),
                ),
              );
            }
          }
        },
        onError: (Object e) {
          if (_disposed) return;
          _setStatus(status.copyWith(connected: false, error: '$e'));
          _completeClosed();
        },
        onDone: () {
          if (_disposed) return;
          _setStatus(
            status.copyWith(connected: false, error: 'Feed disconnected'),
          );
          _completeClosed();
        },
      );
    } catch (e) {
      _setStatus(status.copyWith(connecting: false, error: '$e'));
      _completeClosed();
      rethrow;
    }
  }

  void _setStatus(FeedStatus next) {
    final prev = statusNotifier.value;
    statusNotifier.value = next;
    if (prev.connected != next.connected || prev.error != next.error) {
      debugPrint(
        '[FEED] $name: connected=${next.connected} error=${next.error} msgs=${next.messageCount}',
      );
    }
  }

  void _completeClosed() {
    _watchdog?.cancel();
    _watchdog = null;
    if (!_closedCompleter.isCompleted) {
      _closedCompleter.complete();
    }
  }

  Future<void> disconnect() async {
    _disposed = true;
    _watchdog?.cancel();
    _watchdog = null;
    await _subscription?.cancel();
    _socket?.destroy();
    _socket = null;
    _subscription = null;
    _buffer.clear();
    _connectedAt = null;
    _completeClosed();
  }
}
