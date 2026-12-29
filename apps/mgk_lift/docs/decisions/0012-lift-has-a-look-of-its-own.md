# 0012 — Lift has a look of its own: the sheet, heavy figures, the bar

**Status:** Accepted (2026-12-24)

## Context

Run 2.0.0 gave the suite a new look, direction F: a thin numeral over ruled
tables, pill buttons, photographs at strength. Its pieces live in `mgk_ui`
beside the old ones. Lift was drawn in it first, as plates, and Matthew sent
it back on 24 December 2026: "I don't want it to be exact same as run, alter
it more for lift."

Three looks of Lift's own were then drawn (`test/plates/lift_directions.dart`):
heavy type and solid blocks, a loaded bar drawn from the weight, and a session
laid out as a training-log sheet. He asked for the mix of the three, saw it
across nine screens (`test/plates/lift_mix.dart`) and accepted it the same day.

## Decision

**Lift keeps the suite's base and takes three things of its own.**

- **The sheet is the structure.** A session is lifts down and sets across, a
  square to a set (`SetSheet`). The same sheet says the day before it is
  lifted, the session while it is, what was done against last time, a week,
  and a change the coach proposes. A square is an outline when planned,
  filled when done, solid white when it beat last time, ringed when it is the
  set being lifted.
- **The figures are heavy.** The day's name and the figure a screen leads with
  are set in the black cut (`LiftType.hero`, `HeroFigure`). Small labels are
  tracked capitals (`CapLabel`). Buttons are blocks with squared corners and
  their word in capitals (`SlabButton`), and the few figures that sum a
  session up sit in solid tiles (`FigureTile`).
- **The bar is a detail.** On a set of a barbell lift the loaded bar is drawn
  from the weight, with what goes on each side under it (`LoadedBar`,
  `BarLoad`). A lift with no bar shows its form drawing there.

What stays the suite's: the typeface, the greys, the side margin, the icon
tab bar, the coach's mark, the press feel, and nothing set under 13.

The pieces live in `lib/src/design/`, in Lift, not in `mgk_ui`: they are
Lift's, and Run does not draw with them.

## Consequences

- Lift and Run no longer look like one app in two colours. What says they are
  one suite is the base, not the layout.
- Lift's screens are rebuilt on these pieces one at a time
  ([lift-3.0.0.md](../lift-3.0.0.md)). Until the last one is done, old and new
  screens ship in the same build of `develop`, so nothing is submitted in
  between.
- `BarLoad` assumes a 20 kg or 45 lb bar and says so under the drawing. A
  lifter on another bar reads plates that are not theirs until the bar's
  weight can be set.
- A sheet whose squares do not fit beside the name (six sets, a narrow phone,
  large text) stands every lift's squares on a row of their own. It is one
  rule for the whole sheet, so the lifts still line up with each other.
- The plates of the three looks and of Run's direction F stay in
  `test/plates/` as the record of what was chosen between.
