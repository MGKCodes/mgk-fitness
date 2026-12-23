# 0051 — The coach is a tab

**Status:** Accepted, 2026-12-22. Run 2.0.0. Supersedes in part
[ADR-0017](0017-the-coach-is-the-entry-point.md) (section 3, where the
conversation lives), [ADR-0033](0033-the-bottom-chrome-floats.md) (the coach
mark stacked above the bar, in Run) and
[ADR-0050](0050-run-tours-the-app-after-the-intro.md) (the tour's step at the
coach's C). The rest of each stands.

## Context

The coach has been a dock on one screen, then a letter C floating over three
tabs that opened the conversation in a sheet. ADR-0017 took the word Coach off
the tab bar for that reason: the coach should not be a feature of one screen.

Run 2.0.0 is a redesign with a deeper coach
([run-2.0.0.md](../run-2.0.0.md)). On 22 December 2026 the owner ruled where
the coach lives in it (D2 there): its own tab.

## Decision

- **Four tabs: Today, Plan, Coach, You.** The conversation is the Coach tab.
- **The floating C is gone, and so is the line it said on Home.** The tab's
  icon changes when the coach has noticed something new.
- **Opening the tab asks for nothing.** Where the runner's permission is
  missing, the tab says so and waits for *Continue*, which opens the permission
  sheet ([ADR-0036](0036-the-coach-asks-before-it-sends.md)). The order of
  account, permission and price does not change.
- **Without a subscription the tab is the door to one**, saying what needs it
  and what stays free ([ADR-0030](0030-the-coach-is-the-paid-half.md)).
- **"Ask the coach" from anywhere else opens the tab.**

Leaving the tab does what closing the sheet did: what was said is folded into
the coach's memory, if the runner's permission stands. What ends a conversation
is still half an hour of silence ([ADR-0025](0025-a-coach-conversation-is-a-session.md)).

## The obvious alternative

Keep the C and its sheet, which were built and one tap away from every tab. The owner's ruling is that the coach should be part of the app, not
an overlay on it.

## Consequences

- The tour points at the Coach tab instead of the C.
- D2 also gives Today, Plan and a finished run one line each from the coach,
  opening the tab on that subject. Those are later packages of 2.0.0.
- This binds Run only. Lift keeps its own arrangement.

## Disconfirming condition

Runners who have the coach talking to it less from a tab than they did from the
mark. That would say it needs to be nearer to what they are looking at.
