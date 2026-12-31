import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/l10n/generated/app_localizations_en.dart';
import 'package:kik_ais/mini/quick_decode.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('decodes a complete AIS sentence into labelled fields', () {
    final result = quickDecodeNmea(
      '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*10',
      l10n,
    );
    expect(result.status, QuickDecodeStatus.decoded);
    expect(
      result.fields.any((f) => f.$1 == 'MMSI' && f.$2.length >= 9),
      isTrue,
    );
  });

  test('rejects a broken checksum', () {
    final result = quickDecodeNmea(
      '!AIVDM,1,1,,A,15Muq?0P00PD;88MD5MTDww@2D0l,0*00',
      l10n,
    );
    expect(result.status, QuickDecodeStatus.invalidChecksum);
  });

  test('does not pretend a lone multipart fragment is decoded', () {
    final result = quickDecodeNmea(
      '!AIVDM,2,1,1,A,55?MbV02;H;s<HtKR20EHE:0@T4@Dn2222222216L961O5Gf0NSQEp6ClRp8,0*1C',
      l10n,
    );
    expect(result.status, QuickDecodeStatus.fragment);
  });

  test('garbage is reported as a parse error, not a fragment', () {
    final result = quickDecodeNmea('hello world', l10n);
    expect(result.status, QuickDecodeStatus.parseError);
  });

  test('blank input stays empty', () {
    expect(quickDecodeNmea('   ', l10n).status, QuickDecodeStatus.empty);
  });
}
