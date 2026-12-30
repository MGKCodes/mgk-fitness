/// What making a plan is made of, in the order it is done.
///
/// `PlanRepository.create` is the one wait the app asks a runner to sit
/// through, and it can be a long one: the model lays out the weeks, then the
/// first week's sessions are written, then the week after's. These are those
/// three things and nothing more, so the screen that waits can say which is
/// being done without making anything up.
///
/// There is deliberately no step for "checking" or "saving": both are done on
/// the phone in the time it takes to draw a frame, and naming them would be
/// padding the count.
enum PlanBuildStep {
  /// The weeks laid out: how many, how far each, where the long runs fall.
  outline,

  /// The sessions of the week the plan opens on.
  firstWeek,

  /// The sessions of the week after, which is as far ahead as a plan is
  /// written out before it is saved.
  weekAfter;

  /// Where this comes in the count, from one.
  int get number => index + 1;
}
