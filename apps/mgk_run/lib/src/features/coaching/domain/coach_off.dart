import 'coach_subscription.dart';

/// What Run says where the coach would be, to a runner who has not agreed to
/// what it sends: never asked, asked and said no, or agreed to an older
/// question.
///
/// Said once here so that every screen says the same. Each place that says it
/// is also a way back to the question, which opens when it is pressed and at no
/// other time.
abstract final class CoachOff {
  /// Above [rest], as a page's title.
  static const String title = 'Your coach is off until you agree';

  /// Where there is room for one line: the coach's bar on Today, on Plan and on
  /// a run.
  static const String line = '$title.';

  static const String rest =
      'Recording, your log and the plan you have all work without it.';

  static const String statement = '$line $rest';

  /// On the button that opens the question, where a page has one. Says what
  /// pressing it shows, which "Continue" did not.
  static const String action = 'See what is sent';

  /// To somebody who is paying for it, naming the store that bills them.
  static String subscription(BillingStore store) =>
      'Your subscription carries on. You can cancel it in ${store.label}.';
}
