# 0011 — The coach speaks first, from the app's own sums

**Status:** Accepted (2026-12-23)

## Context

The coach waited behind its mark to be asked, and was not asked. Matthew,
2026-12-22: "the AI coach I haven't really been using, it doesn't integrate
very well with the static code. It needs to be much more integrated throughout
the whole app, supply relevant use cases like offering when to improve." He
ruled the same day that it should speak first at fixed moments worked out by
the app, on Track and on the session summary, to subscribers only.

The app already decides the things worth saying. `Progression.next`
([0007](0007-a-session-opens-on-reps-first-then-weight.md)) knows a weight goes up
today; `SlotHistory` knows a lift has not moved in three sessions. Both were
said only inside the session or on the Plan tab, and never in the coach's
voice.

## Decision

**Before a planned session and after a finished one, the app works out at most
one note and shows it as the coach's.** `CoachNotes.before` and
`CoachNotes.after`, drawn by `CoachNoteBlock`: under the buttons of Track's
Today card, and above the breakdown on the summary.

- **Arithmetic, not a model call.** A note costs no coaching, works with no
  signal, and is tested. Every figure in it is one the lifter can check
  against their own sets, and every weight is `Progression.next`'s, asked the
  way the session asks it, so a note cannot promise a weight the session does
  not open with.
- **One note, chosen in a fixed order:** back after four weeks or more (opens
  a step lighter), a lift that has stopped, a weight coming down, weights
  going up, one or two reps from going up. What needs a decision comes before
  the good news.
- **Most sessions get none.** Every weight holding is the ordinary case.
- **A stall is said at three sessions and at six, and not in between,** and
  not while the later sets are still gaining reps. The count is the Plan
  tab's, so the two cannot disagree. Three is the first point it is a
  pattern; six is where the coach's guidance says an accessory is worth
  replacing; every week would be nagging.
- **A note that is worth talking over carries a question** (a stall, a weight
  coming down, coming back after weeks away), written out in full on the
  button. Tapping it opens the coach and sends that question as the lifter's
  own, in a conversation of its own. That is the only point coaching is
  spent.
- **The question is the lifter's, and complete in itself.** The coach
  function takes no history from the app, on purpose: a client that could say
  what the coach had said could put words in its mouth. So the note is not
  sent as something the coach said. The question needs nothing before it, and
  the coach answers from the same log, with the same count.
- **Set on the page, not typed and withdrawn.** The mark's bubble suits a new
  best said in passing. A note has a weight to load in it and is read twice.
  The bubble still says new bests, to everybody.
- **Subscribers only,** signed in, with the coach switched on. Why a movement
  opens at the weight it does stays on its card in the session, for
  everybody: that is tracking.

## Consequences

- Since 3.0.0 (24 December 2026) Today draws its note in a `CoachFrame`
  between the sheet and the button, the question still written out in full,
  and the summary still uses `CoachNoteBlock`.
- Only a planned day gets a note before it: the app has to know what the
  session will be. Somebody with no plan gets the note after a session and
  none before.
- The note after a session and the note before the next one can say the same
  thing (a stall reached today is still the stall next week). Left so: one is
  the record, the other the reminder, and the question is offered both times.
- Nothing on the server changed, so this needs no deploy.
- Not built: notes at other moments (a missed week, a long gap between
  sessions as a whole, the Plan tab), and a note being answered by the coach
  without being asked. Each of those would be a new ruling.
- The words are the app's. Whether the model's answer to each question is a
  good one has not been checked against the live model.
