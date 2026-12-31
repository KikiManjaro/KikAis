import 'package:material_ui/material_ui.dart';

import 'l10n/generated/app_localizations.dart';
import 'themes.dart';

/// Typed access to the current [AppLocalizations] instance for a [BuildContext].
///
/// Usage: `context.l10n.someKey` (or `context.l10n.message(arg)`).
extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// The ISO 639-1 codes of the languages this application supports.
const List<String> kSupportedLocaleCodes = [
  'en',
  'fr',
  'es',
  'de',
  'pt',
  'it',
  'nl',
  'zh',
  'ja',
  'ru',
];

/// Maps a raw locale (from the operating system, e.g. `pt_BR`) to the nearest
/// supported language code, falling back to English.
String resolveSystemLocaleCode(Locale locale) {
  final code = locale.languageCode.toLowerCase();
  return kSupportedLocaleCodes.contains(code) ? code : 'en';
}

String languageDisplayName(AppLocalizations l10n, String code) {
  return switch (code) {
    'en' => l10n.languageEn,
    'fr' => l10n.languageFr,
    'es' => l10n.languageEs,
    'de' => l10n.languageDe,
    'pt' => l10n.languagePt,
    'it' => l10n.languageIt,
    'nl' => l10n.languageNl,
    'zh' => l10n.languageZh,
    'ja' => l10n.languageJa,
    'ru' => l10n.languageRu,
    _ => code,
  };
}

String themeDisplayName(AppLocalizations l10n, AppTheme theme) {
  return switch (theme) {
    AppTheme.dark => l10n.themeDark,
    AppTheme.light => l10n.themeLight,
    AppTheme.highContrast => l10n.themeHighContrast,
  };
}
