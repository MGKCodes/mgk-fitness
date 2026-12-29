import 'package:shared_preferences/shared_preferences.dart';

import '../domain/health_access.dart';

/// Whether the Health question has been asked, on this device.
///
/// The same shape as `LocalCoachPreference`. This phone's and not the
/// account's, because the permission iOS keeps is this phone's too.
class LocalHealthAnswer implements HealthAnswerStore {
  LocalHealthAnswer({SharedPreferences? prefs}) : _explicit = prefs;

  static const String _key = 'health.answer';

  final SharedPreferences? _explicit;

  Future<SharedPreferences?> get _prefs async {
    if (_explicit != null) return _explicit;
    try {
      return await SharedPreferences.getInstance();
    } on Object {
      return null;
    }
  }

  @override
  Future<HealthAnswer> load() async {
    final prefs = await _prefs;
    return switch (prefs?.getString(_key)) {
      'not_now' => HealthAnswer.notNow,
      'asked' => HealthAnswer.asked,
      _ => HealthAnswer.unasked,
    };
  }

  @override
  Future<void> save(HealthAnswer answer) async {
    final prefs = await _prefs;
    await prefs?.setString(_key, switch (answer) {
      HealthAnswer.unasked => 'unasked',
      HealthAnswer.notNow => 'not_now',
      HealthAnswer.asked => 'asked',
    });
  }
}
