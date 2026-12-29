# Architecture Decision Records — Lift

An ADR captures a significant decision, the context that forced it, and the
consequences we accept. They are immutable once accepted — if a decision
changes, add a new ADR that supersedes the old one rather than editing history.

## Format

Each record uses: **Status · Context · Decision · Consequences.**

## Index

| # | Decision | Status |
|---|---|---|
| [0001](0001-liftio-is-replaced-not-relaunched.md) | Liftio is replaced, not relaunched | Accepted |
| [0002](0002-a-coach-conversation-is-a-session.md) | A coach conversation is a session, bounded by silence | Accepted |
| [0003](0003-exercise-illustrations-are-cc-by-sa.md) | The exercise illustrations are CC BY-SA 4.0, not first-party | Accepted |
| [0004](0004-a-best-is-a-weight-lifted.md) | A personal best is a weight lifted, not an estimate | Accepted |
| [0005](0005-a-movement-is-moved-by-holding-it.md) | A movement is moved by holding it, where it sits | Accepted |
| [0006](0006-lift-opens-with-a-walkthrough.md) | Lift opens with a welcome and a walkthrough over the real app, once | Accepted |
| [0007](0007-a-session-opens-on-reps-first-then-weight.md) | A session opens on one rule: reps first, then weight | Accepted |
| [0008](0008-a-plans-day-is-a-saved-workout.md) | A plan's day is a saved workout | Accepted |
| [0009](0009-once-a-week-is-said-not-refused.md) | A muscle trained once a week is said, not refused | Accepted |
| [0010](0010-a-routine-is-offered-before-a-plan-is-built.md) | A routine is offered before a plan is built | Accepted |
| [0011](0011-the-coach-speaks-first-from-the-apps-own-sums.md) | The coach speaks first, from the app's own sums | Accepted |
| [0012](0012-lift-has-a-look-of-its-own.md) | Lift has a look of its own: the sheet, heavy figures, the bar | Accepted |
| [0013](0013-the-coach-is-a-tab.md) | The coach is a tab | Accepted |
| [0014](0014-how-a-session-felt-tempers-the-next.md) | How a session felt tempers the next one | Accepted |
| [0015](0015-health-figures-stay-on-the-phone.md) | Health figures stay on the phone | Accepted |
| [0016](0016-health-comes-from-a-shared-package.md) | Health comes from a shared package | Accepted |
| [0017](0017-a-workout-belongs-to-a-session-that-is-being-trained.md) | A workout belongs to a session that is being trained | Accepted |

## Decisions that bind Lift but live in Run's set

Run's [`decisions/`](../../../mgk_run/docs/decisions/) is where the shared ones
accumulated first, because Run was documented first rather than because they
belong to it:

- [0005 — AGPL-3.0 with DCO sign-off](../../../mgk_run/docs/decisions/0005-license-agpl.md),
  which [0003](0003-exercise-illustrations-are-cc-by-sa.md) carves an exception
  out of.
- [0025 — A coach conversation is a session, bounded by silence](../../../mgk_run/docs/decisions/0025-a-coach-conversation-is-a-session.md).
- [0030 — The coach is the paid half, on both apps](../../../mgk_run/docs/decisions/0030-the-coach-is-the-paid-half.md).
- [0042 — A screen that leads with its photograph may carry it at strength](../../../mgk_run/docs/decisions/0042-a-screen-that-leads-with-its-photograph.md):
  Sign in, from the redesign's R1. Track was the other screen it was written
  for, until Track was rebuilt on 1 October with the photograph as texture
  ([lift-2.0.0-track.md](../lift-2.0.0-track.md), TR7).
- [0047 — Email first, a code to confirm, and a name on the account](../../../mgk_run/docs/decisions/0047-email-first-a-code-to-confirm-a-name-on-the-account.md):
  how both apps sign people in from Lift 2.0.1 and Run 1.0.2, and the account
  name both apps show. Not in 2.0.0.
