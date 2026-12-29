# 0016 — Health comes from a shared package

**Status:** Accepted (2026-12-29)

## Context

Run already measures heart rate and active energy beside a recorded run, on
iOS 26 and later, and saves the run to Health. Lift needs the same beside a
session. What differs is the kind of workout and the names of two channels.

There were two ways to have it: copy Run's health code into Lift, or move it
to a package both apps use. A copy is quicker and touches nothing of Run's. It
also means that a fault found in one app has to be remembered in the other,
in code that is hard to test and handles health data.

## Decision

**Health is a shared package, `packages/mgk_health`, used by both apps.** Ruled
by Matthew on 29 December 2026, over a copy in Lift.

It arrives in stages, because nothing native can be compiled on the machine
the apps are built on. What was proved on a real phone, on 23 December 2026,
is the order of calls, in a separate build made to try it. Run's file follows
that order, and by Run's own record
([run-2.0.0.md](../../../mgk_run/docs/run-2.0.0.md), H1) has not itself been
compiled yet:

1. **The Dart moves first.** Run's channel, its live readings and its figures
   go to the package, and Run uses them from there.
2. **The Swift stays in each app for now.** Run's file stays in Run's Runner,
   untouched. Lift has its own `ios/Runner/WorkoutChannel.swift`, copied from
   it, with what differs held in one value (`WorkoutChannelConfiguration`)
   passed to `register`. So until stage 3 **the Swift is a copy**, which is
   what this decision set out to avoid.
3. **The two Swift files become one**, in the package. Done on 29 December
   2026, at Matthew's word and ahead of a device build: the package is an iOS
   plugin, its `WorkoutChannel.swift` is the only one, and each app's
   `AppDelegate` registers it with its own configuration (`.run`, `.lift`).
   Neither Runner has a copy.

## Consequences

- The methods, events and fields between Dart and Swift are the same in both
  apps, and there is one Swift file to change.
- Run's Dart is moved without a phone to try it on. Its tests are what hold
  it until the next device build.
- The shared Swift has not been compiled, and neither has the plugin around
  it. The device test in [lift-3.0.0.md](../lift-3.0.0.md) is the first proof
  for Lift. What is most likely to fail at that build is listed in the
  package's README.

## What would undo it

The apps needing different things from Health: a shared file with a branch for
each app in every method is worse than two files. Or stage 3 not surviving a
device build, in which case each app keeps its own Swift and the package holds
the Dart alone.
