import '../decoder_tools.dart';

enum MiniCommandKind { vessel, tab, tool, doc, action }

enum MiniAction {
  expand,
  mini,
  minimize,
  toggleReception,
  startSimulation,
  stopSimulation,
  nextTheme,
  addSource,
  addDestination,
  checkUpdates,
  openBackup,
  openAbout,
  openChangelog,
  hideToTray,
  toggleKeepInTray,
}

class MiniCommand {
  final String id;
  final MiniCommandKind kind;
  final String label;
  final String subtitle;
  final String group;
  final String hint;
  final List<String> keywords;
  final int? tabIndex;
  final String? mmsi;
  final DecoderTool? tool;
  final int? chapterIndex;
  final MiniAction? action;

  const MiniCommand({
    required this.id,
    required this.kind,
    required this.label,
    this.subtitle = '',
    this.group = '',
    this.hint = '',
    this.keywords = const [],
    this.tabIndex,
    this.mmsi,
    this.tool,
    this.chapterIndex,
    this.action,
  });

  MiniCommand withGroup(String value) => MiniCommand(
    id: id,
    kind: kind,
    label: label,
    subtitle: subtitle,
    group: value,
    hint: hint,
    keywords: keywords,
    tabIndex: tabIndex,
    mmsi: mmsi,
    tool: tool,
    chapterIndex: chapterIndex,
    action: action,
  );
}

class MiniSearchResult {
  final MiniCommand command;
  final int score;
  final Set<int> matchedRunes;

  const MiniSearchResult({
    required this.command,
    required this.score,
    required this.matchedRunes,
  });
}

const Map<String, String> _foldedLatin = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
};

typedef _Folded = ({List<String> chars, List<int> originalRunes});

_Folded _fold(String value, {bool collapseSpaces = false}) {
  final chars = <String>[];
  final original = <int>[];
  var runeIndex = 0;
  var lastWasSpace = false;
  for (final rune in value.trim().runes) {
    var char = String.fromCharCode(rune).toLowerCase();
    char = _foldedLatin[char] ?? char;
    if (collapseSpaces && char.trim().isEmpty) {
      if (!lastWasSpace) {
        chars.add(' ');
        original.add(runeIndex);
      }
      lastWasSpace = true;
    } else {
      for (final unit in char.runes) {
        chars.add(String.fromCharCode(unit));
        original.add(runeIndex);
      }
      lastWasSpace = false;
    }
    runeIndex++;
  }
  return (chars: chars, originalRunes: original);
}

String foldForSearch(String value) =>
    _fold(value, collapseSpaces: true).chars.join();

({int score, Set<int> runes})? _matchText(
  String text,
  String query, {
  required int base,
}) {
  final folded = _fold(text);
  final chars = folded.chars;
  if (chars.isEmpty) return null;
  final q = query.runes.map(String.fromCharCode).toList();

  bool equalsAt(int start) {
    if (start + q.length > chars.length) return false;
    for (var i = 0; i < q.length; i++) {
      if (chars[start + i] != q[i]) return false;
    }
    return true;
  }

  int? foundStart;
  for (var start = 0; start + q.length <= chars.length; start++) {
    if (equalsAt(start)) {
      foundStart = start;
      break;
    }
  }
  if (foundStart != null) {
    final runes = <int>{
      for (var i = foundStart; i < foundStart + q.length; i++)
        folded.originalRunes[i],
    };
    if (foundStart == 0 && q.length == chars.length) {
      return (score: base, runes: runes);
    }
    if (foundStart == 0) return (score: base + 2, runes: runes);
    if (foundStart > 0 && chars[foundStart - 1] == ' ') {
      return (score: base + 4, runes: runes);
    }
    return (score: base + 6, runes: runes);
  }

  var queryIndex = 0;
  var lastMatch = -1;
  var gaps = 0;
  final matched = <int>[];
  for (var i = 0; i < chars.length && queryIndex < q.length; i++) {
    if (chars[i] == q[queryIndex]) {
      if (lastMatch >= 0) gaps += i - lastMatch - 1;
      lastMatch = i;
      matched.add(i);
      queryIndex++;
    }
  }
  if (queryIndex != q.length) return null;
  return (
    score: base + 12 + gaps,
    runes: {for (final i in matched) folded.originalRunes[i]},
  );
}

MiniSearchResult? _scoreCommand(MiniCommand command, String query) {
  final candidates = <({int score, Set<int> runes})>[];
  final label = _matchText(command.label, query, base: 0);
  if (label != null) candidates.add(label);
  for (final keyword in command.keywords) {
    final match = _matchText(keyword, query, base: 20);
    if (match != null) candidates.add(match);
  }
  final subtitle = _matchText(command.subtitle, query, base: 40);
  if (subtitle != null) candidates.add(subtitle);
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) => a.score.compareTo(b.score));
  final best = candidates.first;
  return MiniSearchResult(
    command: command,
    score: best.score,
    matchedRunes: best.runes,
  );
}

List<MiniSearchResult> searchMiniCommands(
  List<MiniCommand> commands,
  String query,
) {
  final folded = foldForSearch(query);
  if (folded.isEmpty) {
    return [
      for (final command in commands)
        MiniSearchResult(command: command, score: 0, matchedRunes: const {}),
    ];
  }
  final ranked = <({MiniSearchResult result, int index})>[];
  for (var i = 0; i < commands.length; i++) {
    final result = _scoreCommand(commands[i], folded);
    if (result != null) ranked.add((result: result, index: i));
  }
  ranked.sort((a, b) {
    final byScore = a.result.score.compareTo(b.result.score);
    if (byScore != 0) return byScore;
    return a.index.compareTo(b.index);
  });
  return [for (final entry in ranked) entry.result];
}

List<MiniCommand> rankMiniCommands(List<MiniCommand> commands, String query) {
  return [
    for (final result in searchMiniCommands(commands, query)) result.command,
  ];
}
