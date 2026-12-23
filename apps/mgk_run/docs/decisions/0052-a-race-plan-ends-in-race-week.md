# 0052 — A race plan ends in race week

**Status:** Accepted, 2026-12-23. Run 2.0.0. Supersedes in part
[ADR-0034](0034-a-plan-starts-on-the-coming-monday.md): how a plan's weeks are
counted. Where it starts has not changed.

## Context

ADR-0034 moved a plan's start to the coming Monday. The number of weeks was
still counted from the day the plan was built, `floor(days to race / 7)`. The
two only agree when the plan is built on the race's own weekday or an earlier
one, and never on a Monday. The rest of the time, 28 of the 49 pairs of
weekdays, the plan ended the week before the race.

Found on 23 December 2026. Built on Monday 28 December for a race on Sunday 28
March, a plan had 12 weeks and ended on 21 March. The Plan tab had no race day,
and the last week, with its long run, stayed on screen through race week. The
race week rule ([ADR-0044](0044-race-week-is-a-week-of-its-own.md)) never ran,
because no week held the race.

The validator let it through on purpose. It allowed the race to fall one week
either side of the last week, and called the difference a rounding gap.

## Decision

**Weeks are counted from the Monday the plan starts on, and the last week is the
one that holds race day.** The owner's ruling.

- **One function counts them**, `planWeeksTo` in `stored_plan.dart`: whole weeks
  from the start Monday to the race, plus the race's own week, in calendar days.
  The builder, the validator, the confirmation screen and the coach's goal
  change all ask it.
- **The validator allows no gap.** A new plan whose last week does not hold the
  race is refused (`race_day_outside_final_week`). When there was room for a
  plan and only its length is wrong, it also says how many weeks there should
  be (`plan_length`).
- **A plan the model lays out is held to the same count while the model can still
  correct it.** Before, a wrong length was only checked when the plan was
  stored, when there is no second try. The request now carries the start date
  and the number of weeks, and the server's instructions say to keep to them.
- **The screens still ask for six full weeks before race week.** The race must be
  at least 42 days after the start Monday, as before. The confirmation screen and
  the coach's goal change refuse anything nearer.
- **The builder and the validator take one week less**, 35 days, which is a plan
  of six weeks with race week as the last. A goal offered on a Monday and
  confirmed on the Tuesday starts a week later than it was offered for, and it
  still has to build.
- **Plans already saved stay as they are.** The rule is asked only where a new
  plan is made. Loading, adjusting and restoring never go through it.

## Cost

New race plans are a week longer than they would have been for those 28 pairs.

A runner already on a short plan keeps it. Home says "Race day" on the day,
because it reads the race's date. The Plan tab stays on the last week, with last
week's dates and its long run, through race week. Building the plan again fixes
it.

A race on a Monday or Tuesday still leaves an empty last week (ADR-0044).

## Disconfirming condition

Model plans falling back to the Dart builder far more often than before, for
`plan_length`, although the instructions state the length. Then the arc should be
laid out in Dart for every race, as it is for a far one.
