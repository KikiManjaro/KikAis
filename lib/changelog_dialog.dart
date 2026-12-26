import 'package:material_ui/material_ui.dart';

import 'changelog.dart';
import 'l10n_ext.dart';
import 'widgets.dart';

/// Opens the modal "what's new" / full changelog dialog.
///
/// With [primaryActionLabel] set, the dialog shows a secondary "Later" button
/// and a primary action button; it resolves to `true` when the primary action
/// is chosen and `false`/`null` otherwise.
Future<bool?> showChangelogDialog(
  BuildContext context, {
  required List<ChangelogEntry> entries,
  required String title,
  String? subtitle,
  String? primaryActionLabel,
  IconData? primaryActionIcon,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => ChangelogDialog(
      entries: entries,
      title: title,
      subtitle: subtitle,
      primaryActionLabel: primaryActionLabel,
      primaryActionIcon: primaryActionIcon,
    ),
  );
}

class ChangelogDialog extends StatelessWidget {
  final List<ChangelogEntry> entries;
  final String title;
  final String? subtitle;

  /// When set, adds a primary action button (e.g. "Update now") next to a
  /// secondary "Later" button.
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;

  const ChangelogDialog({
    super.key,
    required this.entries,
    required this.title,
    this.subtitle,
    this.primaryActionLabel,
    this.primaryActionIcon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 14, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.new_releases_outlined,
                      color: scheme.onPrimaryContainer,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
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
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: entries.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          l10n.changelogEmpty,
                          style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            if (i > 0)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Divider(
                                  height: 1,
                                  color: scheme.outlineVariant,
                                ),
                              ),
                            _ChangelogEntryView(
                              entry: entries[i],
                              highlight: i == 0,
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (primaryActionLabel != null) ...[
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(l10n.changelogLater),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: Icon(
                        primaryActionIcon ?? Icons.system_update_alt,
                        size: 18,
                      ),
                      label: Text(primaryActionLabel!),
                    ),
                  ] else
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(false),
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

class _ChangelogEntryView extends StatelessWidget {
  final ChangelogEntry entry;
  final bool highlight;

  const _ChangelogEntryView({required this.entry, required this.highlight});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: highlight
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'v${entry.version}',
                style: textTheme.labelLarge?.copyWith(
                  color: highlight ? scheme.onPrimary : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (entry.date != null) ...[
              const SizedBox(width: 10),
              Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                entry.date!,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        for (final section in entry.sections) ...[
          _ChangelogSectionView(section: section),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _ChangelogSectionView extends StatelessWidget {
  final ChangelogSection section;

  const _ChangelogSectionView({required this.section});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final (label, color, icon) = _sectionStyle(context, section.title);
    final baseStyle =
        textTheme.bodyMedium?.copyWith(height: 1.4) ??
        const TextStyle(fontSize: 14, height: 1.4);
    final codeStyle = baseStyle.copyWith(
      fontFamily: 'monospace',
      fontSize: (baseStyle.fontSize ?? 14) - 1,
      backgroundColor: scheme.surfaceContainerHighest,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final item in section.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 9, left: 3),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: baseStyle,
                      children: buildInlineMarkdownSpans(
                        item,
                        baseStyle: baseStyle,
                        codeStyle: codeStyle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

(String, Color, IconData) _sectionStyle(BuildContext context, String title) {
  final l10n = context.l10n;
  final scheme = Theme.of(context).colorScheme;
  switch (title.trim().toLowerCase()) {
    case 'added':
      return (
        l10n.changelogAdded,
        const Color(0xFF2E9B5F),
        Icons.add_circle_outline,
      );
    case 'changed':
      return (l10n.changelogChanged, const Color(0xFF2F80ED), Icons.tune);
    case 'fixed':
      return (
        l10n.changelogFixed,
        const Color(0xFFD9822B),
        Icons.build_outlined,
      );
    case 'removed':
      return (l10n.changelogRemoved, scheme.error, Icons.remove_circle_outline);
    case 'security':
      return (
        l10n.changelogSecurity,
        const Color(0xFF8E5BD9),
        Icons.shield_outlined,
      );
    default:
      return (title, scheme.primary, Icons.label_outline);
  }
}

/// Converts the tiny inline markdown subset used by `CHANGELOG.md`
/// (`**bold**` and `` `code` ``) into styled text spans.
List<InlineSpan> buildInlineMarkdownSpans(
  String text, {
  required TextStyle baseStyle,
  required TextStyle codeStyle,
}) {
  final spans = <InlineSpan>[];
  final pattern = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
  var index = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > index) {
      spans.add(
        TextSpan(text: text.substring(index, match.start), style: baseStyle),
      );
    }
    final bold = match.group(1);
    if (bold != null) {
      spans.add(
        TextSpan(
          text: bold,
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else {
      spans.add(TextSpan(text: match.group(2)!, style: codeStyle));
    }
    index = match.end;
  }
  if (index < text.length) {
    spans.add(TextSpan(text: text.substring(index), style: baseStyle));
  }
  return spans;
}
