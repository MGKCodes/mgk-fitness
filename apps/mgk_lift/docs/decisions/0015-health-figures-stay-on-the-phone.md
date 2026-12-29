# 0015 — Health figures stay on the phone

**Status:** Accepted (2026-12-24, written down 2026-12-29)

## Context

Lift 3.0.0 reads heart rate and active energy from Apple Health while a
session is open, and shows them on the session. Everything else a session
holds is copied to the server when the lifter is signed in, and a summary of
it goes to the coach when they have agreed to that. Heart rate could have
gone the same two ways.

Heart rate is health data, which UK GDPR calls special-category. The coach's
requests go through processors whose standard agreements exclude it. Run met
the same question first and keeps its own figures on the phone.

## Decision

**Heart rate and calories are shown on the phone and go nowhere else.** Ruled
by Matthew on 24 December 2026.

- They are not backed up to the server, signed in or not.
- The coach is never sent them, in a summary, a lookup or a question asked for
  the lifter.
- No value is written to a log or put in an error.
- They are kept in columns of their own on the phone, so that a backup or a
  coach summary that copies a session's other columns cannot pick them up by
  accident. That is a rule for whoever builds H2.
- The session is saved to Apple Health as a workout, with the lifter's
  permission. That copy is the lifter's, in their Health app, and is not a
  copy we hold.

## Consequences

- **The figures are lost with the phone.** Signing in on a new one brings the
  sessions back without them. A restore of the phone's own backup may bring
  them, which is between the lifter and Apple. The workout itself is in Health
  if iOS saved it.
- **The coach cannot use them.** Asked why a session felt hard, it cannot see
  that the heart rate was high, and must not suggest that it can.
- The screen that asks for Health can say plainly that the figures stay on the
  phone, and the privacy policy can say we never receive them.
- Deleting Lift's data or the account does not remove a workout already saved
  to Health. The lifter deletes that in the Health app.

## What would change it

An agreement with every processor between the app and the model that covers
special-category data, or a wish to have the figures on a second phone. Either
is a new decision, with new consent asked first and the policy changed with
it. Neither follows from the other.
