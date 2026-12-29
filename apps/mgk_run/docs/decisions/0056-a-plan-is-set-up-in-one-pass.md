# 0056 — A plan is set up in one pass

**Status:** Accepted, 2026-12-23. Run 2.0.0.
**Supersedes in part:** [0018](0018-onboarding-opens-as-a-conversation.md) and
[0019](0019-onboarding-is-two-moments.md), where the conversation ends in an
editable form.

## Context

Setting up a plan was two passes over the same answers. The runner told the
coach everything, and then met a form with every field filled in, to be read,
checked and corrected line by line. A wrong reading of the third answer was
found after the eighth, on another screen, with the words that caused it gone.
A refused race was found there too, after every other question had been answered.

The form was there for a good reason: the model reads the answers, and it will
sometimes read one wrong. The check has to stay. The second pass does not.

## Decision

**Each answer is confirmed where it is given, and the last page is a summary.**

- **What was understood is shown in the conversation**, under the message it was
  read from, as ruled lines. Pressing a line opens that one answer and nothing
  else. It is said aloud to a screen reader.
- **A problem is said as soon as it is heard.** A race under six weeks off is
  refused under the answer that gave it, with both ways on: change the race, or
  build without one.
- **The last page is a table of what the plan is built from**, and one button.
  A line opens the same small sheet as it does in the conversation. There is no
  form.
- **An answer the runner put right stays right.** The model gives every field it
  has read on every turn, so a corrected one would come back wrong with the next
  message. The app keeps the runner's own value until the model reads something
  it has not read before. A runner who corrects a line and then types the first
  value again has to press the line to go back to it.
- **What a plan is built from has not changed.** The same answers are required,
  the same limits hold, and the same profile goes to the same builder and is
  saved at the same moment. `the_same_answers_make_the_same_plan_test.dart` holds
  the old form, kept under `test/`, against the summary.

## Alternatives

- **Drop the summary and build after the last answer.** The runner should see
  everything the plan rests on once, together, before it is built. The coach's
  prompt also ends by sending them to the next screen to look it over.
- **Put the summary in the conversation.** That needs the prompt's closing line
  changed, which is a server change, and saves one press.
- **Tell the model about each correction.** More to send, and the model could
  still read the old message again.

## Consequences

- The form's screen is gone. Setup has the same number of screens, and the last
  one is read, not filled in.
- When the coach stops asking early, the lines still missing are marked on the
  summary, which opens at the first of them.
- A race the form accepted and the builder then refused, because it had been
  heard as a routine, is now refused one screen sooner. That is the only
  difference in what is accepted.
- Whether a real model's readings fit the correction rule has been tested only
  against scripted replies.

## Amended 2026-12-29: three answers can be tapped

Every answer was typed. A race distance is one of four things, race day is a day
on a calendar and the days of a week are seven, and the days were the answer
most often read wrong. So under a question the coach says it asked, the ways to
answer it stand over the field: four distances, a calendar, the seven days.

- **The coach says which question it asked**, in an `asking` field, by the names
  the app already sends in `missing`. Only an app that sends
  `ready_answers: true` is asked to: a build in the stores gets the intake it
  always got, held by `old_surfaces_test.ts`. Lift's intake does the same.
- **A tap is an answer in the conversation**, in words, as if typed, so the
  coach reads it and moves on.
- **What goes into the plan is what was tapped.** The coach's reading of those
  words is not taken for that answer on that turn, and afterwards the answer is
  kept as one the runner put right is.
- **Typing still answers everything.** The buttons give way to the keyboard. A
  coach that does not say what it asked leaves only the field.
- **A week's distance, the longest run and a recent race stay typed.** They are
  figures. There is no "I have not got one" for a recent race: a plan toward a
  distance still requires one.
- Tested against scripted replies only. Whether a real model names its question
  reliably is found out on a phone.
