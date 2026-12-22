# 0007 — A session opens on one rule: reps first, then weight

**Status:** Accepted (2026-12-22)

## Context

A session was given its numbers in two ways, and neither learned much.

**From a saved workout** it copied last time set for set
([lift-2.0.0-logging-rework.md](../lift-2.0.0-logging-rework.md), `seedSets`).
A weight moved only when the lifter moved it, and a set that went badly was
handed back as the plan. In four months of one real log a dumbbell incline
press opened at 30 kg for ten, ten and four, session after session, because
four was what the third set had got the time before. Of 89 times a lift was
repeated, 44 repeated the session before exactly.

**From a coach's plan** it added an increment whenever the heaviest set beat
the heaviest set before it (`SessionPrescription.target`, by `TopSet.beats`
from [0004](0004-a-best-is-a-weight-lifted.md)). Heavier for fewer reps beats
lighter for more, so missing the reps at a new weight earned another increase,
and the slot's own rep target was never looked at.

Most people who log train from saved workouts, so most sessions never
progressed at all.

Matthew's rulings, 2026-12-22: one rule for both; every set opens at one
weight; a jump of more than a tenth of the weight is earned with two more reps
on every set; a movement not done for four weeks comes back a step lighter.

## Decision

**Both paths ask `Progression.next`, and it is reps first, then weight.**

- A movement has a number of sets and a rep target. **The weight goes up one
  step when every set reached the target**, and holds until then.
- **A step of more than 10% needs every set two reps over the target first.**
  The next dumbbell up from 9 kg is 11% heavier.
- **The weight comes down a step** when the first set fell two or more short
  of the target two sessions running at that weight, or when the movement has
  not been done for four weeks.
- **Every set opens at the working weight**, which is the weight most of last
  time's sets were done at. A set that dipped is not next time's prescription.
- **The target is the workout's or the plan's.** Where a saved workout names
  none, it is the reps the lifter usually opens the movement with.
- **A step is the lifter's own**: the next weight they have used on the
  movement, else the size of their last step, else a default by equipment.
  On plates and dumbbells it is never bigger than the default.
- **Under the movement's name the session says why**: "Up to 32 kg. You got
  all 3 sets of 10 at 30 kg."

The model is not involved. The coach prescribes sets and reps when it builds a
plan; a weight is never the model's.

## Consequences

- **A saved workout no longer opens as last time.** It opens as what last time
  earns, and the lifter can still type anything. What they actually did is
  what next time is worked out from.
- **No rule for adding weight has been tested in a trial**
  (`supabase/knowledge/claims/c17-when-to-add-weight.md`). This is a
  convention, chosen because adding reps at a fixed weight does about as well
  as adding weight (c5) and because it stops the weight running ahead of the
  lifter. If a tested rule turns up, this follows it.
- **A per-set shape is lost.** Somebody who pyramids on purpose (60, 70, 80)
  gets three sets at the middle weight, and has to retype it. If that turns
  out to be common, a workout needs to be able to say so.
- **A changed rep target is not converted.** Somebody who moves a workout from
  tens to fives keeps last time's weight until they change it.
- **A movement added by hand in a session still opens as last time**, and says
  nothing under its name.
- `MovementSlot.lastTopKg` and `sessionsAtSameTop` are still what the plan
  screen shows ("last time 90 kg × 5", "not moved in N sessions"). They no
  longer decide a weight.
