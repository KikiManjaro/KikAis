import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'sim_fleet.dart';

/// Drives the simulation: advances the fleet on a timer and pushes the
/// generated NMEA sentences through an [onSentence] callback (wired by the
/// page to the forwarding / decoding pipeline).
class SimulatorService extends ChangeNotifier {
  SimFleetConfig config;
  final SimFleet fleet = SimFleet();

  bool isRunning = false;
  int emittedCount = 0;

  /// When the last frame was emitted (null until the sim has run).
  DateTime? lastEmitAt;

  Future<void> Function(String nmea)? onSentence;

  Timer? _timer;
  int _tick = 0;
  bool _disposed = false;
  bool _ticking = false;
  Future<void> _generation = Future<void>.value();

  /// True while a background fleet generation is in flight.
  bool generating = false;

  /// Last error raised by a frame callback or a fleet generation, kept so a
  /// failure stays observable without killing the simulation loop.
  String? lastError;

  /// Below this fleet size, generation is done synchronously: building a few
  /// hundred vessels costs well under a frame, so an isolate round-trip would
  /// only add latency. Larger fleets are generated off the UI thread.
  static const int _syncGenerationThreshold = 1000;

  SimulatorService({SimFleetConfig? config})
    : config = config ?? SimFleetConfig() {
    fleet.generate(this.config);
  }

  Future<void> setConfig(SimFleetConfig next) async {
    config = next;
    await _generateInBackground(next);
    if (_disposed) return;
    if (isRunning) {
      _restartTimer();
    }
    notifyListeners();
  }

  Future<void> regenerate() async {
    await _generateInBackground(config);
    if (_disposed) return;
    notifyListeners();
  }

  /// Serializes generations: a second configuration change queues behind the
  /// in-flight one instead of being silently dropped. Errors keep the current
  /// fleet and are exposed through [lastError].
  Future<void> _generateInBackground(SimFleetConfig next, {int? seed}) {
    final task = _generation.then((_) async {
      if (_disposed) return;
      try {
        if (next.boatCount <= _syncGenerationThreshold) {
          fleet.generate(next, seed: seed ?? next.seed);
          return;
        }
        generating = true;
        final boats = await compute(
          generateFleetIsolate,
          SimFleetGenerationArgs(next, seed ?? next.seed),
        );
        if (_disposed) return;
        fleet.boats
          ..clear()
          ..addAll(boats);
      } catch (e) {
        lastError = '$e';
        debugPrint('Simulation generation failed: $e');
      } finally {
        generating = false;
      }
    });
    _generation = task;
    return task;
  }

  void start() {
    if (isRunning || _disposed) return;
    isRunning = true;
    _tick = 0;
    _timer = Timer.periodic(
      Duration(seconds: config.emitIntervalSec),
      (_) => unawaited(_tickEmit()),
    );
    notifyListeners();
  }

  void stop() {
    if (!isRunning) return;
    isRunning = false;
    _timer?.cancel();
    _timer = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> _tickEmit() async {
    // A slow frame sink can make a tick outlast the timer interval; skip the
    // overlapping tick rather than interleaving two advances of the fleet.
    if (_disposed || !isRunning || _ticking) return;
    _ticking = true;
    try {
      _tick++;
      if (config.autoRegenerate &&
          config.regenEveryTicks > 0 &&
          _tick % config.regenEveryTicks == 0) {
        fleet.generate(config, seed: math.Random().nextInt(100000));
      }
      final sentences = fleet.advanceAndCollect(config, _tick);
      for (final sentence in sentences) {
        if (_disposed || !isRunning) return;
        emittedCount++;
        try {
          await onSentence?.call(sentence);
        } catch (e) {
          lastError = '$e';
          debugPrint('Simulation frame handler failed: $e');
        }
      }
      if (_disposed || !isRunning) return;
      lastEmitAt = DateTime.now();
      notifyListeners();
    } finally {
      _ticking = false;
    }
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(
      Duration(seconds: config.emitIntervalSec),
      (_) => unawaited(_tickEmit()),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
