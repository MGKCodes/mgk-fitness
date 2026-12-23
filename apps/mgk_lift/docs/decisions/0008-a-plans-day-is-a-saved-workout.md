# 0008 — A plan's day is a saved workout

**Status:** Accepted (2026-12-22)

## Context

Lift held two things that both said what a lifter does on a day, and nothing
joined them.

**A saved workout** is the lifter's: a name, movements, sets and a rep target.
It has an editor, a session started from it knows where it came from, and
Finish offers to save what changed back to it.

**A plan** was the coach's: a week of days, each a list of slots in
`lift.plan_slots`. It could be replaced whole by answering the coach's
questions again, and in no other way. Swap on the plan screen was never wired
up, a swap made in a session was not written back, and nothing a lifter
changed while training reached the plan.

The lifter who used the app most trained Push, Pull and Legs from three saved
workouts, twenty sessions in twenty-one, while Plan showed an Upper / Lower
week of which he had done one movement. His words, 2026-12-22: the split the
coach makes "is a bit abstract to what I actually do and then it doesn't
integrate very well when I try to change it". His ruling the same day: a plan
becomes his saved workouts placed on days, one thing instead of two.

## Decision

**A day of a plan points at a saved workout, and the plan is the week.**

- `StandingPlan.workoutIds` holds the saved workout behind each training day.
  What is in the day is what is in the workout, read each time
  (`planWithWorkouts`), so editing a workout edits the day with nothing
  written to the plan.
- **The plan's own editor decides one thing: which workout falls on which
  day.** *Change your week* on Plan, and *Use my own workouts* where there is
  no plan. It asks no questions and makes no AI request.
- **A day is edited in the workout editor.** *Edit Push* on Plan opens it.
- **A session started from the day is a session started from the workout**:
  it carries the workout's id, opens on the rule in
  [0007](0007-a-session-opens-on-reps-first-then-weight.md), and Finish
  offers to save what changed back, which is now to the plan.
- **A coach's day becomes a workout when the lifter edits it, and not
  before.** Until then it keeps its own slots and can still be moved to
  another day. Building a plan does not fill the lifter's workouts with five
  the coach named.
- **The same days are the same plan.** Moving a coach's days, or making one
  the lifter's own, keeps the plan's name and the coach's reason for it. A
  week of other days is a new plan and shows neither.

## Consequences

- **`lift.plans` gains `day_workouts`** and `replace_plan` writes it
  (`20261223000536_lift_plan_days_are_workouts.sql`, applied 2026-12-23). The
  function before it refused any plan saved without an intake, so a week
  made by hand could not have been saved at all.
- **`plan_slots` is still written**, as each day stood when the week was
  saved, because Lift 2.0.1 on the stores and the coach function both read a
  plan from it. It goes stale when a workout is edited afterwards. The app
  does not read it for a day that has a workout; an older build and the coach
  do, until the coach is taught to read the workouts behind the days.
- **What the lifter told the coach carries forward** when a week is saved
  with no intake of its own: goal, equipment, injuries.
- **A role and a main-lift mark belong to a coach's slot, and a saved workout
  has neither.** A movement the plan already held keeps what the coach gave
  it; one the lifter adds takes its muscle group as its role and is never a
  main lift. Only "gone stale" reads the mark, and only for accessories, so a
  movement the lifter adds can be called stale where a coach's main lift
  cannot.
- **A workout with no rep target shows as sets alone** ("3 sets"), and is
  mirrored to `plan_slots` as the table's default of ten, which nothing in
  this build reads.
- **A deleted workout leaves its day** as it was when the week was saved, and
  the day starts the way a coach's day does.
- **Plan is still a subscriber's tab.** A week made by hand uses no coaching,
  so whether it should need a subscription is open.
- The coach's builder being shown the saved workouts and offering to keep,
  change or replace them is
  [0010](0010-a-routine-is-offered-before-a-plan-is-built.md).
- Not done: the coach reading a plan's workouts instead of its slots.
