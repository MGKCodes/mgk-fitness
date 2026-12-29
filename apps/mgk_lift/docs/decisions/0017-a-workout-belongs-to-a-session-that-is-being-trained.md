# 0017 — A workout belongs to a session that is being trained

**Status:** Accepted (2026-12-29). Matthew ruled it as written here, and took
the second button off Lift's own question the same day.

## Context

On iOS 26 a workout runs in Health beside a Lift session, and that is where
heart rate and calories come from ([0015](0015-health-figures-stay-on-the-phone.md),
[0016](0016-health-comes-from-a-shared-package.md)). It keeps the sensor and
the phone awake for as long as it runs.

A run ends when the runner stops. A lift session does not end by itself: it can
be left open over dinner or overnight, and it can be opened again after the app
was closed, which ends the workout and loses what it had measured.

## Decision

- **The workout starts with the session and ends with it.** Rest between sets
  is part of it. Finishing keeps its figures and discarding throws them away.
  The practice set in the walkthrough has none.
- **A session opened again after the app was closed has no figures.** The
  workout iOS kept alive is ended at launch and not saved. No second workout is
  started for that session. An average over the last ten minutes of an hour
  would be shown as the session's, and it is not.
- **Sixty minutes with no set logged ends the workout.** Its figures are kept
  for when the session is finished, the heart is not shown for the rest of that
  session, and nothing is started again.
- **No workout runs for a lifter who has not been through the Health
  question.** Lift's own page before it has one button, *Continue*, and no
  other way off it. Saying no is done on the sheet iOS puts up, where every
  line can be left off. App Review has turned an app down for a way out on a
  page shown before a permission question (guideline 5.1.1), and Lift has been
  turned down over one word before.

## Consequences

- After a forgotten hour, the figures cover that hour too, so the average and
  the calories read as a session that was partly spent sitting down.
- Those figures are held in memory. If iOS closes the app before Finish, they
  are lost, as any open session's are.
- A session thrown away after its workout was ended for the hour leaves that
  workout in Health. It was already saved, and the app cannot take it back. The
  lifter can delete it in the Health app.
- Somebody who turns Health on in the middle of a session is measured from the
  next one.

## What would change it

A session that can be paused, or a way to take a workout back up after the app
was closed with what it had measured before.
