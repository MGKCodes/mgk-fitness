import 'figure_check.dart';

/// The words the coach writes on Run's own screens: the review of a finished
/// run, a line on Today, a line on Plan, and the check-in when a week ends.
///
/// The wire shape and the rules are the server's: "The words on Run's screens"
/// in `supabase/functions/coach/README.md`. Nothing here reaches a network or a
/// database.
enum ScreenSurface {
  runReview('run_review'),
  todayLine('today_line'),
  planLine('plan_line'),
  checkIn('check_in');

  const ScreenSurface(this.wire);

  /// Its name in a request, and in the table the answers are kept in.
  final String wire;
}

/// The most characters each field may hold. **The server refuses a longer one
/// rather than cutting it**, so the app cuts, between sentences.
abstract final class ScreenRoom {
  static const int facts = 1500;
  static const int splits = 2000;
  static const int effort = 200;
  static const int session = 800;
  static const int recent = 1500;
  static const int week = 3000;

  // And coming back.
  static const int headline = 60;
  static const int line = 200;
  static const int detail = line * 2 + 1;
  static const int checkIn = 700;
}

/// What one call sends, already prose.
class ScreenRequest {
  const ScreenRequest(this.surface, this.fields);

  final ScreenSurface surface;

  /// The surface's own fields and nothing else. A field that is not in the
  /// contract is a `400`, so there is nowhere to put a name, a note, a route or
  /// a heart rate.
  final Map<String, String> fields;

  /// Whether the runner is sent on to a week that can be changed.
  bool get hasNextWeek => fields.containsKey('next_week');
}

/// What the coach wrote, once it has been checked.
class ScreenWords {
  const ScreenWords({
    this.headline,
    required this.text,
    this.offerChange = false,
  });

  /// Only the review of a run has one.
  final String? headline;

  /// The review's two sentences, the line, or the check-in.
  final String text;

  /// Whether to show the way to change the week ahead. Never true unless that
  /// week was sent.
  final bool offerChange;

  @override
  bool operator ==(Object other) =>
      other is ScreenWords &&
      other.headline == headline &&
      other.text == text &&
      other.offerChange == offerChange;

  @override
  int get hashCode => Object.hash(headline, text, offerChange);
}

/// The server's answer to [request] as words that may be shown, or null when
/// any of it may not.
///
/// The shape and the lengths are held here as well as there, because a screen
/// is laid out for them. The figures are held only here ([figuresWereSent]).
ScreenWords? screenWordsFrom(ScreenRequest request, Object? data) {
  if (data is! Map) return null;
  String? part(String key, int most) {
    final value = data[key];
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty || text.length > most ? null : text;
  }

  final String? headline;
  final String? text;
  switch (request.surface) {
    case ScreenSurface.runReview:
      headline = part('headline', ScreenRoom.headline);
      text = part('detail', ScreenRoom.detail);
      if (headline == null) return null;
    case ScreenSurface.todayLine || ScreenSurface.planLine:
      headline = null;
      text = part('line', ScreenRoom.line);
    case ScreenSurface.checkIn:
      headline = null;
      text = part('text', ScreenRoom.checkIn);
  }
  if (text == null) return null;
  if (!figuresWereSent(
    sent: request.fields.values,
    answer: <String>[?headline, text],
  )) {
    return null;
  }
  return ScreenWords(
    headline: headline,
    text: text,
    offerChange: request.hasNextWeek && data['offer_change'] == true,
  );
}
