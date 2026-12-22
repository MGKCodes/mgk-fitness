# 0009 — A muscle trained once a week is said, not refused

**Status:** Accepted (2026-12-22)

## Context

`PlanShape` refused any plan that trained a muscle on one day when that
muscle got eight or more sets a week, and sent the plan back to the coach to
fix. The rule rested on claim c3, which is reasoning and not a result, and
said of itself that it "rejects otherwise fine plans" and is "the first thing
to revisit if anybody complains".

It refused push, pull and legs on three days, the app's own starter included.
So the coach could not build the split the app's busiest lifter trains, and
[0008](0008-a-plans-day-is-a-saved-workout.md) lets a lifter make exactly
that week by hand. Matthew's ruling, 2026-12-22: it becomes a note the coach
explains, not a rejection.

## Decision

- **`PlanShape.violations` no longer reports it.** Nothing is retried or
  refused for training a muscle once a week.
- **`PlanShape.notes` says it to the lifter**, on Plan under *Worth knowing*,
  when one muscle gets twelve or more sets on its only day (twenty-four for
  Legs, which is four muscles under one name). Twelve is c3's own figure;
  eight flagged every three-day split there is.
- **The coach is asked for its reason.** The plan prompt no longer lists two
  days as a checked rule. It says two days is usually better, that it is a
  judgement, and that a muscle given its whole week on one day is to be
  mentioned in the reply with why.

## Consequences

- The coach can hand a lifter push / pull / legs on three days.
- The other checks stand: real movements, sets and reps in range, the weekly
  cap, nothing hard on back-to-back days.
- The note is the app's, worked out from the plan. It is the same for a week
  made by hand and one the coach built.
- Not checked against the live model: the probe key had expired.
