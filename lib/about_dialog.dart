import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'changelog.dart';
import 'changelog_dialog.dart';
import 'l10n_ext.dart';
import 'widgets.dart';

bool _appLicenseRegistered = false;

void _registerAppLicense() {
  if (_appLicenseRegistered) return;
  _appLicenseRegistered = true;
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('LICENSE');
    yield LicenseEntryWithLineBreaks(['KikAis'], text);
  });
}

/// Opens the "About KikAis" dialog: version, full changelog, licenses,
/// third-party notices and credits.
Future<void> showAboutKikAisDialog(
  BuildContext context, {
  required String version,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AboutKikAisDialog(version: version),
  );
}

class AboutKikAisDialog extends StatelessWidget {
  final String version;

  const AboutKikAisDialog({super.key, required this.version});

  Future<void> _openChangelog(BuildContext context) async {
    final entries = await ChangelogData.entries;
    if (!context.mounted) return;
    await showChangelogDialog(
      context,
      entries: entries,
      title: context.l10n.changelogAllTitle,
      subtitle: 'KikAis v${baseVersion(version)}',
    );
  }

  void _openLicenses(BuildContext context) {
    _registerAppLicense();
    showLicensePage(
      context: context,
      applicationName: 'KikAis',
      applicationVersion: 'v${baseVersion(version)}',
      applicationIcon: const Padding(
        padding: EdgeInsets.all(12),
        child: Image(
          image: AssetImage('resources/FireBoat2.png'),
          width: 48,
          height: 48,
        ),
      ),
    );
  }

  Future<void> _openNotices(BuildContext context) async {
    final l10n = context.l10n;
    String text;
    try {
      text = await rootBundle.loadString('THIRD_PARTY_NOTICES.md');
    } catch (_) {
      text = l10n.aboutDocumentError;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => _TextDocumentDialog(
        title: ctx.l10n.aboutThirdPartyNotices,
        text: text,
      ),
    );
  }

  Future<void> _openCredits(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _TextDocumentDialog(
        title: ctx.l10n.aboutCredits,
        text: ctx.l10n.aboutCreditsBody,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return Dialog(
      insetPadding: const EdgeInsets.all(8),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Image(
                      image: AssetImage('resources/FireBoat2.png'),
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      l10n.aboutTitle,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  HoverTooltip(
                    message: l10n.tooltipClose,
                    child: IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              l10n.aboutVersion,
                              style: textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'v${baseVersion(version)}',
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    ListTile(
                      leading: Icon(Icons.history, color: scheme.primary),
                      title: Text(l10n.changelogAllTitle),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _openChangelog(context),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.description_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(l10n.aboutLicenses),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _openLicenses(context),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.policy_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(l10n.aboutThirdPartyNotices),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _openNotices(context),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.favorite_outline,
                        color: scheme.primary,
                      ),
                      title: Text(l10n.aboutCredits),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _openCredits(context),
                    ),
                    const SizedBox(height: 2),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.changelogClose),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextDocumentDialog extends StatelessWidget {
  final String title;
  final String text;

  const _TextDocumentDialog({required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(8),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  HoverTooltip(
                    message: context.l10n.tooltipClose,
                    child: IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                child: SelectableText(
                  text,
                  style: textTheme.bodyMedium?.copyWith(height: 1.45),
                ),
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.l10n.changelogClose),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
