# 0014 — How a session felt tempers the next one

**Status:** Accepted (2026-12-24). Matthew confirmed the rule as built on
2026-12-29.

## Context

[0007](0007-a-session-opens-on-reps-first-then-weight.md) decides the next
session from what was lifted: every set at its reps earns a step. It cannot
tell three sets of eight with some left from three sets of eight with nothing
left. The log holds both as 8, 8, 8, and the only way to say which it was has
been to retype the weight the app opened with.

The accepted drawing of the screen a session ends on asks "How did it feel?".
Matthew ruled on 24 December 2026 that the answer adjusts the next session.

## Decision

**The session is asked once, when it ends: Easy, Fine, Hard or All out.** It is
never required, one answer can be changed for another, and pressing the chosen
one again takes it back.

`Progression.next` reads the answer of the session a lift was last done in, and
**it tempers only a rise that session earned**:

- **All out holds the rise, once.** The same weight and the same reps. "Holding
  60 kg. You got every set, and said it was all out." Getting there again earns
  the rise as usual, unless that session was all out too.
- **Easy takes two steps in place of one.** "Up two steps to 65 kg. You got all
  3 sets of 8 at 60 kg, and said it was easy." Never more than a tenth of the
  weight, which is where 0007 already calls a jump a big one: where two steps
  would pass that, it is one step, and is said as one.
- **Fine, Hard and no answer are the rule as it was.**
- **A weight that did not earn a rise is not changed by any answer.** Reps
  first still rules: a session that felt easy and missed its reps holds.
- **Nor is a weight coming down, or a return after four weeks.** The log
  already says those, and a month-old answer says nothing about today.

It is one rule in one place, so Today, the session's opening sets, the line
under a lift's name and the coach's notes
([0011](0011-the-coach-speaks-first-from-the-apps-own-sums.md)) all follow it.
A held rise has a note of its own, after "goes up" in the order: every set was
got and the weight is staying, and nobody should have to work out why. It is
not counted as a lift that has stopped.

**The answer is kept on the phone and nowhere else.** It is a column on the
session's local row. It is not backed up, not sent to the coach, and setting it
does not mark the session as changed for backup.

## Consequences

- **The answer is lost on a restore to a new phone**, where the plain rule
  applies, and on a second phone signed in to the same account. That stands
  until it is backed up, which needs a column on the server and a line in the
  privacy documents, and is a decision of its own.
- **One answer covers the whole session.** Somebody whose bench was all out and
  whose flyes were easy holds both or neither. Asking per lift would be five
  questions at the end of an hour.
- **Hard changes nothing**, and the screen does not say so. It is there because
  Easy, Fine and All out leave no honest answer for a session that was hard and
  fine to build on.
- **A lifter who says All out every time never goes up** by the rule. That is
  what they are telling it, the line under each lift says why, and the weight
  can still be typed.
- **No trial has tested this rule**, as none has tested 0007's. It is a
  convention with the lifter's own word in it.
- The question is asked only as a session ends. Opened from the log later, the
  session does not ask, and does not show what was said.
