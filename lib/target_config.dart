import 'ais/ais_decoder.dart' show NmeaFormat;
import 'forwarder_service.dart';

/// A send destination: incoming AIS frames are forwarded to every enabled
/// target, each with its own transport.
class TargetConfig {
  final String id;
  final String name;
  final ForwardProtocol protocol;
  final String host;
  final int port;
  final bool enabled;

  /// How frames are formatted before being sent to this target.
  final NmeaFormat sendFormat;

  /// Source id used when [sendFormat] is [NmeaFormat.tag].
  final String? tagSourceId;

  /// When non-empty, only these AIS message types (1-27) are forwarded to
  /// this destination. Empty means every type is allowed.
  final Set<int> allowedTypes;

  const TargetConfig({
    required this.id,
    required this.name,
    required this.protocol,
    required this.host,
    required this.port,
    this.enabled = true,
    this.sendFormat = NmeaFormat.passthrough,
    this.tagSourceId,
    this.allowedTypes = const {},
  });

  TargetConfig copyWith({
    String? name,
    ForwardProtocol? protocol,
    String? host,
    int? port,
    bool? enabled,
    NmeaFormat? sendFormat,
    String? tagSourceId,
    Set<int>? allowedTypes,
  }) => TargetConfig(
    id: id,
    name: name ?? this.name,
    protocol: protocol ?? this.protocol,
    host: host ?? this.host,
    port: port ?? this.port,
    enabled: enabled ?? this.enabled,
    sendFormat: sendFormat ?? this.sendFormat,
    tagSourceId: tagSourceId ?? this.tagSourceId,
    allowedTypes: allowedTypes ?? this.allowedTypes,
  );

  /// True when [other] points at the same transport endpoint. The name and id
  /// are cosmetic: renaming a target must not tear down its connection.
  bool configEquals(TargetConfig other) =>
      protocol == other.protocol &&
      host == other.host &&
      port == other.port &&
      enabled == other.enabled &&
      sendFormat == other.sendFormat &&
      tagSourceId == other.tagSourceId &&
      allowedTypes.length == other.allowedTypes.length &&
      allowedTypes.containsAll(other.allowedTypes);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'protocol': protocol.name,
    'host': host,
    'port': port,
    'enabled': enabled,
    'sendFormat': sendFormat.name,
    'tagSourceId': tagSourceId,
    'allowedTypes': allowedTypes.toList()..sort(),
  };

  factory TargetConfig.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final host = json['host'];
    final port = json['port'];
    if (id is! String || name is! String || host is! String) {
      throw const FormatException('Invalid target fields.');
    }
    if (port is! int || port < 1 || port > 65535) {
      throw FormatException('Invalid target port: $port');
    }
    final enabled = json['enabled'];
    if (enabled != null && enabled is! bool) {
      throw const FormatException('Invalid target enabled flag.');
    }
    final tagSourceId = json['tagSourceId'];
    if (tagSourceId != null && tagSourceId is! String) {
      throw const FormatException('Invalid target tag source id.');
    }
    final rawTypes = json['allowedTypes'];
    if (rawTypes != null && rawTypes is! List) {
      throw const FormatException('Invalid allowedTypes list.');
    }
    final allowedTypes =
        (rawTypes as List?)
            ?.whereType<int>()
            .where((type) => type >= 1 && type <= 27)
            .toSet() ??
        const <int>{};
    return TargetConfig(
      id: id,
      name: name,
      // An unknown or missing protocol must never silently turn the app into
      // a listening server; fall back to outbound UDP like the legacy loader.
      protocol: ForwardProtocol.values.firstWhere(
        (p) => p.name == json['protocol'],
        orElse: () => ForwardProtocol.udpClient,
      ),
      host: host,
      port: port,
      enabled: enabled as bool? ?? true,
      sendFormat: NmeaFormat.values.firstWhere(
        (f) => f.name == json['sendFormat'],
        orElse: () => NmeaFormat.passthrough,
      ),
      tagSourceId: tagSourceId as String?,
      allowedTypes: allowedTypes,
    );
  }

  static String newId() => 't${DateTime.now().microsecondsSinceEpoch}';
}

String protocolLabel(ForwardProtocol p) => switch (p) {
  ForwardProtocol.udpServer => 'UDP listen (server)',
  ForwardProtocol.udpClient => 'UDP send (client)',
  ForwardProtocol.tcpClient => 'TCP send (client)',
  ForwardProtocol.tcpServer => 'TCP listen (server)',
};
