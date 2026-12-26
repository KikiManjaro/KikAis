import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kik_ais/sim_fleet.dart';
import 'package:kik_ais/simulator_service.dart';

void main() {
  SimFleetConfig smallConfig() =>
      SimFleetConfig(boatCount: 5, seed: 3, emitIntervalSec: 1);

  testWidgets('a slow frame sink never overlaps simulation ticks', (
    tester,
  ) async {
    final sim = SimulatorService(config: smallConfig());
    final gate = Completer<void>();
    var calls = 0;
    sim.onSentence = (sentence) async {
      calls++;
      if (calls == 1) await gate.future;
    };

    sim.start();
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 1);

    // More timer periods elapse while the first frame is still pending:
    // overlapping ticks are skipped instead of advancing the fleet twice.
    await tester.pump(const Duration(seconds: 5));
    expect(calls, 1);

    gate.complete();
    await tester.pump();
    final afterFirstTick = calls;
    expect(afterFirstTick, greaterThan(1));
    expect(sim.lastEmitAt, isNotNull);

    await tester.pump(const Duration(seconds: 1));
    expect(calls, greaterThan(afterFirstTick));

    sim.dispose();
  });

  testWidgets('a throwing frame sink is recorded and never kills the loop', (
    tester,
  ) async {
    final sim = SimulatorService(config: smallConfig());
    var calls = 0;
    sim.onSentence = (sentence) async {
      calls++;
      throw StateError('sink failed');
    };

    sim.start();
    await tester.pump(const Duration(seconds: 1));
    final afterFirst = calls;
    expect(afterFirst, greaterThan(0));
    expect(sim.lastError, contains('sink failed'));
    expect(sim.isRunning, isTrue);

    await tester.pump(const Duration(seconds: 1));
    expect(calls, greaterThan(afterFirst));
    expect(sim.isRunning, isTrue);

    sim.dispose();
  });

  testWidgets('start twice does not double emit and stop halts ticks', (
    tester,
  ) async {
    final sim = SimulatorService(config: smallConfig());
    var calls = 0;
    sim.onSentence = (sentence) async => calls++;
    sim.start();
    sim.start();
    await tester.pump(const Duration(seconds: 1));
    final perTick = calls;
    expect(perTick, greaterThan(0));

    await tester.pump(const Duration(seconds: 1));
    expect(calls, perTick * 2);

    sim.stop();
    await tester.pump(const Duration(seconds: 3));
    expect(calls, perTick * 2);
    sim.dispose();
  });

  test('setConfig regenerates the fleet and exposes the new config', () async {
    final sim = SimulatorService(config: smallConfig());
    final next = SimFleetConfig(boatCount: 3, seed: 9);
    await sim.setConfig(next);
    expect(sim.config.boatCount, 3);
    expect(sim.config.seed, 9);
    expect(sim.fleet.boats, hasLength(3));
    sim.dispose();
  });

  testWidgets('dispose while a frame is pending stays silent and clean', (
    tester,
  ) async {
    final sim = SimulatorService(config: smallConfig());
    final gate = Completer<void>();
    sim.onSentence = (sentence) async {
      await gate.future;
    };
    sim.start();
    await tester.pump(const Duration(seconds: 1));
    sim.dispose();
    gate.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
