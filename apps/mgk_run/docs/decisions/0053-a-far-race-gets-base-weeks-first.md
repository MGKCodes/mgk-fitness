# 0053 — A far race gets base weeks first

**Status:** Accepted, 2026-12-23. Run 2.0.0.

## Context

The app accepts a race up to two years off. A plan could have 24 weeks at most.
A race further off than that was refused by the validator, because a 24-week
plan cannot end in its race week, and the reveal screen then told the runner to
pick a *later* race: every refusal about race day was read as "too close". A
goal changed through the coach just failed to save. Found on 23 December 2026
with a marathon on 26 September 2027.

## Decision

**A race more than 24 weeks off gets easy base weeks first, then the 24-week
build, timed to end in race week.** The owner's ruling.

- **The build is the plan a race 24 weeks off gets**, week for week. Whatever is
  left before it is base.
- **The base holds what the runner runs now.** It does not climb. The build's
  first week is set to the runner's current volume, and a base that climbed
  would have to drop back before the build could begin.
- **It has the builder's down weeks**, at the same 70%, counted back from the
  build. The build opens with four full weeks, the most the validator allows in
  a row, so the last base week is always a down week, then every fourth before
  it.
- **A plan of 25 weeks** has one base week, which has to be a down week and also
  week 1, which must stay within 20% of what the runner runs. It is 85%.
- **Base weeks are easy, recovery and long runs only.** `SkeletonWeek.easyOnly`
  marks them. The builder and a refit put nothing hard in one, and the validator
  refuses it in a generated week (`quality_in_base_week`). A runner who asks the
  coach for something quicker in one is allowed it.
- **`easyOnly` is not stored.** When a plan is loaded, a race plan's weeks before
  its last 24 are base weeks only if they are the ones the builder makes for that
  plan's profile (`markBaseWeeks`). The length alone does not say: before 2.0.0
  the model could lay out a plan of any length, and a saved one keeps its quality
  sessions. No column was added. What the builder puts in a base week therefore
  cannot change without losing the flag on plans already saved.
- **The arc of a far race is laid out in Dart, and the model is not asked.** Its
  instructions describe one block of 8 to 20 weeks, and its answer is limited to
  4,096 tokens, which two years of weeks do not fit. The model still writes the
  sessions of each week, and is told a base week has no quality sessions.
- **The first week's sessions are asked for before the plan is saved.** The
  server is what refuses a runner with no subscription, and laying out the arc
  no longer asks it.
- **"Too close" is said only of a race that is.** The validator adds
  `plan_length` when the race left room for a plan, and the reveal screen does
  not call that too close.

## Cost

A runner two years out sees up to 81 weeks of the same distance. The plan does
not know they will have changed by then. Building it again starts from what they
run at that point.

The base does not prepare anybody for a harder build. It keeps them where they
are until the build starts.

## Disconfirming condition

Runners with a far race asking the coach for more in the base weeks, or building
the plan again to get it. Then the base should climb and the build should start
from where it ends, which changes the 24-week build too.
