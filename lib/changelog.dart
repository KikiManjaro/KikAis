import 'package:flutter/services.dart' show rootBundle;

const String kChangelogAsset = 'CHANGELOG.md';

/// A category of changes inside a release entry (Added, Changed, Fixed, ...).
class ChangelogSection {
  final String title;
  final List<String> items;

  const ChangelogSection({required this.title, required this.items});
}

/// One released version described in `CHANGELOG.md`.
class ChangelogEntry {
  final String version;
  final String? date;
  final List<ChangelogSection> sections;

  const ChangelogEntry({
    required this.version,
    this.date,
    required this.sections,
  });
}

/// The range of releases to present once at startup after an update.
///
/// A `null` [fromVersion] means "only show the current release" (used for
/// existing installs that receive the changelog feature for the first time).
class ChangelogPrompt {
  final String? fromVersion;
  final String toVersion;

  const ChangelogPrompt({this.fromVersion, required this.toVersion});
}

final RegExp _versionHeader = RegExp(r'^##\s+\[([^\]]+)\](?:\s*-\s*(.*))?$');
final RegExp _sectionHeader = RegExp(r'^###\s+(.+)$');
final RegExp _semver = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');

/// Strips a leading `v` and any `+build` suffix from a version string.
String baseVersion(String raw) {
  var value = raw.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1);
  }
  final plus = value.indexOf('+');
  if (plus >= 0) value = value.substring(0, plus);
  return value;
}

(int, int, int)? _parseSemver(String raw) {
  final match = _semver.firstMatch(baseVersion(raw));
  if (match == null) return null;
  return (
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

int _compareTuples((int, int, int) a, (int, int, int) b) {
  if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
  if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
  return a.$3.compareTo(b.$3);
}

/// Compares two semantic versions. Unparsable versions sort before valid ones.
int compareVersions(String a, String b) {
  final pa = _parseSemver(a);
  final pb = _parseSemver(b);
  if (pa == null || pb == null) {
    if (pa == null && pb == null) return 0;
    return pa == null ? -1 : 1;
  }
  return _compareTuples(pa, pb);
}

/// Parses the release entries of a Keep-a-Changelog markdown document.
///
/// The `[Unreleased]` section, non-semver headings (such as `1.2.x`) and the
/// link definitions at the bottom of the file are ignored. Entries keep their
/// file order (newest first).
List<ChangelogEntry> parseChangelog(String markdown) {
  final entries = <ChangelogEntry>[];

  String? version;
  String? date;
  var sections = <ChangelogSection>[];
  var sectionTitle = '';
  var items = <String>[];

  void flushSection() {
    if (sectionTitle.isNotEmpty) {
      sections.add(
        ChangelogSection(title: sectionTitle, items: List.unmodifiable(items)),
      );
    }
    sectionTitle = '';
    items = <String>[];
  }

  void flushEntry() {
    flushSection();
    final current = version;
    if (current != null) {
      entries.add(
        ChangelogEntry(
          version: current,
          date: date,
          sections: List.unmodifiable(sections),
        ),
      );
    }
    version = null;
    date = null;
    sections = <ChangelogSection>[];
  }

  for (final rawLine in markdown.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trimRight();
    if (line.startsWith('## ')) {
      flushEntry();
      final header = _versionHeader.firstMatch(line);
      if (header != null) {
        final parsed = _parseSemver(header.group(1)!);
        if (parsed != null) {
          version = baseVersion(header.group(1)!);
          final rawDate = header.group(2)?.trim();
          date = rawDate == null || rawDate.isEmpty ? null : rawDate;
        }
      }
      continue;
    }
    if (version == null) continue;

    final section = _sectionHeader.firstMatch(line);
    if (section != null) {
      flushSection();
      sectionTitle = section.group(1)!.trim();
      continue;
    }
    if (line.startsWith('- ')) {
      final item = line.substring(2).trim();
      if (item.isNotEmpty) items.add(item);
    }
  }
  flushEntry();

  return List.unmodifiable(entries);
}

/// Returns the entries between [fromVersion] (exclusive) and [toVersion]
/// (inclusive), keeping the newest-first order of [entries].
///
/// When [fromVersion] is `null` or not a valid semantic version, only the
/// entry matching [toVersion] is returned.
List<ChangelogEntry> changesBetween(
  List<ChangelogEntry> entries,
  String? fromVersion,
  String toVersion,
) {
  final current = _parseSemver(toVersion);
  if (current == null) return const [];
  final previous = fromVersion == null ? null : _parseSemver(fromVersion);

  final result = <ChangelogEntry>[];
  for (final entry in entries) {
    final version = _parseSemver(entry.version);
    if (version == null) continue;
    final versusCurrent = _compareTuples(version, current);
    if (versusCurrent > 0) continue;
    if (previous != null) {
      if (_compareTuples(version, previous) <= 0) continue;
    } else if (versusCurrent != 0) {
      continue;
    }
    result.add(entry);
  }
  return List.unmodifiable(result);
}

/// Decides whether the startup "what's new" dialog should be shown.
///
/// * Fresh install with no stored version: nothing (silently record current).
/// * Existing install that never stored a version: show the current release.
/// * Update: show every release since the previously seen version.
/// * Same version or downgrade: nothing.
ChangelogPrompt? resolveChangelogPrompt({
  required String currentVersion,
  required String? seenVersion,
  required bool hasCompletedOnboarding,
}) {
  if (seenVersion == null) {
    if (!hasCompletedOnboarding) return null;
    return ChangelogPrompt(toVersion: currentVersion);
  }
  if (compareVersions(currentVersion, seenVersion) > 0) {
    return ChangelogPrompt(fromVersion: seenVersion, toVersion: currentVersion);
  }
  return null;
}

/// Loads and caches the embedded `CHANGELOG.md` release entries.
abstract final class ChangelogData {
  static Future<List<ChangelogEntry>>? _future;

  static Future<List<ChangelogEntry>> get entries => _future ??= _load();

  static Future<List<ChangelogEntry>> _load() async {
    final source = await rootBundle.loadString(kChangelogAsset);
    return parseChangelog(source);
  }
}
