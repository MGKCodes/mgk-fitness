# Lift 3.0.0

One large update: Lift's own look on every screen, the coach as a tab, and
heart rate and calories from the phone's health store. No 2.0.2 in between.

What was ruled, and when:

| Ruling | Where it is written |
|---|---|
| One progression rule: reps first, then weight | [0007](decisions/0007-a-session-opens-on-reps-first-then-weight.md) |
| A plan's day is a saved workout | [0008](decisions/0008-a-plans-day-is-a-saved-workout.md), [0009](decisions/0009-once-a-week-is-said-not-refused.md), [0010](decisions/0010-a-routine-is-offered-before-a-plan-is-built.md) |
| The coach speaks first | [0011](decisions/0011-the-coach-speaks-first-from-the-apps-own-sums.md) |
| Lift's own look: the sheet, heavy figures, the bar | [0012](decisions/0012-lift-has-a-look-of-its-own.md) |
| Four tabs, the coach one of them | [0013](decisions/0013-the-coach-is-a-tab.md) |
| Health figures stay on the phone and the coach does not see them | 24 December 2026, to be written with H1 |
| "How did it feel?" after a session adjusts the next | [0014](decisions/0014-how-a-session-felt-tempers-the-next.md) |

## The picture to build to

`test/plates/lift_mix.dart` draws the nine screens that were accepted. Run it
from `apps/mgk_lift` and read the PNGs in `plates/`:

    flutter test test/plates/lift_mix.dart

Those are drawings with typed figures. A real screen matches their layout and
weight, and departs from them wherever the real screen has more to say than
the drawing did: more sets, a longer name, an empty state, an error.

## The pieces

In `lib/src/design/` (`design.dart` exports them). Drawn from the real widgets
by `test/plates/lift_pieces.dart`.

| Piece | For |
|---|---|
| `LiftType`, `CapLabel`, `HeroFigure` | Type: the black cut, tracked capitals, the leading figure |
| `SetSheet`, `SheetLine`, `SheetSquare` | A session as lifts down and sets across |
| `SlabButton` | The button. One filled to a screen |
| `FigureTile`, `MoveChip` | The figures that sum a session up, and the mark that says a lift moved |
| `CoachFrame` | The coach's line, opening the conversation |
| `LoadedBar`, with `BarLoad` in `tracking/domain` | The bar as it has to be loaded |

From `mgk_ui`, unchanged: `IconTabBar`, `CoachBadge`, `PhotoGround`,
`PressScale`, `AppColors`, `AppSpacing`.

## The pieces of work

One at a time, each on the branch `lift/3.0.0`, each with plates of the real
screen.

| | Piece | State |
|---|---|---|
| L0 | The design pieces | Done |
| L1 | The shell: four tabs, the coach as one, the walkthrough's steps | Done |
| L2 | Today | Done |
| L3 | A set, and the rest between sets | Done |
| L4 | Finished, with "How did it feel?" | Done |
| L5 | Plan | Done |
| L6 | Coach: the conversation, and a proposed change as rows of the sheet | Done, but for a proposed change in the conversation, which needs the coach function |
| L7 | You | Done, but for health, which is H1 |
| L8 | The screens behind those: workouts, history, a movement, settings, sign in, the sales screen | History, a lift's stats, workouts, adding a lift, finishing, and the plan's screens (the plans on offer, the questions, the week's editor, swapping a lift), settings, the account, its name, credits, sign in, the welcome, the medical disclaimer, the sales screen, the legal documents and deleting an account done; photos, the menus inside a session and the confirm dialogs left. The steps of signing in, the sales screen's cards and the deletion choice are drawn in mgk_ui and take only Lift's type, fields and buttons |
| H1 | Health: the ask, and what is read | |
| H2 | Heart rate in a session, and the workout saved to Health | |

## Rules for whoever builds a piece

1. **Nothing is lost.** Everything a screen does today it still does, or the
   report says what went and why. Read the screen and its tests before
   changing either.
2. **Tests move with the screen.** A test that pinned the old layout is
   rewritten for the new one. A test that pins behaviour stays. No test is
   deleted to make a run pass.
3. **Narrow and large.** Every rebuilt screen is tested at 320 by 568 and at
   twice the text size, with no overflow.
4. **Nothing under 13**, and `LiftType` for type.
5. **Plates of the real screen**, in `test/plates/`, in a file not named
   `*_test.dart`, with figures from fixtures. Look at every one.
6. **Lift only.** Not `packages/`, not `supabase/`, not `apps/mgk_run`, not
   `tool/screen_board.json`.
7. **One Flutter command at a time**, and only the test files touched:
   `flutter test --no-pub -j 2 <files>`. The whole suite is run once, at the
   end of a piece, by the lead.
8. Flutter 3.50.4: `export PATH="/c/dev/flutter-3.50.4/bin:$PATH"`.
9. Plain words on screen. No dashes used as punctuation.
