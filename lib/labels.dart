import 'ais/ais_decoder.dart' show NmeaFormat;
import 'forwarder_service.dart' show ForwardProtocol, LogMessage;

import 'l10n/generated/app_localizations.dart';

/// Localized name of an AIS message type (ITU-R M.1371, types 1-27).
String messageTypeLabel(int type, AppLocalizations l10n) {
  final label = switch (type) {
    1 => l10n.msgType1,
    2 => l10n.msgType2,
    3 => l10n.msgType3,
    4 => l10n.msgType4,
    5 => l10n.msgType5,
    6 => l10n.msgType6,
    7 => l10n.msgType7,
    8 => l10n.msgType8,
    9 => l10n.msgType9,
    10 => l10n.msgType10,
    11 => l10n.msgType11,
    12 => l10n.msgType12,
    13 => l10n.msgType13,
    14 => l10n.msgType14,
    15 => l10n.msgType15,
    16 => l10n.msgType16,
    17 => l10n.msgType17,
    18 => l10n.msgType18,
    19 => l10n.msgType19,
    20 => l10n.msgType20,
    21 => l10n.msgType21,
    22 => l10n.msgType22,
    23 => l10n.msgType23,
    24 => l10n.msgType24,
    25 => l10n.msgType25,
    26 => l10n.msgType26,
    27 => l10n.msgType27,
    _ => null,
  };
  return label ?? l10n.statsTypeFallback(type);
}

/// Localized label of a forward protocol (UDP/TCP client/server).
String protocolLabelLocalized(ForwardProtocol p, AppLocalizations l10n) =>
    switch (p) {
      ForwardProtocol.udpServer => l10n.protocolUdpServer,
      ForwardProtocol.udpClient => l10n.protocolUdpClient,
      ForwardProtocol.tcpClient => l10n.protocolTcpClient,
      ForwardProtocol.tcpServer => l10n.protocolTcpServer,
    };

/// Localized label of an NMEA import/export format.
String nmeaFormatLabelLocalized(NmeaFormat f, AppLocalizations l10n) =>
    switch (f) {
      NmeaFormat.passthrough => l10n.formatPassthrough,
      NmeaFormat.strip => l10n.formatStrip,
      NmeaFormat.tag => l10n.formatTag,
    };

String _s(Object? v) => v is String ? v : '$v';

/// Localizes a structured [LogMessage] emitted by the forwarder. Unknown keys
/// fall back to the message's English text.
String logMessageText(AppLocalizations l10n, LogMessage m) => switch (m.key) {
  // gen-l10n declares the positional parameters in alphabetical order of
  // the placeholders, so the args must be passed in that order.
  'targetConnected' => l10n.logTargetConnected(
    _s(m.args['host']),
    _s(m.args['name']),
    _s(m.args['port']),
    protocolLabelLocalized(m.args['protocol']! as ForwardProtocol, l10n),
  ),
  'targetConnectFailed' => l10n.logTargetConnectFailed(
    _s(m.args['error']),
    _s(m.args['name']),
  ),
  'targetDisconnected' => l10n.logTargetDisconnected(_s(m.args['name'])),
  'stopping' => l10n.logStopping,
  'stopped' => l10n.logStopped,
  'feedAdded' => l10n.logFeedAdded(
    _s(m.args['host']),
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'feedRemoved' => l10n.logFeedRemoved(_s(m.args['name'])),
  'feedConnected' => l10n.logFeedConnected(_s(m.args['name'])),
  'feedDisconnected' => l10n.logFeedDisconnected(_s(m.args['name'])),
  'feedConnectFailed' => l10n.logFeedConnectFailed(
    _s(m.args['error']),
    _s(m.args['name']),
  ),
  'tcpListening' => l10n.logTcpListening(
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'tcpClientConnected' => l10n.logTcpClientConnected(
    _s(m.args['address']),
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'tcpClientDisconnected' => l10n.logTcpClientDisconnected(_s(m.args['name'])),
  'tcpClientError' => l10n.logTcpClientError(
    _s(m.args['error']),
    _s(m.args['name']),
  ),
  'udpListening' => l10n.logUdpListening(
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'udpPeerAdded' => l10n.logUdpPeerAdded(
    _s(m.args['address']),
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'udpPeerRemoved' => l10n.logUdpPeerRemoved(
    _s(m.args['address']),
    _s(m.args['name']),
    _s(m.args['port']),
  ),
  'sendError' => l10n.logSendError(_s(m.args['error']), _s(m.args['name'])),
  'sendRecovered' => l10n.logSendRecovered(_s(m.args['name'])),
  'rtlSdrOpening' => l10n.logRtlSdrOpening(_s(m.args['device'])),
  'rtlSdrConnected' => l10n.logRtlSdrConnected(
    _s(m.args['channels']),
    _s(m.args['device']),
    _s(m.args['freq']),
    _s(m.args['gain']),
    _s(m.args['rate']),
  ),
  'rtlSdrError' => l10n.logRtlSdrError(
    _s(m.args['device']),
    _s(m.args['error']),
  ),
  'rtlSdrStreamClosed' => l10n.logRtlSdrStreamClosed(_s(m.args['device'])),
  'rtlSdrDisconnected' => l10n.logRtlSdrDisconnected(_s(m.args['device'])),
  _ => m.fallback,
};
