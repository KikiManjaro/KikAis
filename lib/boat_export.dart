import 'dart:convert';

import 'boat.dart';
import 'mid_countries.dart';

const List<String> kBoatCsvColumns = [
  'mmsi',
  'name',
  'kind',
  'latitude',
  'longitude',
  'sog',
  'cog',
  'heading',
  'navigation_status',
  'vessel_type',
  'vessel_type_int',
  'call_sign',
  'imo',
  'destination',
  'draught',
  'eta',
  'last_update',
  'country',
];

String? _eta(Boat b) {
  final month = b.etaMonth;
  final day = b.etaDay;
  if (month == null || day == null) return null;
  final date =
      '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
  final hour = b.etaHour;
  final minute = b.etaMinute;
  if (hour == null || minute == null) return date;
  return '$date ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

Map<String, Object?> _boatToMap(Boat b) => {
  'mmsi': b.mmsi,
  'name': b.name,
  'kind': b.kind.name,
  'latitude': b.lat,
  'longitude': b.lon,
  'sog': b.sog,
  'cog': b.cog,
  'heading': b.heading,
  'navigation_status': b.navigationStatus,
  'vessel_type': b.vesselType,
  'vessel_type_int': b.vesselTypeInt,
  'call_sign': b.callSign,
  'imo': b.imoNumber,
  'destination': b.destination,
  'draught': b.draught,
  'eta': _eta(b),
  'last_update': b.lastUpdate?.toUtc().toIso8601String(),
  'country': midCountryOf(b.mmsi),
};

String _csvCell(Object? value) {
  if (value == null) return '';
  if (value is double) {
    if (!value.isFinite) return '';
    return value.toString();
  }
  final text = value.toString();
  if (text.contains(',') ||
      text.contains('"') ||
      text.contains('\n') ||
      text.contains('\r')) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

/// Serializes [boats] to RFC 4180 CSV with a UTF-8 BOM for spreadsheet apps.
String vesselsToCsv(List<Boat> boats) {
  final buffer = StringBuffer('\uFEFF');
  buffer.write(kBoatCsvColumns.join(','));
  buffer.write('\r\n');
  for (final boat in boats) {
    final row = _boatToMap(boat);
    buffer.write(kBoatCsvColumns.map((c) => _csvCell(row[c])).join(','));
    buffer.write('\r\n');
  }
  return buffer.toString();
}

/// Serializes [boats] to a pretty-printed JSON array.
String vesselsToJson(List<Boat> boats) {
  return const JsonEncoder.withIndent(
    '  ',
  ).convert(boats.map(_boatToMap).toList());
}
