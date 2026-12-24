/// The app's tabs, in the order the bar draws them (decision 0013).
///
/// **By name, not by position.** [coach] is absent when there is no coach, or
/// it is switched off, and everything after it then sits one place earlier on
/// the bar. A tab held as a number would become the wrong tab at that moment.
enum LiftTab {
  /// The session you are in, or the one you are about to do.
  today,

  /// What you are working toward: the week.
  plan,

  /// The conversation, or the door to it.
  coach,

  /// What is behind you: the log, the bests, the photos, and Settings.
  you,
}
