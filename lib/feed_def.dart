enum FeedType { network, file, serial, rtlsdr }

class FeedDef {
  final String key;
  final String displayName;
  final FeedType type;

  /// Network source details.
  final String host;
  final int port;
  final String? header;

  /// File source details.
  final String? path;
  final int intervalMs;
  final bool loop;

  /// When true, a file feed is replayed following the timestamps recorded in
  /// the file (NMEA 4.0 tag-block `t:` or a leading timestamp prefix) instead
  /// of a fixed [intervalMs].
  final bool useTimestamps;

  /// Speed factor applied to the recorded deltas (1 = real time).
  final int speed;

  /// Serial source details.
  final String? serialPort;
  final int baudRate;

  /// RTL-SDR source details.
  final int deviceIndex;
  final int? gainDb;
  final int sampleRate;
  final bool useChannel1;
  final bool useChannel2;

  final String? tooltip;
  final bool builtIn;

  const FeedDef({
    required this.key,
    required this.displayName,
    this.type = FeedType.network,
    this.host = '',
    this.port = 0,
    this.header,
    this.path,
    this.intervalMs = 1000,
    this.loop = true,
    this.useTimestamps = false,
    this.speed = 1,
    this.serialPort,
    this.baudRate = 38400,
    this.deviceIndex = 0,
    this.gainDb,
    this.sampleRate = 1024000,
    this.useChannel1 = true,
    this.useChannel2 = true,
    this.tooltip,
    this.builtIn = false,
  });

  Map<String, dynamic> toJson() => {
    'key': key,
    'displayName': displayName,
    'type': type.name,
    'host': host,
    'port': port,
    'header': header,
    'path': path,
    'intervalMs': intervalMs,
    'loop': loop,
    'useTimestamps': useTimestamps,
    'speed': speed,
    'serialPort': serialPort,
    'baudRate': baudRate,
    'deviceIndex': deviceIndex,
    'gainDb': gainDb,
    'sampleRate': sampleRate,
    'useChannel1': useChannel1,
    'useChannel2': useChannel2,
    'tooltip': tooltip,
  };

  /// Legacy JSON without a "type" field is treated as a network feed so
  /// previously saved custom feeds keep working. Out-of-range numeric fields
  /// are sanitized to their defaults so a corrupted preference cannot break
  /// replays or hardware opening.
  factory FeedDef.fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final displayName = json['displayName'];
    if (key is! String || displayName is! String) {
      throw const FormatException('Invalid feed definition.');
    }
    String? optionalString(String field) {
      final value = json[field];
      return value is String ? value : null;
    }

    int parsePositiveInt(String field, int fallback, {int min = 1}) {
      final value = json[field];
      if (value is int && value >= min) return value;
      return fallback;
    }

    final rawPort = json['port'];
    final port = rawPort is int && rawPort >= 0 && rawPort <= 65535
        ? rawPort
        : 0;
    final rawGain = json['gainDb'];
    return FeedDef(
      key: key,
      displayName: displayName,
      type: FeedType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => FeedType.network,
      ),
      host: optionalString('host') ?? '',
      port: port,
      header: optionalString('header'),
      path: optionalString('path'),
      intervalMs: parsePositiveInt('intervalMs', 1000),
      loop: json['loop'] is bool ? json['loop'] as bool : true,
      useTimestamps: json['useTimestamps'] is bool
          ? json['useTimestamps'] as bool
          : false,
      speed: parsePositiveInt('speed', 1),
      serialPort: optionalString('serialPort'),
      baudRate: parsePositiveInt('baudRate', 38400),
      deviceIndex: parsePositiveInt('deviceIndex', 0, min: 0),
      gainDb: rawGain is int ? rawGain : null,
      sampleRate: parsePositiveInt('sampleRate', 1024000),
      useChannel1: json['useChannel1'] is bool
          ? json['useChannel1'] as bool
          : true,
      useChannel2: json['useChannel2'] is bool
          ? json['useChannel2'] as bool
          : true,
      tooltip: optionalString('tooltip'),
    );
  }
}

const List<FeedDef> kFeedDefs = [
  FeedDef(
    key: 'Kikistream.io',
    displayName: 'Kikistream.io',
    host: 'kikimanjaro.hd.free.fr',
    port: 20000,
    builtIn: true,
    tooltip:
        'Kikistream.io is based on a public AIS feed (aisstream.io),\n'
        'each message is transformed to a standard NMEA0183 AIS sentence\n'
        '(messages could be wrong or malformed)',
  ),
  FeedDef(
    key: 'NO',
    displayName: 'Norwegian Coastal Feed (Kystverket)',
    host: '153.44.253.27',
    port: 5631,
    builtIn: true,
    tooltip:
        'Kystverket open coastal AIS stream, fed by terrestrial\n'
        'receivers along the Norwegian coast.\n'
        'Unreachable upstream since 9 September 2026 — the entry is kept so\n'
        'the feed works again as soon as the operator restores it.',
  ),
  // Same host as the coastal feed, but this port carries the satellite
  // downlink: bursts of frames while a satellite is over its ground
  // stations, then silence until the next pass. The tag block names the
  // receiving satellite (\s:NorSat_3) and carries its reception time.
  FeedDef(
    key: 'NO-SAT',
    displayName: 'Norwegian Satellite Feed (NorSat)',
    host: '153.44.253.27',
    port: 5632,
    builtIn: true,
    tooltip:
        'Kystverket satellite AIS: 7 sun-synchronous satellites\n'
        '(NorSat 1-4, AIS-Sat 1/2/4) downlinking the same stream.\n'
        'The tag block gives the receiving satellite (\\s:NorSat_3) and\n'
        'its reception time (\\c:), so the same vessel is seen by\n'
        'different satellites over time.\n'
        'Expect silence between passes, and note that some satellites\n'
        'store frames on board and dump them hours later.\n'
        'Only one connection per IP address is accepted.',
  ),
  FeedDef(
    key: 'GPSD1',
    displayName: 'Sinagot 2947 (GPSD1)',
    host: '5.39.78.33',
    port: 2947,
    header: '?WATCH={"enable":true,"raw":1}',
    builtIn: true,
  ),
  FeedDef(
    key: 'GPSD2',
    displayName: 'Sinagot 2948 (GPSD2)',
    host: '5.39.78.33',
    port: 2948,
    header: '?WATCH={"enable":true,"raw":1}',
    builtIn: true,
  ),
  FeedDef(
    key: 'Sinagot 5121 (simulated)',
    displayName: 'Sinagot 5121 (simulated)',
    host: '5.39.78.33',
    port: 5121,
    builtIn: true,
  ),
  FeedDef(
    key: 'US',
    displayName: 'US East Coast Feed (simulated)',
    host: 'ssia-ais.erau.edu',
    port: 4000,
    builtIn: true,
  ),
];
