import '../ais/ais_decoder.dart';
import '../ais_message_details.dart';
import '../l10n/generated/app_localizations.dart';

enum QuickDecodeStatus { empty, decoded, invalidChecksum, parseError, fragment }

class QuickDecodeResult {
  final QuickDecodeStatus status;
  final List<MessageField> fields;

  const QuickDecodeResult(this.status, [this.fields = const []]);

  bool get isDecoded => status == QuickDecodeStatus.decoded;
}

QuickDecodeResult quickDecodeNmea(
  String input,
  AppLocalizations l10n, {
  bool validateChecksum = true,
}) {
  final line = input
      .split('\n')
      .map((part) => part.trim())
      .firstWhere((part) => part.isNotEmpty, orElse: () => '');
  if (line.isEmpty) return const QuickDecodeResult(QuickDecodeStatus.empty);

  final decoder = AisNmeaDecoder(validateChecksum: validateChecksum);
  final invalidBefore = decoder.invalidChecksums;
  final errorsBefore = decoder.parseErrors;
  final message = decoder.decode(line);
  if (message != null) {
    return QuickDecodeResult(
      QuickDecodeStatus.decoded,
      describeMessage(message, l10n),
    );
  }
  if (decoder.invalidChecksums > invalidBefore) {
    return const QuickDecodeResult(QuickDecodeStatus.invalidChecksum);
  }
  if (decoder.parseErrors > errorsBefore) {
    return const QuickDecodeResult(QuickDecodeStatus.parseError);
  }
  return const QuickDecodeResult(QuickDecodeStatus.fragment);
}
