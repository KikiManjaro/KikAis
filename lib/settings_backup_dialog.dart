import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_settings.dart';
import 'l10n_ext.dart';
import 'settings_backup.dart';

/// Opens the settings backup/restore dialog.
///
/// Resolves to `true` when a backup was restored and the caller should
/// re-apply the restored values to running services.
Future<bool?> showSettingsBackupDialog(
  BuildContext context, {
  required String appVersion,
}) {
  final settings = context.read<AppSettings>();
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _SettingsBackupDialog(
      appVersion: appVersion,
      initialKeepInTray: settings.keepInTray,
      onKeepInTrayChanged: settings.setKeepInTray,
    ),
  );
}

class _SettingsBackupDialog extends StatefulWidget {
  final String appVersion;
  final bool initialKeepInTray;
  final ValueChanged<bool> onKeepInTrayChanged;

  const _SettingsBackupDialog({
    required this.appVersion,
    required this.initialKeepInTray,
    required this.onKeepInTrayChanged,
  });

  @override
  State<_SettingsBackupDialog> createState() => _SettingsBackupDialogState();
}

class _SettingsBackupDialogState extends State<_SettingsBackupDialog> {
  bool _busy = false;
  late bool _keepInTray;

  @override
  void initState() {
    super.initState();
    _keepInTray = widget.initialKeepInTray;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _export() async {
    if (_busy) return;
    final l10n = context.l10n;
    final settings = context.read<AppSettings>();
    setState(() => _busy = true);
    try {
      final location = await getSaveLocation(
        suggestedName: 'kikais-settings.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (location == null) return;
      final content = encodeSettingsBackup(
        settings,
        appVersion: widget.appVersion,
      );
      await File(location.path).writeAsString(content, flush: true);
      _showMessage(l10n.settingsBackupExportSuccess);
    } catch (_) {
      _showMessage(l10n.settingsBackupExportFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final l10n = context.l10n;
    final settings = context.read<AppSettings>();
    setState(() => _busy = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (file == null || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.settingsBackupRestoreConfirmTitle),
          content: Text(ctx.l10n.settingsBackupRestoreConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(ctx.l10n.fieldCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ctx.l10n.settingsBackupRestoreConfirmAction),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final source = await File(file.path).readAsString();
      await restoreSettingsBackup(settings, source);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on FormatException {
      _showMessage(l10n.settingsBackupRestoreFailed);
    } catch (_) {
      _showMessage(l10n.settingsBackupRestoreFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.settings_backup_restore,
                      color: scheme.onPrimaryContainer,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      l10n.settingsBackupTitle,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        Icons.notifications_active_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(l10n.settingsKeepInTray),
                      subtitle: Text(l10n.settingsKeepInTrayHint),
                      value: _keepInTray,
                      onChanged: _busy
                          ? null
                          : (value) {
                              setState(() => _keepInTray = value);
                              widget.onKeepInTrayChanged(value);
                            },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.save_alt, color: scheme.primary),
                      title: Text(l10n.settingsBackupExport),
                      subtitle: Text(l10n.settingsBackupExportSubtitle),
                      enabled: !_busy,
                      onTap: _export,
                    ),
                    ListTile(
                      leading: Icon(Icons.restore, color: scheme.primary),
                      title: Text(l10n.settingsBackupRestore),
                      subtitle: Text(l10n.settingsBackupRestoreSubtitle),
                      enabled: !_busy,
                      onTap: _restore,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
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
