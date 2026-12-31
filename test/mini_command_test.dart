import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/mini/mini_command.dart';

void main() {
  MiniCommand command(
    String id,
    MiniCommandKind kind,
    String label, [
    String subtitle = '',
  ]) => MiniCommand(id: id, kind: kind, label: label, subtitle: subtitle);

  group('rankMiniCommands', () {
    final commands = [
      command('tab-map', MiniCommandKind.tab, 'Map', 'Tab'),
      command('vessel-1', MiniCommandKind.vessel, 'AURORA', '227001234'),
      command(
        'vessel-2',
        MiniCommandKind.vessel,
        'Étoile du Nord',
        '227009999',
      ),
      command('action-pause', MiniCommandKind.action, 'Pause reception'),
      command(
        'tool-checksum',
        MiniCommandKind.tool,
        'Checksum',
        'NMEA checksum',
      ),
      command('tab-reception', MiniCommandKind.tab, 'Reception', 'Tab'),
    ];

    test('empty query keeps the provided order', () {
      expect(
        rankMiniCommands(commands, '  ').map((c) => c.id),
        commands.map((c) => c.id),
      );
    });

    test('exact vessel name ranks first', () {
      expect(rankMiniCommands(commands, 'aurora').first.id, 'vessel-1');
    });

    test('finds a vessel by MMSI', () {
      expect(rankMiniCommands(commands, '227001234').first.id, 'vessel-1');
    });

    test('ignores accents and case', () {
      expect(rankMiniCommands(commands, 'etoile').first.id, 'vessel-2');
    });

    test('label prefix beats a word later in another label', () {
      final result = rankMiniCommands(commands, 'recep');
      expect(result.first.id, 'tab-reception');
      expect(result.map((c) => c.id), contains('action-pause'));
    });

    test('subtitle matches are still returned', () {
      expect(rankMiniCommands(commands, 'nmea').single.id, 'tool-checksum');
    });

    test('no match returns an empty list', () {
      expect(rankMiniCommands(commands, 'zzzz'), isEmpty);
    });

    test('fuzzy subsequence finds a vessel and reports matched runes', () {
      final result = searchMiniCommands(commands, 'aora');
      expect(result.first.command.id, 'vessel-1');
      expect(result.first.matchedRunes, isNotEmpty);
    });

    test('accent-folded matches point at the original runes', () {
      final result = searchMiniCommands(commands, 'eto').first;
      expect(result.command.id, 'vessel-2');
      expect(result.matchedRunes, containsAll(<int>{0, 1, 2}));
    });

    test('keywords act as aliases', () {
      const withKeyword = [
        MiniCommand(
          id: 'action-update',
          kind: MiniCommandKind.action,
          label: 'Check for updates',
          keywords: ['ping', 'maj'],
        ),
      ];
      expect(rankMiniCommands(withKeyword, 'ping').single.id, 'action-update');
    });
  });
}
