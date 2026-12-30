import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/nmea_log_text.dart';
import 'package:kik_ais/reception_page.dart' show LogEntry;

import 'l10n_test_utils.dart';

const _validSentence = r'!AIVDM,1,1,,B,177KQJ5000G?tO`K>RA1wUbN0TKH,0*5C';
const _invalidSentence = r'!AIVDM,1,1,,B,177KQJ5000G?tO`K>RA1wUbN0TKH,0*5D';
const _validTag = r'\s:station,t:1700000000,c:57\';
const _invalidTag = r'\s:station,t:1700000000,c:00\';

Widget _wrap(
  String message, {
  Brightness brightness = Brightness.dark,
  ThemeData? theme,
  bool showProvider = false,
  bool showTimestamp = false,
}) {
  return withLocalizations(
    Scaffold(
      body: NmeaLogText(
        entry: LogEntry(
          message: message,
          name: 'Feed',
          time: DateTime(2026, 1, 1, 12, 0, 0),
        ),
        showProvider: showProvider,
        showTimestamp: showTimestamp,
      ),
    ),
    theme: theme ?? ThemeData(brightness: brightness),
  );
}

List<TextSpan> _leaves(WidgetTester tester) {
  final text = tester.widget<Text>(find.byType(Text));
  final root = text.textSpan! as TextSpan;
  final leaves = <TextSpan>[];
  void visit(TextSpan span) {
    final children = span.children;
    if (children == null || children.isEmpty) {
      if ((span.text ?? '').isNotEmpty) leaves.add(span);
      return;
    }
    for (final child in children) {
      if (child is TextSpan) visit(child);
    }
  }

  visit(root);
  return leaves;
}

List<(String, Color?)> _snapshot(List<TextSpan> leaves) => [
  for (final leaf in leaves) (leaf.text ?? '', leaf.style?.color),
];

void main() {
  testWidgets('snapshot: valid sentence splits framing, payload, checksum', (
    tester,
  ) async {
    final theme = ThemeData(brightness: Brightness.dark);
    await tester.pumpWidget(_wrap(_validSentence, theme: theme));

    expect(_snapshot(_leaves(tester)), [
      ('!AIVDM,1,1,,B,', theme.colorScheme.onSurfaceVariant),
      (r'177KQJ5000G?tO`K>RA1wUbN0TKH', Colors.teal.shade300),
      (',0', theme.colorScheme.onSurfaceVariant),
      ('*', theme.colorScheme.onSurfaceVariant),
      ('5C', Colors.green.shade300),
    ]);
  });

  testWidgets('invalid checksum is red on the dark theme', (tester) async {
    await tester.pumpWidget(
      _wrap(_invalidSentence, brightness: Brightness.dark),
    );

    final leaves = _leaves(tester);
    expect(leaves.last.text, '5D');
    expect(leaves.last.style?.color, Colors.red.shade300);
  });

  testWidgets('checksum colors adapt to the light theme', (tester) async {
    await tester.pumpWidget(
      _wrap(_validSentence, brightness: Brightness.light),
    );
    expect(_leaves(tester).last.style?.color, Colors.green.shade700);

    await tester.pumpWidget(
      _wrap(_invalidSentence, brightness: Brightness.light),
    );
    expect(_leaves(tester).last.style?.color, Colors.red.shade700);
  });

  testWidgets('valid tag block checksum is green', (tester) async {
    await tester.pumpWidget(_wrap('$_validTag$_validSentence'));

    final leaves = _leaves(tester);
    final colonIndex = leaves.indexWhere((leaf) => leaf.text == 'c:');
    expect(colonIndex, greaterThanOrEqualTo(0));
    expect(leaves[colonIndex].style?.color, Colors.green.shade300);
    expect(leaves[colonIndex + 1].text, '57');
    expect(leaves[colonIndex + 1].style?.color, Colors.green.shade300);
  });

  testWidgets('invalid tag block checksum is red', (tester) async {
    await tester.pumpWidget(_wrap('$_invalidTag$_validSentence'));

    final leaves = _leaves(tester);
    final colonIndex = leaves.indexWhere((leaf) => leaf.text == 'c:');
    expect(colonIndex, greaterThanOrEqualTo(0));
    expect(leaves[colonIndex].style?.color, Colors.red.shade300);
    expect(leaves[colonIndex + 1].text, '00');
    expect(leaves[colonIndex + 1].style?.color, Colors.red.shade300);
  });

  testWidgets('provider and timestamp prefixes are still rendered', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(_validSentence, showProvider: true, showTimestamp: true),
    );

    final leaves = _leaves(tester);
    expect(leaves.first.text, '12:00:00 ');
    expect(leaves.any((leaf) => leaf.text == 'Feed'), isTrue);
  });
}
