import 'dart:convert';

import 'package:http/http.dart' as http;

import 'changelog.dart';

/// Release notes of the update offered by the appcast.
class UpdateChangelog {
  /// Version of the newest published release.
  final String version;

  /// Releases between the installed version (exclusive) and [version]
  /// (inclusive), newest first.
  final List<ChangelogEntry> entries;

  const UpdateChangelog({required this.version, required this.entries});
}

/// Fetches the `CHANGELOG.md` published next to the appcast and returns the
/// entries between [currentVersion] and the latest published release.
///
/// Returns `null` when the file cannot be fetched or contains no release newer
/// than [currentVersion].
Future<UpdateChangelog?> fetchUpdateChangelog({
  required String appcastUrl,
  required String currentVersion,
  http.Client? client,
}) async {
  final Uri uri;
  try {
    uri = Uri.parse(appcastUrl).resolve('CHANGELOG.md');
  } catch (_) {
    return null;
  }

  final ownsClient = client == null;
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .get(uri)
        .timeout(const Duration(seconds: 4));
    if (response.statusCode != 200) return null;
    final entries = parseChangelog(utf8.decode(response.bodyBytes));
    if (entries.isEmpty) return null;
    final latest = entries.first.version;
    final relevant = changesBetween(entries, currentVersion, latest);
    if (relevant.isEmpty) return null;
    return UpdateChangelog(version: latest, entries: relevant);
  } catch (_) {
    return null;
  } finally {
    if (ownsClient) httpClient.close();
  }
}
