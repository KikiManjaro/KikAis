import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/changelog.dart';

const _fixture = '''
# Changelog

All notable changes are documented here.

## [Unreleased]

### Added
- Future feature

## [2.9.1] - 2026-12-20

### Fixed
- Fixed a `Path.combine` stall

## [2.9.0] - 2026-12-19

### Added
- **Bold** feature

### Changed
- Something else

## [1.2.x] - 2025-08

### Added
- Legacy entry

[Unreleased]: https://example.com/compare/v2.9.1...HEAD
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parseChangelog keeps released entries and ignores Unreleased', () {
    final entries = parseChangelog(_fixture);
    expect(entries.map((e) => e.version), ['2.9.1', '2.9.0']);
    expect(entries.first.date, '2026-12-20');
    expect(entries.first.sections.single.title, 'Fixed');
    expect(
      entries.first.sections.single.items.single,
      'Fixed a `Path.combine` stall',
    );
    expect(entries[1].sections.map((s) => s.title), ['Added', 'Changed']);
    expect(entries[1].sections.first.items.single, '**Bold** feature');
  });

  test('compareVersions orders semantic versions and ignores v/build', () {
    expect(compareVersions('2.9.1', '2.9.0'), greaterThan(0));
    expect(compareVersions('2.9.0', '2.10.0'), lessThan(0));
    expect(compareVersions('v2.9.1+4', '2.9.1'), 0);
    expect(compareVersions('garbage', '0.0.1'), lessThan(0));
    expect(baseVersion('v2.9.1+12'), '2.9.1');
  });

  test('changesBetween returns releases between previous and current', () {
    final entries = parseChangelog(_fixture);
    expect(changesBetween(entries, '2.8.0', '2.9.1').map((e) => e.version), [
      '2.9.1',
      '2.9.0',
    ]);
    expect(changesBetween(entries, null, '2.9.1').map((e) => e.version), [
      '2.9.1',
    ]);
    expect(changesBetween(entries, '2.9.1', '2.9.1'), isEmpty);
    expect(changesBetween(entries, '2.9.2', '2.9.1'), isEmpty);
    expect(
      changesBetween(entries, 'v2.8.0+7', '2.9.1+3').map((e) => e.version),
      ['2.9.1', '2.9.0'],
    );
    // An invalid previous version falls back to the current release only.
    expect(
      changesBetween(entries, 'not-a-version', '2.9.1').map((e) => e.version),
      ['2.9.1'],
    );
  });

  test(
    'resolveChangelogPrompt handles fresh, existing and updated installs',
    () {
      expect(
        resolveChangelogPrompt(
          currentVersion: '2.9.1',
          seenVersion: null,
          hasCompletedOnboarding: false,
        ),
        isNull,
      );

      final existing = resolveChangelogPrompt(
        currentVersion: '2.9.1',
        seenVersion: null,
        hasCompletedOnboarding: true,
      );
      expect(existing, isNotNull);
      expect(existing!.fromVersion, isNull);
      expect(existing.toVersion, '2.9.1');

      final updated = resolveChangelogPrompt(
        currentVersion: '2.9.1',
        seenVersion: '2.8.0',
        hasCompletedOnboarding: true,
      );
      expect(updated, isNotNull);
      expect(updated!.fromVersion, '2.8.0');
      expect(updated.toVersion, '2.9.1');

      expect(
        resolveChangelogPrompt(
          currentVersion: '2.9.1',
          seenVersion: '2.9.1',
          hasCompletedOnboarding: true,
        ),
        isNull,
      );
      expect(
        resolveChangelogPrompt(
          currentVersion: '2.8.0',
          seenVersion: '2.9.1',
          hasCompletedOnboarding: true,
        ),
        isNull,
      );
    },
  );

  test(
    'embedded CHANGELOG.md asset loads and contains recent releases',
    () async {
      final entries = await ChangelogData.entries;
      expect(entries, isNotEmpty);
      expect(entries.map((e) => e.version), contains('2.9.1'));
      final latest = changesBetween(entries, '2.8.0', entries.first.version);
      expect(latest, isNotEmpty);
      expect(latest.every((e) => e.sections.isNotEmpty), isTrue);
    },
  );
}
