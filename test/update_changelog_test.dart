import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kik_ais/update_changelog.dart';

const _remoteChangelog = '''
# Changelog

## [Unreleased]

### Added
- Not released yet

## [2.9.4] - 2026-12-22

### Added
- Offline map improvements — with unicode

### Fixed
- A bug

## [2.9.3] - 2026-12-21

### Changed
- Something better

## [2.9.2] - 2026-12-20

### Added
- Changelog after update

## [2.9.0] - 2026-12-18

### Added
- Older release
''';

void main() {
  test(
    'fetches CHANGELOG.md next to the appcast and filters releases',
    () async {
      Uri? requested;
      final client = MockClient((request) async {
        requested = request.url;
        return http.Response.bytes(
          utf8.encode(_remoteChangelog),
          200,
          headers: {'content-type': 'text/plain; charset=utf-8'},
        );
      });

      final result = await fetchUpdateChangelog(
        appcastUrl: 'https://kikimanjaro.github.io/KikAis/appcast.xml',
        currentVersion: '2.9.2',
        client: client,
      );

      expect(
        requested.toString(),
        'https://kikimanjaro.github.io/KikAis/CHANGELOG.md',
      );
      expect(result, isNotNull);
      expect(result!.version, '2.9.4');
      expect(result.entries.map((e) => e.version), ['2.9.4', '2.9.3']);
      expect(
        result.entries.first.sections.first.items.single,
        'Offline map improvements — with unicode',
      );
    },
  );

  test('returns null when already up to date or ahead of the feed', () async {
    final client = MockClient(
      (_) async => http.Response.bytes(utf8.encode(_remoteChangelog), 200),
    );

    expect(
      await fetchUpdateChangelog(
        appcastUrl: 'https://example.com/appcast.xml',
        currentVersion: '2.9.4',
        client: client,
      ),
      isNull,
    );
    expect(
      await fetchUpdateChangelog(
        appcastUrl: 'https://example.com/appcast.xml',
        currentVersion: '3.0.0',
        client: client,
      ),
      isNull,
    );
  });

  test('returns null on HTTP errors or network failures', () async {
    final notFound = MockClient((_) async => http.Response('missing', 404));
    expect(
      await fetchUpdateChangelog(
        appcastUrl: 'https://example.com/appcast.xml',
        currentVersion: '2.9.2',
        client: notFound,
      ),
      isNull,
    );

    final failing = MockClient((_) async => throw Exception('offline'));
    expect(
      await fetchUpdateChangelog(
        appcastUrl: 'https://example.com/appcast.xml',
        currentVersion: '2.9.2',
        client: failing,
      ),
      isNull,
    );
  });
}
