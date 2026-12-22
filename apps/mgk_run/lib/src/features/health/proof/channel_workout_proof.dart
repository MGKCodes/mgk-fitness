import 'package:flutter/services.dart';

import 'workout_proof.dart';

/// [WorkoutProof] over the channels in `WorkoutProofChannel.swift`.
///
/// Errors are not caught here, unlike the lock screen readout: this screen
/// exists to show what went wrong, and nothing else in the app calls it.
class ChannelWorkoutProof implements WorkoutProof {
  const ChannelWorkoutProof();

  /// Both names are also written in `WorkoutProofChannel.swift`.
  static const MethodChannel methods = MethodChannel(
    'com.mgkcodes.fitness.run/workout_proof',
  );
  static const EventChannel eventChannel = EventChannel(
    'com.mgkcodes.fitness.run/workout_proof/events',
  );

  @override
  Future<bool> isAvailable() async =>
      await methods.invokeMethod<bool>('isAvailable') ?? false;

  @override
  Future<ProofAuthorization> requestAuthorization() async {
    final answer = await _map('requestAuthorization');
    return ProofAuthorization(
      asked: answer['asked'] == true,
      canSaveWorkouts: answer['canSaveWorkouts'] as String? ?? 'unknown',
    );
  }

  @override
  Future<DateTime> start() async {
    final answer = await _map('start');
    return _time(answer['startedAtMs']) ?? DateTime.now();
  }

  @override
  Future<ProofSummary> end() async {
    final answer = await _map('end');
    final seconds = _number(answer['durationSeconds']);
    return ProofSummary(
      saved: answer['saved'] as String? ?? 'unknown',
      averageBpm: _number(answer['averageBpm']),
      maximumBpm: _number(answer['maximumBpm']),
      activeKilocalories: _number(answer['activeKilocalories']),
      duration: seconds == null
          ? null
          : Duration(milliseconds: (seconds * 1000).round()),
    );
  }

  @override
  Future<bool> discard() async =>
      await methods.invokeMethod<bool>('discard') ?? false;

  @override
  Stream<ProofEvent> get events => eventChannel
      .receiveBroadcastStream()
      .map((dynamic raw) => parse(raw as Map<Object?, Object?>))
      .where((event) => event != null)
      .cast<ProofEvent>();

  /// One event off the channel, or null for a kind or a shape this build does
  /// not know.
  static ProofEvent? parse(Map<Object?, Object?> raw) {
    String? text(String key) => raw[key] as String?;
    switch (raw['type']) {
      case 'state':
        return ProofState(from: text('from') ?? '?', to: text('to') ?? '?');
      case 'heartRate':
        final bpm = _number(raw['bpm']);
        final measured = _time(raw['measuredAtMs']);
        if (bpm == null || measured == null) return null;
        return ProofHeartRate(
          bpm: bpm,
          measuredAt: measured,
          receivedAt: _time(raw['receivedAtMs']) ?? measured,
        );
      case 'energy':
        final energy = _number(raw['activeKilocalories']);
        return energy == null ? null : ProofEnergy(energy);
      case 'source':
        return ProofSource(
          app: text('app'),
          product: text('product'),
          device: text('device'),
          model: text('model'),
          maker: text('maker'),
        );
      case 'error':
        return ProofError(
          step: text('step') ?? '?',
          domain: text('domain') ?? '?',
          code: (raw['code'] as num?)?.toInt() ?? 0,
          message: text('message') ?? '',
        );
      case 'lost':
        return ProofLost(text('message') ?? '');
      case 'note':
        return ProofNote(text('message') ?? '');
      default:
        return null;
    }
  }

  Future<Map<Object?, Object?>> _map(String method) async =>
      await methods.invokeMethod<Map<Object?, Object?>>(method) ??
      const <Object?, Object?>{};

  static double? _number(Object? value) => (value as num?)?.toDouble();

  static DateTime? _time(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch((value as num).toInt());
}
