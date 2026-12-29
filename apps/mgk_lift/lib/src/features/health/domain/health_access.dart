import 'dart:async';

import 'package:mgk_health/mgk_health.dart';

/// Where this phone stands with the Health question.
///
/// **Not whether Health was allowed.** iOS does not say, so a refusal and a
/// phone with no sensor look the same from here and nothing may claim to know
/// which it is.
enum HealthAnswer {
  /// Never asked.
  unasked,

  /// Lift asked and the lifter said not now. Not asked again unprompted.
  notNow,

  /// The lifter went on to the question iOS asks.
  asked,
}

/// Keeps the answer. Neither method throws.
abstract interface class HealthAnswerStore {
  Future<HealthAnswer> load();

  Future<void> save(HealthAnswer answer);
}

/// For this session only: tests, and a phone with nowhere to keep it.
class InMemoryHealthAnswer implements HealthAnswerStore {
  InMemoryHealthAnswer([this.answer = HealthAnswer.unasked]);

  HealthAnswer answer;

  @override
  Future<HealthAnswer> load() async => answer;

  @override
  Future<void> save(HealthAnswer answer) async => this.answer = answer;
}

/// Asking for Health: whether to, what was said, and going on to iOS.
///
/// Only an iPhone has one. Everywhere else it is null, and with it goes the
/// question and the row in Settings. Nothing here throws.
class HealthAccess {
  HealthAccess({
    required Future<bool> Function() isAvailable,
    required WorkoutWarmUp warmUp,
    required HealthAnswerStore store,
  }) : _isAvailable = isAvailable,
       _warmUp = warmUp,
       _store = store;

  final Future<bool> Function() _isAvailable;
  final WorkoutWarmUp _warmUp;
  final HealthAnswerStore _store;

  /// Held as well as stored, so a phone that will not store it is still asked
  /// only once.
  HealthAnswer? _answer;

  /// Whether this phone can run a live workout: iOS 26 or later, with Health.
  Future<bool> available() async {
    try {
      return await _isAvailable().timeout(const Duration(seconds: 2));
    } on Object {
      return false;
    }
  }

  Future<HealthAnswer> answer() async => _answer ??= await _store.load();

  /// Whether iOS's own question has been reached, which is when a session
  /// starts having a workout beside it.
  Future<bool> asked() async => await answer() == HealthAnswer.asked;

  /// Puts the question by calling [show], if it has never been put, before the
  /// session about to start. True once that session may. [show] answers false
  /// when there was no screen left to put it on, and it is put next time.
  ///
  /// False while another start is being asked: that one goes on, and a second
  /// press on a slow phone does not put the question twice.
  Future<bool> askFirst(Future<bool> Function() show) async {
    if (_asking) return false;
    _asking = true;
    try {
      if (await answer() == HealthAnswer.unasked && await available()) {
        // Left without either button: a not now.
        if (await show() && await answer() == HealthAnswer.unasked) {
          await notNow();
        }
      }
      return true;
    } finally {
      _asking = false;
    }
  }

  bool _asking = false;

  Future<void> notNow() => _keep(HealthAnswer.notNow);

  /// Goes on to iOS's question and waits for it to be answered.
  Future<void> connect() async {
    await _warmUp.ask();
    await _keep(HealthAnswer.asked);
  }

  Future<void> _keep(HealthAnswer answer) async {
    _answer = answer;
    await _store.save(answer);
  }
}
