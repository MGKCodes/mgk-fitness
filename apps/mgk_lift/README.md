# Lift

**Lifting: workouts, progress photos, and the AI coach.** Part of the
[mgk-fitness](../../README.md) suite.

[![Status: live](https://img.shields.io/badge/Status-2.0.1%20live-brightgreen.svg)](#status)

## Status

**2.0.1 is on the [App Store](https://apps.apple.com/app/id6759969740) and
[Google Play](https://play.google.com/store/apps/details?id=com.mgkcodes.liftio).**
It was submitted on 29 and 30 October 2026 (build 55 on iOS, 56 on Android) and
released on 30 October: the App Store's record shows 13:40 UTC, and Play's
production track has 2.0.1 (56) completed. It follows 2.0.0, the Flutter
rewrite that replaced the React Native / Expo app, Liftio 1.4.0, on the same
store records. The coach's server has checked Lift's own consent since
10 December 2026, so a 2.0.0 install is asked to update. `develop` is the next
version, 2.0.2. What changed in 2.0.1 is in [`docs/README.md`](docs/README.md).

### Why it goes last

The migration order was database → Run → Lift, and the ordering is deliberate.

Run was already Flutter, already namespaced, and already had the coach, so
moving it was near-zero risk — and it *proved the workspace and the shared
packages using code that already ran*. The shared packages got extracted from
something working rather than designed speculatively.

Lift needs the most work, which is exactly why it doesn't go first. It lands
into a proven system instead of being the thing that proves it.

### What it inherits for free

Most of the backend is already built and tested by the time screens arrive here:

- **The coach.** App-agnostic, in the `coach` schema — one conversation store,
  one rate limiter. Most of Lift's AI feature already exists.
- **Its data.** `lift.workouts`, `exercises`, `sets` already hold real rows; the
  restructure moved them out of `public` without touching the data.
- **Cross-app awareness.** `core.activities` is already populated by Run, so
  "show me my runs" is a query, not an integration.
- **The design system.** `mgk_ui`, extracted from Run.

## A note on the bundle ID

This app is `com.mgkcodes.liftio` — the live app's id, inherited rather than
replaced, so **this ships as an update to the existing App Store record** and
existing installs receive it as 2.0.0.

It was `com.mgkcodes.fitness.lift` until 2026-08-17, matching the suite
convention that `mgk_run` still follows. That would have created a second
listing beside Liftio: no upgrade path, no inherited reviews, and the App Store
id already published on `getliftio.com` pointing at a retired app.

Bundle IDs still cannot be changed on an existing App Store record — which is
precisely why the id moved this direction and not the other. The reasoning, and
the earlier decision it reverses, is in
[docs/decisions/0001-liftio-is-replaced-not-relaunched.md](docs/decisions/0001-liftio-is-replaced-not-relaunched.md).

## Running it

```sh
flutter run          # from this directory
flutter test
```

The workspace resolves from the repo root, so `flutter pub get` there covers
this app too.

## Documentation

- [`docs/`](docs/) — Lift's own documents, and the filing rule the suite
  follows: they tier by **lifecycle**, not topic.
- [`docs/submission-week.md`](docs/submission-week.md) — what is left before
  2.0.0 goes to both stores, and [the test sheet](docs/testflight-2.0.0-test-sheet.md)
  that goes to a phone with the release candidate.
- [`docs/decisions/`](docs/decisions/) — Lift's ADRs.
- [`../../docs/`](../../docs/) — the suite: the Supabase schema, the design
  language, naming, navigation, and the coach's profile. Anything true of both
  apps lives there rather than here.

## Conventions

Everything visual comes from [`mgk_ui`](../../packages/mgk_ui). This app
declares no colours, no motion curves, and no fonts — including Inter, which is
bundled by the package and reached through `AppTheme.fontFamily`. Writing the
bare string `'Inter'` silently falls back to the platform default, so there is a
test guarding it.

The suite-wide rules are in [CONTRIBUTING.md](../../CONTRIBUTING.md). The ones
that will shape this app most:

- No provider key in the client — AI calls go through an Edge Function.
- The model proposes, the validator disposes.
- Store metric, convert at display.
- Health data is special-category data. Never log raw values.
