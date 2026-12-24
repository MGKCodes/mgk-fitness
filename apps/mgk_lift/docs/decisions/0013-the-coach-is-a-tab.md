# 0013 — The coach is a tab

**Status:** Accepted (2026-12-24)

## Context

Lift had three tabs, Track, Plan and Profile, and the coach as a mark floating
over all of them that opened a sheet. The sheet was a choice: the coach was
"permanently available, not the thing you came here to do", and a sheet kept
the screen you were on under it.

In use it read as an extra. Matthew, 22 December 2026: "the AI coach I haven't
really been using, it doesn't integrate very well." Decision
[0011](0011-the-coach-speaks-first-from-the-apps-own-sums.md) made the coach
speak first on Track and on the summary. He accepted the next step on 24
December, from the plates: the coach as a place of its own.

## Decision

**Four tabs: Today, Plan, Coach, You.** The floating mark goes.

- **Today** is what Track was: the day's session, as a sheet.
- **Coach** is the conversation, as a tab. A coach line anywhere in the app
  (`CoachFrame`) opens it, with the question already asked when the line
  carries one.
- **You** is what Profile was, and holds progress photos, which no longer
  need a tab or a mark of their own.
- The gates in front of the coach do not change: permission, then the
  disclaimer, then the price ([Run 0030](../../../mgk_run/docs/decisions/0030-the-coach-is-the-paid-half.md)).
  The tab is always there. What it shows depends on where the lifter stands:
  the conversation, or the reason there is not one yet and the way to it.
- With the coach switched off in Settings the tab is absent and there are
  three, as "off means absent, not inert" already ruled for the mark.

## Consequences

- The coach is one tap from anywhere and has room: a proposed change can be
  shown as rows of the sheet with its two answers, which a sheet over another
  screen had no room for.
- Opening the coach from inside a session no longer keeps the session on
  screen under it. The session is still running and one tap back.
- The walkthrough ([0006](0006-lift-opens-with-a-walkthrough.md)) pointed at
  the floating mark and at a Profile tab. Its steps are rewritten for the four
  tabs.
- A lifter who has not bought the coach sees a tab that leads to a price.
  That is the offer said once, in a fixed place, where the mark said it over
  every screen.
