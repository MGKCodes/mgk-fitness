# 0010 — A routine is offered before a plan is built

**Status:** Accepted (2026-12-23)

## Context

*Build a plan* asked four questions and saved whatever the coach wrote. The
builder was never shown the lifter's saved workouts, was told nothing about
what to do with a routine, and the lifter had no say between the questions and
the plan. Matthew, 2026-12-22: the builder "needs to see what you do and
offer certain splits"; and on the 23rd, with
[0008](0008-a-plans-day-is-a-saved-workout.md) built: "build the options".

## Decision

**Somebody who already trains from their own workouts is shown three plans
after the questions, and nothing is built or saved until they choose.**

1. **Your routine.** Their saved workouts on the days they gave, worked out by
   the app from the log (`routineWeek`). No coaching request.
2. **Your routine, looked over.** The coach is shown the workouts with their
   sets and reps and told to keep them, changing only what it can give a
   reason for. Asked for on a tap.
3. **Something different.** The coach is told they have their routine already
   and want another way of dividing the same days. Asked for on a tap.

- **A routine is three or more finished sessions from saved workouts in the
  last eight weeks.** Under that there is nothing to keep and the coach
  builds as before, with no options screen.
- **The days are the lifter's habit where every day has one, and their
  rotation in order where any day is new.** Mixing the two put the same
  workout on back-to-back days.
- **The app lists what the coach changed.** Under each day of the second
  option is the difference between the coach's day and the saved workout of
  that name: what is added, dropped, given different sets or reps, or moved.
  The coach's reply gives the reasons; the list does not depend on it.
- **Choosing the second option changes the saved workouts**, and the screen
  says so. Each day named for a workout becomes that workout, changed, and
  the plan points at it. A movement with no rep target keeps none: the coach
  has to write reps for everything, and that is its form and not a decision.
- **Choosing the third leaves the workouts alone.** Its days are the coach's
  own until edited (0008).
- **A coach that cannot answer says so on the card.** The standard week a
  failed build falls back to is for somebody with no plan; here they have
  one, their own.

## Consequences

- A lifter can put their week on Plan from *Build a plan* without spending
  any coaching. It still asks the four questions first, because the days come
  from them and the answers are kept on the plan for the coach.
- `lift_plan` takes `different`, and `CoachPlanner.plan` with it. A function
  from before the flag ignores it and builds from the routine.
- A saved workout's movement that is not in the catalogue cannot be in a
  coach's plan: the coach is told to put the closest one in its place and say
  so, and the app lists it as a drop and an add.
- The options are not kept if the app is closed on that screen. The answers
  to the questions are, until a plan is saved.
- Not checked against the live model: whether it keeps day names exactly,
  which the second option's list depends on. A day it renames is shown as "a
  new day" and changes no workout.
