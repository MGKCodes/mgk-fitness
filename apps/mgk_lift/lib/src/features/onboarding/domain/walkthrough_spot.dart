/// The controls Lift's walkthrough points at, by name (ADR-0006).
///
/// **Names, not positions.** Each is a `WalkthroughTarget` id on the widget
/// itself, so the walkthrough lights the control where it is drawn today, on
/// this phone, at this text size, and a control that is not drawn is a step
/// that is not shown. A screen that moves a control moves the hole with it;
/// a screen that removes one makes the walkthrough skip a step rather than
/// point at the place it used to be.
///
/// A file of its own so the screens that carry the marks (Today, You, the
/// session) need nothing of the walkthrough but its names.
library;

enum WalkthroughSpot {
  /// Today's one action: *Start a session*, or whatever the day offers
  /// in its place (*Resume session*, *Start session*, *Start a session anyway*).
  start,

  /// Whatever on Today opens *Your workouts*. Usually the same button as
  /// [start], since TR3 took the saved workouts off it and put them behind
  /// it; on a planned day it is *Start something else*. Absent with a
  /// session open, where the button resumes it instead.
  workouts,

  /// The Plan tab, on the bar.
  planTab,

  /// The Coach tab, on the bar. Absent with the coach switched off, or in a
  /// build with no coach.
  coachTab,

  /// The You tab, on the bar.
  youTab,

  /// You's way into Settings.
  settings,

  /// In a session: *Log set*, for the set in hand.
  setTick,

  /// In a session: the rest timer, while it runs.
  rest,

  /// In a session: the swap control of the lift in hand.
  swap,

  /// In a session: the sheet, where a movement is held by its name to be
  /// moved (ADR-0005).
  movement,
}
