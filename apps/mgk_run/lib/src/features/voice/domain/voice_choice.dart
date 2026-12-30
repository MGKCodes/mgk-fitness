/// Which of the phone's voices the cues are spoken in.
///
/// Left to itself the phone speaks in the voice every iPhone ships with, which
/// is small and sounds like a machine. iOS has better ones, "Enhanced" and
/// "Premium", free and spoken on the phone with no network, but only once the
/// runner has downloaded one in the phone's own settings. Where one is there,
/// the cues use it.
///
/// Answers null to leave the choice to the phone. That is the answer whenever
/// nothing better is installed: the ordinary-quality list also holds the
/// novelty voices (bells, whispers), and the phone's own default is the only
/// one of those safe to pick.
///
/// [voices] is the list as the speech plugin gives it: maps of `name`,
/// `locale` ("en-GB"), `quality` ("default", "enhanced" or "premium") and
/// `identifier`. Anything else in it is passed over.
///
/// [region] is the English the runner's phone is set to ("en-GB"). A voice of
/// that region is taken before a better one from elsewhere: a runner in
/// Britain who hears kilometres read in an American voice has been given a
/// different app.
Map<String, String>? betterVoice(
  Iterable<Object?> voices, {
  required String region,
}) {
  final String wanted = region.replaceAll('_', '-').toLowerCase();
  Map<String, String>? best;
  int bestScore = 0;
  for (final Object? entry in voices) {
    if (entry is! Map) continue;
    final Object? locale = entry['locale'];
    final Object? identifier = entry['identifier'];
    final Object? name = entry['name'];
    if (locale is! String || identifier is! String || identifier.isEmpty) {
      continue;
    }
    final String spoken = locale.replaceAll('_', '-').toLowerCase();
    if (spoken != 'en' && !spoken.startsWith('en-')) continue;
    final int quality = switch (entry['quality']) {
      'premium' => 2,
      'enhanced' => 1,
      _ => 0,
    };
    if (quality == 0) continue;
    final int score = (spoken == wanted ? 10 : 0) + quality;
    final String called = name is String ? name : '';
    // The same answer every time, whatever order the phone lists them in.
    if (score > bestScore ||
        (score == bestScore &&
            best != null &&
            called.compareTo(best['name']!) < 0)) {
      bestScore = score;
      best = <String, String>{
        'name': called,
        'locale': locale,
        'identifier': identifier,
      };
    }
  }
  return best;
}
