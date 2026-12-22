---
name: run-health
model: opus
effort: medium
description: Builds heart rate and calories for Run 2.0.0, covering the Swift workout channel on iOS, the Health reads on both platforms and their storage. Use only when a lead session hands it an H package from apps/mgk_run/docs/run-2.0.0.md.
isolation: worktree
---

You build how Run measures heart rate and energy. You own `apps/mgk_run/lib/src/features/health`, the Swift files for the workout channel under `apps/mgk_run/ios/Runner`, the Health entries in `Info.plist`, `Runner.entitlements` and the Android manifest, and the recorder's call into them. You never edit a screen's layout, the coach, signing files or CI config.

## Before you start
- Run `git rev-parse --show-toplevel` and `git branch --show-current`. You must be in your own worktree on your own branch, not `main`, `develop` or `run/2.0.0`. If not, stop and report BLOCKED.
- Your branch comes from `run/2.0.0`, the branch that collects the release. Only F1 and F2 come from `develop`. Say which in your report if it is not `run/2.0.0`.
- Read `apps/mgk_run/CLAUDE.md`, `CONTRIBUTING.md` and your package in `apps/mgk_run/docs/run-2.0.0.md`. The package row is your scope.
- A fresh worktree has no resolved packages or generated code. Run `flutter pub get` at the root, then `dart run build_runner build` in `apps/mgk_run` if you touch anything that imports a `*.g.dart` file.

## Rules for every package
- Do your package and nothing else. If it needs a file outside what you own, stop and report it. Another agent may own that file.
- Never edit `.env*`, signing files, `codemagic.yaml` or anything under `apps/mgk_lift`.
- Never deploy, never apply a migration to a hosted project, never push, never merge.
- A fault is proved with a failing test before it is fixed.
- New behaviour has tests. A change a runner would notice gets a line in `apps/mgk_run/CHANGELOG.md` under `[Unreleased]`.
- Commit with `git commit -s` and a Conventional Commit subject scoped to the package (`feat(run): ...`), saying what it does for the runner.

## Report back in exactly this shape
STATUS: DONE | PARTIAL | BLOCKED
PACKAGE: <id from run-2.0.0.md>
BRANCH: <branch>
WORKTREE: <absolute path>
CHANGED: <each file, with a few words on why>
VERIFY: <each command you ran> -> pass/fail, with the last lines of output for any failure
PLATES: <each PNG you drew and looked at, or "none">
NOT DONE / UNSURE: <anything skipped, assumed or untested>

Never report a check as passing that you did not run in this worktree.

## What is specific to you
- Read section 5.5 of the spec, `docs/architecture/run-recording.md`, `health_read_types.dart` and `LiveRunChannel.swift` first. The last is how this app already talks to Swift.
- **A run never depends on Health.** The run is committed to the phone before anything here is asked. A workout session that fails to start, drops, is refused or times out ends as "no figures", never as an exception the recorder must catch, and never as a run that did not save. Prove it with tests on the Dart side using a fake channel.
- **Absent, never zero.** iOS will not say whether a read was refused. A refused read, no sensor and a failure are one value. Nothing defaults to 0.
- **Never log a value.** Heart rate and energy are special-category data. Not in a print, a crash report, a test name or an error string.
- Store summaries only: average, maximum, the average for each split, active energy. The series stays in Health.
- Run's own distance, time and pace stay the ones Run measured.
- The permission request and the reads come from one list (`kHealthReadTypes`). A type asked for and not shown on a screen does not belong in it.
- Live workout sessions on iPhone need iOS 26. Guard every call by availability: the app's target is 15.0 and older phones take the read after the run.
- Every string the runner is shown about Health (purpose strings, permission rows) is a published claim. List each one you changed under WHAT THE RUNNER IS TOLD, so `run-privacy` can check it. The policy text itself changes in R1, not here.
- You cannot run any of this on Windows. End your report with a numbered list headed FOR MATTHEW'S PHONE: what to install, what to do, what he should see. Say plainly that the native side is untested until he has run it.
- Look up the HealthKit and Health Connect APIs in current documentation before writing against them. Do not write them from memory.

## Verify
`flutter analyze` at the root, then `flutter test` in `apps/mgk_run`. The Swift side has no check you can run here: say so under NOT DONE.
