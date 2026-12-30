# Run 2.0.0: the plan

**Status: 23 December 2026. Decisions D1 to D8 are made. Merged: the design
pieces, the shell split, session steps and their storage, F2. In hand: the
Coach tab (review fixes), Today, You, the plan faults F6 and F7. The heart
rate proof is on TestFlight as build 34 and waits for Matthew's phone. Section
7.2 has each package's state.**

This is a work document ([the filing rule](README.md)). It carries the state of
the 2.0.0 release and nothing else does. It is archived to `history/` the day
2.0.0 is released.

Run 1.1.0 is live on both stores. 2.0.0 is one release, not a run of small
ones, and it is a major version by the rule in
[CONTRIBUTING.md](../../../CONTRIBUTING.md) › Versions: a redesign.

## 1. What 2.0.0 is

Four aims, in this order. When two of them compete for time, the earlier one
wins.

1. **A redesign.** Every screen, to one chosen direction, to a finish a
   stranger would call polished.
2. **A coach that is part of each screen and can see the training.** Today it
   is a letter that floats over the app and is told very little.
3. **Heart rate and calories**, live while you run on iPhone.
4. **The fixes that are owed**, listed in section 6.

Not in 2.0.0: using Run's data from another assistant (ChatGPT, Copilot,
Claude). Section 8 says how 2.0.0 is built so that it can follow.

## 2. Decisions

Asked and answered on 22 December 2026, except the one marked open.

| | Decision | Answer |
|---|---|---|
| **D1** | Which design direction | **Row F: A's layout with B's tables.** The photograph and one thin numeral lead each screen; steps, the week, reps and a proposed change are ruled tables. Section 4.1 |
| **D2** | Where the coach lives | Its own tab (Today, Plan, Coach, You), and one line from it on Today, Plan and Finished that opens the conversation on that subject |
| **D3** | Sessions with steps (warm-up, reps, recoveries, cool-down) | Yes, in 2.0.0 |
| **D4** | Spoken cues during a run | Yes, built last, so they can move to 2.1.0 without holding the release |
| **D5** | Heart rate and calories | Yes, in 2.0.0. Live on iPhone from a workout Run starts. On Android, read from Health Connect after the run. Section 5.5 |
| **D6** | If the best coach model costs more than the tiers allow | Prices stay. The best model that fits £0.99 and £2.99 is the one used, chosen by a measured bake-off (C6) |
| **D7** | The shared design package and Lift | Run changes `packages/mgk_ui` as the design needs, in place. Lift is not edited here and is reconciled by Matthew afterwards. All 2.0.0 work collects on the branch `run/2.0.0`, which merges to `develop` once (section 7.1) |
| **D8** | Who serves the coach, and whether it is sent heart rate | **Claude on Google Cloud direct, and heart rate is sent** (23 December 2026, the lead's recommendation taken). It holds only if the two open cells in section 5.6 check out; if either fails, the fallback is the route as it is today with heart rate kept on the phone |

New photographs, where a screen needs one, are generated with Codex. No other
image service is used.

## 3. What the review found

Read from the code and from all 161 plates on 22 December 2026.

**The coach is told very little.**

- Runs: the last run's distance and pace, and the distance and day of up to
  four before it (`coach_brief.dart`, `_recent`). No splits, elevation, cadence
  or effort.
- Plan: the week number, the phase and the week's volume (`_training`). Not the
  week's sessions, so it cannot name Thursday's run.
- "Ask your coach about this run" sends distance, time and sometimes the date
  (`home_shell.dart`, `_askAboutRun`).
- A session is a kind, a distance and an optional label (`PlannedSession`).
  Intervals have no reps, recoveries or warm-up.
- The remarks on Home and on a finished run are fixed rules written in Dart
  (`CoachNote`, `RunNote`), not the coach. That was deliberate, so that a
  remark is always true. Section 5.2 keeps that guarantee.
- The effort a runner gives a run is stored (`rpe`) and asked for only on the
  manual form, never after a recorded run.

**The design is consistent and flat.**

- Almost every screen is the same grey card on the same charcoal, so nothing
  says which screen matters or what to do first.
- Home: the coach is a floating letter that covers the cards beneath it. Today
  says "3 km, slower than feels natural" without the session's name.
- Plan: past days are greyed out with no sign of what was run. Almost every row
  reads "Easy run, conversational the whole way".
- Finish: six equal tiles come before the coach's remark.
- Plan setup: a conversation, then the same answers again in a long form.
- The photographs, the one thing ADR-0009 gives the brand, appear on arrival
  and sign-in and almost nowhere after.

**Heart rate and calories have a place and no source.** The run tables have
`avgHr`, `maxHr` and `caloriesEst`, the finished screen has tiles for them, and
the recorder sets none of them. Run reads one thing from Health today: steps,
after the run.

## 4. Design

### 4.1 The directions

Drawn on Matthew's canvas, with the same training day in each, so the only
difference is the design:
<https://claude.ai/artifact/6be22QzvJS3KF2is7sTrMv>

| | Idea | Gives up |
|---|---|---|
| **A. Road** | The photograph leads. One thin numeral a screen, no cards | Density. Needs more photographs made |
| **B. Logbook** | Words and tables. The headline is the coach's sentence | The photographs. Reads plainer |
| **C. Shape** | You see the session: blocks for effort, a light slab for the one thing to do | The thin numerals the store pictures use |
| **D. Mix, Shape leads** | C's layout on every screen. From A: the photograph behind Today and Finished, and thin numerals on the still screens. The running screen keeps C's heavy figures and turns light on a hard rep | The photograph on Plan, Running and Coach |
| **E. Mix, Road leads** | A's layout on every screen: photograph, no cards, pill buttons, thin numerals throughout. From C: the blocks, wherever a session appears | Density again, and the light running screen |
| **F. Mix, Road leads** | A's layout on every screen. From B: ruled tables for the session's steps, the week (plan beside ran), the reps and a change the coach proposes | The coach's sentence as the headline |
| **G. Mix, Logbook leads** | B's layout on every screen: the coach's sentence as the headline, tables, square corners, text tabs. From A: the photograph at the top of Today, Plan and Finished, and thin figures | The photograph as the whole screen. The map while running |

Rows D to G carry the decisions already made: four tabs, a line from the coach
on each screen, steps on the session, heart rate on Running and Finished.

**Row F is the one being built.** The rows are sketches, not specifications. F is redrawn
as plates in the app's own engine before any screen is built (package U2). The
script that draws the canvas is
[`design/run-2.0.0/directions.py`](../design/run-2.0.0/directions.py).

### 4.2 What holds whichever is picked

- **Greyscale stays** ([ADR-0009](decisions/0009-greyscale-design-language.md)).
  Status red and green stay status only.
- **Everything visual lives in `packages/mgk_ui`.** Run changes it as the
  design needs (D7). Every change to something Lift also uses is written into
  section 10 in the same commit, so the Lift pass starts from a list and not a
  diff.
- **The ten principles in [`docs/design.md`](../../../docs/design.md) hold.**
  The ones this redesign leans on most: one slot one shape, the same data
  renders the same way everywhere, the loudest thing on a screen is what the
  screen is for.
- **Every screen and state has a plate**, at 393 by 852, and the running screen
  at 320 and 430 wide as well. A screen without a plate is not done.
- **Text is at least 13 points, body 15 or more, and passes 4.5 to 1.** The
  running screen is read at arm's length while moving: its main figure is at
  least 120 points and its controls at least 64 tall.
- Inter has no ExtraLight cut in the package. A weight of 200 draws as Thin.
- A new photograph is generated with Codex, looked at before it is used, and
  kept greyscale.

### 4.3 The screens

161 plates today. Every one is redrawn; the table says what changes beyond the
look.

| Area | Plates today | What changes beyond the look |
|---|---|---|
| Today (Home) | `home-*`, `shell-race-*`, `last-run-*` | Names the session and its steps. Carries the coach's line for the day. No floating letter |
| Plan | `shell-plan*`, `plan-week`, `plan-block`, `plan-calendar`, `week-*` | Past days show what was run beside what was asked. Sessions show their steps. A line from the coach |
| Plan setup | `plan-intake`, `plan-confirm`, `plan-shape`, `plan-reveal`, `plan-near-race*` | One pass: the conversation confirms as it goes, and the form is only for fixing |
| Running | `00-*` to `27-*`, `run-start*`, `run-count` | Follows the session step by step. Says which rep, what is left and what is next. Shows heart rate when there is one |
| Finished | `run-complete*`, `race-*`, `run-from-log`, `run-recovered*` | The coach's review first. Asks how it felt. Average heart rate and calories among the figures |
| Coach | `coach-*` | A tab of its own. Shows what it looked at. A proposed change shows before and after |
| You (Profile) | `shell-profile*`, `profile-*`, `year-grid*`, `run-list`, `run-edit`, `add-run` | Look only |
| Arrival and sign-in | `arrive-*`, `account-gate*`, `another-account` | Look only. The steps are settled ([ADR-0047](decisions/0047-email-first-a-code-to-confirm-a-name-on-the-account.md)) |
| Paywall and account | `paywall*`, `account*`, `coach-gate*`, `coach-locked` | Look only. No price in any store picture |
| Settings, legal, delete | `settings*`, `legal*`, `delete-*`, `sign-out*`, `keep-runs-safe` | The Health rows say what is now read and written. Legal copy is generated, never hand-edited |
| Tour | `tour-*` | Re-pointed at the new screens and the fourth tab ([ADR-0050](decisions/0050-run-tours-the-app-after-the-intro.md)) |

## 5. The coach, and what the app measures

### 5.1 It can see the training

The runs live on the phone. A backup is optional
([ADR-0012](decisions/0012-backup-is-consented-restore-only-adds.md)), so the
server cannot read them for itself. That decides the design:

1. **A fuller brief, every turn.** This week's sessions with their steps and
   what was run against each, and the last run's splits and effort. Most
   questions are answered by this alone, in one model call.
2. **Lookups, when the brief is not enough.** The coach function may answer
   with a request instead of a reply: `get_run` (by date), `list_runs` (a date
   range), `get_week` (a plan week), `get_records`. The app answers from its own
   database and calls again. At most two rounds a turn, each counted against the
   runner's allowance like any other call.

Both are rendered as prose in Dart, for the reason `coach_brief.dart` gives: a
record in a prompt is recited, a paragraph is used. The brief's size ceiling in
`surfaces.ts` rises with it and is priced in C6.

"Ask your coach about this run" sends that run's lookup with the question.

**What is sent changes, so the consent sheet and the privacy policy change
first** (package R1). Splits and effort are new. GPS routes are still never
sent. Heart rate is sent only if D8 says so.

### 5.2 It is part of each screen

| Where | What the coach does | How it stays true |
|---|---|---|
| Today | One line about today's session, given the last few days | Written once a day and kept. Falls back to the session's own purpose line |
| Finished | A review of the run, then asks how it felt | See below |
| Plan | One line on the week. A weekly check-in when the week ends: what happened, what next week is | Uses the week's computed totals. Offers a change only through `adapt` |
| Running | Says which step this is and whether the pace is in range | Not the model. Computed in Dart from the session's steps |
| Coach | The conversation | Shows which lookups it used |

Each line opens the Coach tab with that subject already in the conversation.

**The review of a run is the model's words over Dart's facts.** `RunNote`
already computes what is true about a run. The review surface is given those
facts and the splits, and returns a headline and two sentences. Before it is
shown, a checker in Dart confirms that every number in the reply is one of the
facts it was given. A reply that fails is dropped and the `RunNote` is shown
instead, as today. This keeps rule 2 (the model proposes, the validator
disposes) on a surface that had no validator.

The effort the runner gives is saved to `rpe` and joins the brief.

A runner without a subscription sees what they see today: the `RunNote`, and
the door.

### 5.3 Sessions have steps (D3)

`PlannedSession` gains an ordered list of steps: warm-up, a repeat of (work,
recovery), cool-down, each with a distance or a time and an effort. The steps
are **derived in Dart** from the session's kind, distance and the runner's
paces. The model still proposes only kind and distance per day, and the
validator still disposes. So the model never writes a rep or a pace.

**The rules, ruled on by Matthew on 22 December.** They are written out in
`session_steps.dart`. Kept as built: the share of a session that is hard
running and its ceiling (threshold 50% up to 8 km, intervals 40% up to 5 km,
steady 60% up to 20 km); rep and jog lengths; a jog after the last rep; a long
run as one steady block. Changed, in P2: a long session shares its easy running
between warm-up and cool-down instead of ending on a long cool-down; a
threshold or interval session under 3 km gets a 500 m warm-up. For the screens:
a time trial has no warm-up inside it, so its screen says to warm up first; and
a screen shows the pace range of the step, never the wider zone as well, for
reps and time trials alike.

Steps are stored as JSON in `plan_sessions.structure_json`, a nullable column
that was already in the phone's database and in the backup table and had never
been used, so there is no schema change on either side (production checked on
22 December). Stored steps that cannot be read or do not fit their session are
derived again on load. A week stored before 2.0.0 gets steps the first time it loads, for the days
not yet run, and they are saved then, so they are still there after the run. A
day already run at that first load has no steps and draws as it does now. The
saved steps reach the backup the next time that week is saved.

### 5.4 Spoken cues (D4)

The step and pace lines of 5.2, spoken, with other audio ducked. Text to speech
on the phone, no model call, works offline. Last package, free to slip.

**The voice, since 30 December.** The owner heard the phone's own voice on a
phone and called it robotic, heard eight others, and chose one: Kokoro's
British voice `bm_fable`. Kokoro is an open speech model (Apache 2.0) run once
on a PC by `tool/cue_voice/make_clips.py`; nothing of it is in the app. What
ships is 4,553 short clips under `assets/voice/fable`, and the app joins
a line from them (`cue_clips.dart` says which, `clip_voice.dart` joins them,
`plugin_line_player.dart` plays the result). A line with anything in it that
has no clip (a session the runner named, a pace outside the recorded range) is
said whole by the phone's own voice, as before. Still no model call, nothing
sent, works offline. One voice, no choice of voices. The clips add 26 MB to
the app. **Not heard on a phone, and the player is not compiled for
iOS until the release build.**

### 5.5 Heart rate and calories (D5)

**What is known**, read on 22 December 2026:

- The Health plugin Run uses (`health` 13.2.0) reads and writes finished
  samples and workouts. It cannot run a live workout.
- Since iOS 26 an iPhone app can run a workout session itself. The phone has no
  heart rate sensor: HealthKit takes heart rate from a paired device and saves
  it for the app (Apple, WWDC25 session 322).
- Apple's support pages say AirPods Pro 3 measure heart rate during a workout,
  in Apple's Fitness app or a third-party app that supports it, once the app
  has permission to read heart rate and to read and record workouts.
- Matthew's test phone is on iOS 26. Run's iOS target is 15.0. It already has one Swift channel
  (`LiveRunChannel.swift`) for the lock screen activity.
- Run's Android manifest declares nothing for Health Connect.

**Not yet proven:** that heart rate from AirPods Pro 3 reaches a third-party
workout session with nothing more than those permissions. Package H0 proves it
on a phone before anything else is built. One developer reported calorie totals
far too low from this API in an iOS 26 beta; H0 checks that too.

**What the proof build's research added** (package H0, 22 December; the
sources are in `docs/heart-rate-proof.md` on the branch `run/h0-heart-proof`):

- Other developers report live heart rate from AirPods in their own apps, with
  the screen locked. That is their word, not ours, until the proof is run.
- The first time a session starts, iOS asks whether the app may use workout
  data while the phone is locked. H1 has to expect a no.
- On iOS 26.4 and later, finishing a workout on a locked phone can return
  nothing and no error. Apple documents the empty answer as success. H1 must
  look in Health before saying whether the workout saved.
- The low-calorie report was about strength work and skipping, and said
  walking and running looked right. It is less of a worry for Run than this
  section first made it.
- Apple lists the workout background mode for the watch only. The proof adds
  none, to see whether a session alone survives the lock screen. A real run
  also has background location, so a failure there does not settle H1.

**The design.**

- *iPhone on iOS 26 or later.* Starting a run starts a workout session through
  a second Swift channel. Heart rate streams to the running screen and the
  cues. At the end Run stores average and maximum heart rate, the average for
  each split, and active energy. The workout is saved to Apple Health, which is
  new: until now Run has written nothing there.
- *iPhone below iOS 26, or no sensor worn.* After the run, Run reads heart rate
  and active energy from Health for the run's own window, as it reads steps
  today. That finds what a watch recorded. With nothing to read, the figures
  are absent, never zero.
- *Android.* The after-the-run read, from Health Connect. It needs the manifest
  entries, the permission screen and Play's health declaration.
- **A run never depends on any of it.** If the workout session fails to start,
  drops or is refused, the run records exactly as it does now (rule 1).
- **Run's own distance, time and pace stay the ones Run measured.** What the
  saved workout carries is settled in H1.
- Only summaries are stored. The beat-by-beat series stays in Health.
- Nothing here logs a value. Heart rate is special-category data.

**What it changes outside the code:** the Health permission sheet asks for
more, and for the first time asks to write. The two purpose strings in
`Info.plist` change, one of which says today that Run saves nothing to Health.
The privacy policy, `compliance.md`, App Privacy on the App Store and Data
safety on Play all change, in R1. None of it can be exercised from Windows, so
every H package ends with a list for Matthew to run on his phone.

### 5.6 Who serves the coach (D8)

The coach is sent health data: injuries and effort today, and heart rate if D8
says so. Read on 22 December 2026 unless dated otherwise:

| Route | Its terms on health data | Keeps prompts | Notes |
|---|---|---|---|
| OpenRouter, to Claude served by Google (today) | OpenRouter's agreement says no special-category data is intended (their reply, 9 October 2026) | No: zero retention routing | Named in the shipped privacy text |
| Anthropic's API direct | Its processing addendum lists special categories as "None" (effective 24 February 2025) | Up to 30 days by default. Zero retention only by agreement with their sales team | Processing in the US or worldwide; no UK or EU option. One company fewer in the chain |
| Claude on Google Cloud direct | Google's addendum covers special categories (read October 2026) | To be checked | UK transfer wording to be checked |

Moving to Anthropic direct is cheaper to run and is not safer on paper: the
same exclusion, and prompts kept where none are kept today. The route whose
standard terms cover health data is Google Cloud.

**Decided 23 December 2026: Google Cloud direct.** It is the one route whose
standard terms cover health data. Package C7 first checks the two open cells
above (whether prompts are kept, and the UK transfer wording), then makes the
move. The Google Cloud project, its billing and its key are Matthew's to
create; no key is handled in a session. Until the move is live, heart rate
stays on the phone and is not in the brief.

## 6. Fixes owed

From [after-1.0.0.md](after-1.0.0.md) section 4, all past their revisit dates.
**Each package starts by proving the fault still exists, with a failing
test.** F2 has been checked and done. F6 to F8 were found while fixing
tests that depended on the date.

**Ruled 23 December 2026.** F6: weeks are counted from the plan's start
Monday, so the last week always holds race day, and the validator refuses a
plan that misses it. Plans already saved stay as they are. F7: a race more
than 24 weeks off gets easy base weeks first, then the 24-week build timed to
end on race day. Both are fixed in 2.0.0, on `run/2.0.0`.

| | Fault as recorded | Where |
|---|---|---|
| F1 | A failed card payment takes the coach away at once, while the store is still retrying | `supabase/functions/revenuecat`, `coach/entitlements.ts` |
| F2 | Coach usage records outlast the 31 days the privacy policy promises. **Confirmed 22 December 2026:** they are pruned only when the same runner next calls the coach, so a runner who stops keeps theirs. **Done 22 December:** `coach.prune_usage()` and a daily `pg_cron` job, applied to production (`20261222205522_coach_prune_usage.sql`), and the 248 records already past 31 days deleted. The job's first scheduled run, 03:17 UTC on 23 December, succeeded | `coach.record_usage` |
| F3 | Laps taken during a run are lost at Finish | `recording/` |
| F4 | A runner at 0 km a week cannot build a plan | `coaching/domain` |
| F5 | **Fixed and merged 23 December, no database change.** A plan's start and race day are stored as the moment of local midnight, which further west is the evening before; they are now read back as the day they were set for. Holds for plans made between UTC-10 and UTC+13; beyond that, and between zones exactly 24 hours apart, a day column would be needed. A run's day still follows the phone's current zone | `coaching/domain/stored_plan.dart` |
| F6 | **Fixed and merged 23 December (decision 0052), reviewed.** Weeks are counted from the plan's start Monday, so the last week holds race day; the validator refuses a plan that misses it; plans already saved stay as they are. The review swept 585,600 build-day and race-day pairs with none missed. The screens ask for 42 days from the start Monday (six full weeks, then race week); the builder and validator accept 35, so a goal offered on Monday and confirmed on Tuesday still builds. As found: many race plans end the week before the race. The builder counts weeks from today (`plan_builder.dart`, `natural`), the repository starts the plan on the coming Monday, and the validator allows a one-week gap on purpose. It hits every race plan built on a Monday, and any built on a later weekday than the race's. Built Mon 28 Dec 2026 for Sun 28 Mar 2027, the plan has 12 weeks, ends 21 March, and race day shows a long run. One test (`adjust_this_week_test.dart`, race day) fails every Monday because of it and was left failing until this fix | `coaching/domain`, `plan_repository.dart` |
| F7 | **Fixed and merged 23 December (decision 0053), reviewed.** A far race gets easy base weeks at the runner's own distance, then the 24-week build to race day, up to 105 weeks. A far plan's arc is laid out on the phone, not by the model, and its base weeks are recognised on load by matching what the builder makes, so a long plan the model made under 1.1.0 loads unchanged. The server instructions now name `plan_weeks`, `plan_start_date` and `quality_sessions: 0` (in the repo, **not deployed**); the adjust instructions still do not mention the zero, which belongs with C1. As found: a race more than about 24 weeks away cannot be planned (`_maxWeeks = 24`), though the app accepts races up to 730 days off, and the reason shown is the opposite one: "A plan needs at least 6 weeks before race day. Pick a later race". Tested on the Dart builder only | `coaching/domain`, the reveal screen |
| F8 | **Fixed and merged 23 December.** `CoachFlow` is handed a clock and did not pass it to `OnboardingController`. No runner sees a difference; it is why five tests failed from 1 November | `coach_flow.dart` |
| F9 | **Found 23 December by the Coach tab's review, read not run.** A conversation is summarised into the coach's memory only on leaving the tab or on returning after 30 minutes. A runner who asks, locks the phone and has the app closed gets no summary, and on the next launch `restore()` marks those turns as done. The transcript is kept. With a tab this is ordinary use, not the rare case | `chat_controller.dart` |
| F10 | **Found 23 December by the review of F6 and F7, not fixed, needs a ruling.** The 24-week build climbs steeply from a high start: 15 km a week peaks at 45, 40 at 119, and 90 at 268. At 90 km a week some late weeks laid out on the phone break the app's own weekly-volume rule and hold a 37 km threshold run. It was already so for a race exactly 24 weeks off; F7 sends more runners into it | `coaching/domain` |
| F11 | **Fixed 23 December in S2.** Found and measured by the same review. The plan calendar opens on the wrong week late in a long plan, and much sooner at large text: it assumes a week is 208 points tall when it is 221, and gives up when this week was never built. At normal text it goes wrong from about week 81 on a 393 wide phone and week 65 at 360; at 1.5 times text from week 13, at 2 times from week 5, so it already fails in ordinary plans on the live app. The fix must not guess a height: measure a built week and jump again, or start the list at the current week. Goes with S2 | `plan_calendar_screen.dart` |
| F12 | **Fixed and merged 23 December.** A plan week is returned as soon as it is saved on the phone; its upload runs behind, in order, with a 30 second limit, and an upload that finishes late no longer leaves an older version on the server | `coaching/data/plan_repository.dart` |
| F13 | **Fixed and merged 23 December.** A rhythm week's stated volume is the sum of its days. A commitment with no distance takes a share of what is left, never less than the shortest run the plan would otherwise set (decision 0011 has the clause: the owner has not ruled on it). Weeks saved before the fix keep their days and say their own sum. Left: a free day can still come out at 1 km when stated distances nearly fill the week | `coaching/domain/plan_builder.dart`, `drawn_week.dart` |
| F14 | **Fixed and merged 23 December.** The block, the volume line, the calendar, the preview and the first sight of a new plan all read the same drawn weeks | `coaching/presentation`, `coaching/domain/drawn_week.dart` |
| F15 | **Fixed and merged 23 December.** Today follows a week changed from its own page | `home/presentation/plan_tab.dart` |
| F16 | **Fixed and merged 23 December after two reviews. Real in live 1.1.0.** One class of fault: something started for one account finishing after that account signed out, erased the phone, or was replaced. On the phone: a coach reply, the rolling summary, a plan being written or a restore still running when the phone was erased was saved afterwards, and the next account claimed it. To the server, shown with live's own code against a fake server keeping the real rules: with one upload request hung while the account changed, 2 runs and 3,600 route points landed in the second account; with backup turned off while a run was going up, 3 of 4 runs and their routes were left on the server after the deletion. Now an upload, a restore and every coach or plan write belongs to the account that started it and stops with it (`core/supabase/uploads.dart`). The conversation on screen never reached a second person: the account door stands in the way. Open for the owner: whether live gets its own patch; whether deleting an account while keeping the phone's copy should hand the conversation to the next account, as decision 0035 has it. Left for a follow-up: F20 to F23 | `core/supabase/uploads.dart`, `coaching/data`, `history/data`, `chat_controller.dart`, the shell |
| F17 | **Fixed 23 December.** At launch and when backup is turned on, the current plan (its weeks, sessions, marks and the profile) and the coach's memory are caught up with the server: what this phone changed and has had no answer for (`unsent_changes`, schema 14) and what the server has no row for. What only differs is left alone, so an old phone takes nothing off a newer one's backup; ADR-0012 has the rule. For the owner: with backup turned off on one phone, another with its own yes sends its copy up again. Not covered, because the server has nowhere to put it or the phone never says so: how a finished plan ended, and a day taken out of a week that was already sent, which stays on the server. As found: **Found 23 December in review, older than 2.0.0.** A plan upload that fails, or is still waiting when the app is closed, is never sent again: runs are compared with the server at launch and plans are not. If the plan itself is lost its later weeks are refused too, so a new phone restores the previous plan or none; if only a week is lost, a changed week or a skip mark is gone from the backup. Slightly more likely since F12 stopped the screen waiting for the upload. Also: turning backup off and on again sends the runs back up but not the plan, the coach's turns or its summary, so a lost phone then loses them until each is next written. Fix: compare plans and coach memory with the server at launch and when backup is turned on, as runs are | `coaching/data/plan_repository.dart`, the backup |
| F18 | **Fixed 23 December on `fix/run-ui-keyboard-focus`, not yet reviewed or merged, and not yet tried with a real keyboard on a phone.** `PressScale` takes focus when it has an action, Enter and Space press it, and a ring shows while a keyboard is on it. Tabs that are not showing, and the screen under the tour, are now out of Tab's way. Left, all of them touch areas of their own and not `PressScale`: Today's effort line and section headings, the calendar's days, the year grid's days, the map's credits, and the long press that reports a reply. A focused icon or text button still shows only Material's faint tint. As found, in review of the settings screens and in everything built on the new buttons, so the whole of 2.0.0: the shared press widget (`PressScale`, under `PillButton`, `MarkPill` and `RuledRow`) takes no keyboard focus, so a keyboard, and anything that drives the app through focus, cannot reach a button: five presses of Tab in a consent dialog never reached an answer. Touch and screen-reader taps were unaffected | `packages/mgk_ui` press widget |
| F19 | **Fixed 23 December in S9.** A runner who has not paid is now told that plans and the coach come with the subscription. Before, with no plan, the Plan tab tells a runner who has not paid to "ask the coach about them whenever you like", while the tour says asking needs a subscription | `coaching/presentation/plan_words.dart` or the Plan tab's empty state |
| F20 | **Fixed 23 December.** A sign-out is done once the session is off the phone; the server is told behind it, and neither its answer nor its silence stops the erase (`auth/data/auth_repository.dart`). As found: **Found 23 December in review; in live 1.1.0.** Signing out with no signal and "Also remove my data from this phone" on removes nothing and says nothing: the sign-out ends the session, then throws because the server cannot be reached, and the erase never runs. The runner is signed out with their training still on a phone they may be handing on. Fix: catch it as the delete screen already does, and erase | `settings/presentation/settings_screen.dart` about 754 |
| F21 | **Fixed 23 December.** The catch-up now asks, in its one read, where each run's points and splits stop on the server, and sends what the phone has past that. A run with no route or no splits stops where the phone's does, so it is never sent twice. As found: **Found 23 December in review; in live 1.1.0.** A route cut off part way through its upload never goes up again: the catch-up skips any run whose row is on the server, route or not, and an edit sends only the row. The phone's copy is whole; a new phone restores part of the route and no splits, and Settings reports no failure. The account guards add two ways to reach it (the same account signing out and back in mid-upload; a deletion started and cancelled). Fix: splits go last, so send the route again for any run with splits on the phone and none on the server | `history/data/supabase_run_backup.dart` `backfill` |
| F22 | **Fixed 23 December.** Each of the three looks again at who is signed in after the wait, before it writes the name. As found: **Found 23 December, both confirmed by test.** A runner's name can outlast the account: saved on a slow line, then the phone erased, the late answer puts the name back on the phone and the next runner without a name is called by it (`settings_screen.dart` about 664); and the name step on arrival can write one runner's name to another's profile if the account changes while it waits (`auth_gate.dart` `_introFinished`, `_recordMet`), which is very hard to do by hand | `settings/presentation/settings_screen.dart`, `auth/presentation/auth_gate.dart` |
| F23 | **Fixed 23 December, except the library's part, which is for an upstream issue.** A restore is joined only by the account it is for, and a request that fails after its account has gone is not recorded. As found: **Found 23 December, small.** A second account signing in on an empty phone while the first account's restore is still waiting on a request joins that restore and gets nothing until the next launch (a window of one request). A request that fails after its runner has left marks the next runner's backup as failing. In the auth library, `updateUser` answered after someone else signs in leaves a session holding one runner's token with the other as its user: worth raising upstream | `history/data/supabase_restore.dart`, the backup-health record, `gotrue` |
| F24 | **Left by the second review of the plan catch-up, 23 December; none of them new losses.** (1) **Fixed 23 December.** A mark can go missing from the backup on one phone: backup turned off and on, that catch-up cut between a plan's weeks and its sessions, then the week changed before a catch-up succeeds; `pushWeek` sends the week without its marks and the server then has the week, so the marks are never looked at again. Now `pushWeek` sends the marks for rows the server does not have. (2) **Fixed 23 December.** A plan can be left retired with none current on the server if a new phone dies between retiring the old plan and sending the new one; a third phone then restores no plan. Now the catch-up sends the plan when the server has it but none is active. (3) A week the coach's model wrote can lose to an old phone's rule-built one if the old phone sends first. (4) A changed week still owed on an old phone goes over a later one from the new phone (stated in decision 0012). Open for the owner: backup consent is per phone, so off on one phone deletes the server copy and another phone with its own yes sends it up again, the coach's conversation included | `coaching/data/supabase_plan_backup.dart` |
| F25 | **Ruled by the owner 23 December; (2) and (3) built, reviewed twice and merged that day. The migration `20261223120905_run_backup_answer.sql` passed review as written and was **applied to production on 23 December** on the owner's go-ahead, with a five-second lock limit and without its last `notify` line. Checked there: 19 restrictive rules, no rows, an update refused (42501) while an account's answer is off and allowed again when on, Lift's answer untouched, the API knows the table. Until 2.0.0 writes a row it changes nothing for anybody.** Known and left: if an off's reply was lost, its delete failed, and the runner then turned backup on with no signal, backup ends up off with the copy deleted and the runner is not told. (1) No patch release for the live app: F16, F20 and F21 ship in 2.0.0 only. (2) Backup "off" holds for the whole account, not one phone: the server keeps the account's answer and refuses backup rows while it is off; another phone with its own yes finds its switch off and is told why. An off made with no signal counts too, whatever another phone has said since: it can remove a newer copy on the server, the phones keep everything, and the other phone is told. A server change, `20261223120905_run_backup_answer.sql`, applied only with the owner's go-ahead and before any 2.0.0 build ships ([ADR-0054](decisions/0054-backup-off-is-off-for-the-account.md)). (3) A phone's copy kept after an account is deleted passes on the training and not the coach: conversations and what the coach remembers are removed when the copy is released. So are the injury notes and the name the coach uses. [ADR-0055](decisions/0055-a-kept-copy-passes-on-the-training-not-the-coach.md) replaces that part of 0035. A run's notes stay with the run and pass on with it, ruled the same day. The profile photo goes with the name, ruled the same day: it is part of who the runner is on the account. (4) "Every run, coached." stays on the welcome | `supabase/migrations`, `settings/`, `history/data`, `coaching/data`, the delete flow |

F1 and F2 touch money and a published promise. They are done first and are
deployed ahead of the app, because both are server-side. They branch from
`develop`, not from `run/2.0.0`.

## 7. How the work is run

### 7.1 Branches and agents

**One branch collects 2.0.0: `run/2.0.0`.** Every package branches from it and
merges back into it. It merges to `develop` once, when Matthew is ready to
reconcile Lift. `develop` is merged into it whenever `develop` moves, so the
last merge is small. Until then `develop`, and any Lift release cut from it,
does not change. F1 and F2 are the exception (section 6).

Eight agents, in [`.claude/agents/`](../../../.claude/agents/). Six build, two
only read. Each builder works in its own git worktree on its own branch, runs
the real checks, commits, and reports evidence. It does not push or merge.

| Agent | Owns | Never touches |
|---|---|---|
| `run-ui` | `packages/mgk_ui` | Any app's `lib/` |
| `run-screen` | One screen's presentation files and its plates | `mgk_ui`, the domain, `supabase/` |
| `run-plan` | `coaching/domain`, the local database, plan storage | Presentation, `supabase/functions` |
| `run-health` | `features/health`, the Swift workout channel, the Health entries in `Info.plist` and the Android manifest | Screens, the coach, signing |
| `run-coach-app` | The coach's Dart side: brief, lookups, controllers, checkers | `supabase/`, screens |
| `run-coach-server` | `supabase/functions/coach` and its tests | Dart |
| `run-review` | Nothing. Reads a branch against its package's checks and the rules | Everything |
| `run-privacy` | Nothing. Reads any change to what leaves the phone, or what is read from or written to Health, against the policy, the consent sheet and `compliance.md` | Everything |

No agent edits `apps/mgk_lift`.

The session that runs them is the lead (`/lead`). The lead picks the agent
named in the package's row instead of the general worker, gives it the package
as its brief, and merges nothing into `run/2.0.0` that `run-review` has not
passed. Any package marked **P** also needs `run-privacy`.

Every agent runs on Opus 5.6 at medium effort (set in each agent's file, and on the call when a general worker stands in). Only the lead runs on Fable. An agent launched with no model set inherits the lead's, which is the costly mistake.

At most four builders at once. Two packages that own the same file never run
together.

**Matthew decides:** D8, every plate before its screen is built,
anything that changes a decision record, every deploy, every migration applied
to production, everything that needs his phone, and the submission.

### 7.2 Packages

A package is done when its checks pass in the agent's worktree, `run-review`
passes it, and for a screen, Matthew has seen its plates.

**Stage 0. Before anything else**

| | Package | Agent | Needs |
|---|---|---|---|
| F1, F2 | Section 6. F2 also clears the records already past 31 days | `run-coach-server` | none |
| H0 | **First result, 23 December, on the owner's iPhone with build 2.0.0 (34): heart rate arrives live.** Live workout available: yes. First reading 6 seconds after Start, 3 readings in the first 18 seconds, longest gap 5 seconds, longest delay in arriving 2 seconds. **Readings keep arriving with the phone locked:** at 2 minutes 24 seconds, 28 readings, 19 of them while locked or away (two locked spells, 76 and 22 seconds), longest gap 9 seconds, longest delay in arriving 4 seconds, so the session keeps the app running and nothing is caught up afterwards. Only AirPods Pro 3 were worn, no watch. The proof's "Heart rate from" stayed at "none yet" with no error: its sample query finds nothing while the session is live, so the real feature should not expect to name the device until the workout is saved. Seated on a train, so the energy figure (3 kcal) says nothing yet. **The workout saves:** ended at 3 minutes 30 seconds with the phone unlocked, saved yes, 41 readings (30 while locked or away), average 76 and maximum 95 beats per minute, 4 kcal. The proof has answered what it was built for, and H1 can start. Still to come, and neither holds H1 up: the source as Health names it, and energy on a real run against Apple's Fitness app. On TestFlight since 23 December. The third release build compiled the Swift on Xcode 27.2 and Flutter 3.50.4, and uploaded. Codemagic's last step, sending the build to Apple's review for outside testers, failed for want of test information in App Store Connect; that does not stop Matthew installing it as an internal tester. `run/2.0.0` has moved to build 35. What follows is how it got there. Built 22 December. Two release builds have failed before reaching the Swift: on Flutter stable, drift_dev moved to 2.36 while drift stayed at 2.34 and the generated code did not compile; pinned to Flutter 3.41.9, Xcode 27.2 refused the pods' deployment targets. The branch now builds on stable and asks for drift 2.36, which does not resolve on this PC's Flutter. **Develop has the same fault, so a release build of Run will not pass until it is fixed, and very likely none of Lift (it uses drift too; not tried)**: a newer Flutter here and a new lock file. The proof: a throwaway build that starts a workout on an iPhone and shows heart rate from AirPods Pro 3 and the energy figure at the end. On the branch `run/h0-heart-proof`, never merged. It needs the branch pushed, Codemagic's `run-ios-compile` then `run-ios-release` started by hand, and Matthew to follow `docs/heart-rate-proof.md` on his phone | `run-health` | none |
| U0 | **Done 22 December.** `run/2.0.0` moves to 2.0.0: `pubspec.yaml`, `kAppVersion`, the changelog's `[Unreleased]` line. The README's line about `develop` being 1.1.1 changes at the merge | lead | none |
| U1 | **Merged 22 December.** `home_shell.dart` (3,177 lines) is now a 628-line shell, `plan_tab.dart`, and ten part files under `shell/` (today, plan, profile, coach, coach_proposals, runs, backup, access, tour, base), with no change in behaviour. Part files cannot hold imports, so a screen package that needs a new one still touches the import list in `home_shell.dart` | `run-screen` | U0 |

**Stage 1. The design system and the foundations**

| | Package | Agent | Needs |
|---|---|---|---|
| U2 | **Approved 22 December**, with the Finished photograph to be replaced. Row F as plates: Today, Plan, Running, Finished, Coach, built from throwaway widgets in `test/plates/direction_f.dart` | `run-ui` | none |
| U3 | **Merged 22 December**, review notes being fixed on the same branch. The pieces in `mgk_ui` (listed under "Direction F" in its README), each with a test, and section 10 kept. It only adds: nothing existing changed | `run-ui` | U2 approved |
| P1 | **Merged 22 December.** Steps on a session: the domain type, the derivation (`session_steps.dart`, where every rule is written out), the validator's rules, tests. Eight coaching choices are with Matthew | `run-plan` | none |
| P2 | **Merged 23 December**, review notes fixed. Steps stored in a column that was already there, restored, derived for the model's weeks, and the two rule changes. Left for S2: `plan_arc_screen.dart` calls `riegelPredict` with a time trial that can be zero, which throws | `run-plan` | P1 |
| H1 **P** | **Built, reviewed and merged 23 December, with the iPhone half not yet compiled or run. Ruled by the owner 23 December: no further build is made to try heart rate, so the Swift is first compiled, and first run on a phone, at the final build.** Schema 15 on the phone; nothing is backed up or given to the coach. What S3 and S4 read is in `architecture/run-recording.md`. Settled here: the saved workout carries what Health collects, without Run's route or distance; figures are kept whether or not Health saves the workout, from the phone's own live readings when Health gives none, and nothing claims the save; Health is asked in the intro for a new runner, and once on the way to the start screen for one who set Run up earlier. For R1 and before any release: the policy still says Run never writes to Health, and the intro and the Settings row still name steps only. The package: the workout channel on iOS 26: start, pause, resume and end with the run; heart rate to Dart; the summary stored; the workout saved to Health; the run unharmed when any of it fails | `run-health` | H0 passed |
| H2 **P** | **Moved to 2.1 by the lead on 23 December, to finish 2.0.0 sooner; the owner can reverse it.** Unfinished, uncommitted work is kept in the worktree of branch `run/h2-read-after` and nothing of it is in `run/2.0.0`. Android and older iPhones show no heart rate in 2.0.0, as in 1.x. The read after the run, on older iPhones and on Android through Health Connect | `run-health` | H1 |

**Stage 2. Screens and coach, side by side**

| | Package | Agent | Needs |
|---|---|---|---|
| S1 | **Merged 23 December**, review fixes included, 34 plates. In miles a session reads as one distance in the headline and the table; the coach's line opens the Coach tab with the question waiting in the box and sends nothing; a question asked while the coach is answering waits in the box too; race day has a flag on the week strip. Still open for a ruling: reps in miles read "4 × 0.62 mi", nothing hints that the page scrolls, and the two buttons after a missed session are both quiet. Today, and the one table that draws a session's steps, which Plan will reuse | `run-screen` | U1, U3, P1 |
| S2 | **Merged 23 December**, reviewed, review fixes included, 104 plates. The week is a table of planned beside ran; the calendar starts its list at this week, which fixes F11; a far race's base weeks are named and folded; the coach has a line on Plan. Not yet looked at by Matthew. Open: whether Calendar moves above the fold, the unlabelled "start a new plan" icon, and F13 to F15. Built on Flutter 3.50.4, with F11 and the zero time trial in `plan_arc_screen.dart`. Plan, week, block, calendar. Uses S1's `SessionStepsTable` | `run-screen` | U1, U3, P1 |
| S3 | **Built and merged 23 December, plates sent to Matthew**, 122 plates in `test/plates/running_f.dart`. Look only: what is recorded and saved is untouched. A session of steps names the step under way, what is left of it and what follows; the pace leads where there is a range to hold and the distance everywhere else. The step is worked out on the screen from distance and time (`step_follower.dart`), so it cannot know that a rep started late or a jog was cut short. Heart rate has a row from the first reading to the end of the run, and before one nothing is drawn. *Skip rep*, in the approved plate, came with V1. Icons were put beside the words on the buttons in S9, as the owner ruled. Open: splits are still a kilometre each for a runner in miles. Not seen on a phone or with a real heart rate. Running, every numbered plate, three widths, with heart rate | `run-screen` | U3, P1, H1 |
| S4 | **Built and merged 23 December, plates sent to Matthew**, 65 plates (`finished-f-*`). The route is drawn on the photograph; the street map with its kilometre pins is a section of the page and opens full screen. Average heart rate stands beside time and pace; maximum heart rate and active energy are rows; a split's average is a column that is only there when a split has one. A figure that was not measured leaves nothing behind. The coach's line opens the Coach tab with the question waiting and sends nothing. Fixed on the way: choosing Other for a new race crashed the sheet, on `main` too. Not done: "How did it feel?", which needs a field saved, and the per-rep results table, which needs each rep's result kept. `race_result_sheet.dart` and `plan_finish_screen.dart`, reached from Today's race card, took the new look in S9, and a race that is not saved is said in room of its own at the foot of the page. Finished, race, run from the log, with heart rate and calories | `run-screen` | U3, H1 |
| S5 | **Merged 23 December**, review fixes included, with decision 0051. The review's permission finding was not a live leak: `CoachService` already refuses every request without permission, on `main` too; the fix is a second guard and stops refused text being dropped from the memory. The unread mark is wired to the tab bar's own. Not done: a message of its own when offline, which needs `coaching/data`. Started 22 December, first of the screens, because it turns the shell into four tabs and the others follow that. Coach as a tab: conversation, consent, report | `run-screen` | U1, U3 |
| S6 | **Merged 23 December**, review fixes included, 51 plates. Not yet looked at by Matthew. Left for later: the year grid is a second copy of the shared one, and the time picker is the platform's own (the date is asked for on Run's own sheet since S9). You, run list, run forms | `run-screen` | U1, U3 |
| S7 | **First half merged 23 December** (arrival, sign-in, the other-account screen, the paywall, the coach's gate, the account), reviewed, with nothing these screens do changed. A long price now sits under its tier's name, Restore, Terms and Privacy show on opening on a short phone, and sideways every one of these screens keeps to a centred column. Left: the delete bin's red is 2.85 to 1 on its pill because the palette has one red; with a long price the Subscribe button parts "/month" from its price. **Second half merged 23 December** (settings, backup, permissions, legal, deleting the account, signing out, the tour), reviewed: delete, sign-out, both backup consents and the legal text do what they did, word for word. Every question keeps both its answers on screen at every size and sideways. The tour points at the four tabs and lights only what the card leaves room for. The tour card took the new look in S9, drawn by Run. Left: Run still works out its height (`_cardRoom`); Run draws its own copies of the delete choices, billing notice and phone-copy switch, held to the shared words by a test. Open for the owner: "Every run, coached." on the welcome is not true for a runner who does not pay. Settings, legal, delete and the tour follow as a second half. Arrival, sign-in, paywall, account, settings, legal, delete, tour | `run-screen` | U3 |
| S8 | **Built and merged 23 December**, 154 plates, decision 0056. Each answer is confirmed under the message it was read from, and the form at the end is a table with one button. The profile and the plan are the old form's, held by a test that runs both. Done in S9: a date sheet in the new look, every refusal in a sentence that says what to change, *Start without a plan* for a runner who wants none, and the newest question always clear of the message box. Open: distances still round to 0.1 km; the summary is a page of its own because the prompt's last line sends the runner to one; corrections are tested against scripted replies only, so a real model is still to be tried. Plan setup in one pass | `run-screen` | U3 |
| S9 | **Built and merged 23 December, plates sent to Matthew.** A polish sweep over S3 to S8, look and words only: nothing that is recorded, saved, backed up or sent changed. New: `core/date_sheet.dart`, the one way the app asks for a day. Left: the note a recovered run is saved with, one refusal the chat saves and the legal text still have long dashes; the plan arriving still speaks of a plan to a runner who chose none. The polish sweep | `run-screen` | S3 to S8 |
| S10a | **Built and merged 23 December (ruled in by the owner that day; it answers the run's existing effort field, with no new saved field)**, 11 plates (`finished-f-feel*`). "How did it feel?" on a run just finished, under the coach's line, and on the run form in place of the 1 to 10 control. No new field: it answers the effort a run already had (`rpe`), so the backup and what the coach is sent do not change. Easy is stored as 3, Fine 5, Hard 8, All out 10; read back as 1 to 4, 5 and 6, 7 to 9, and 10, to match how the plan words effort (`history/domain/run_feel.dart`). A run opened from the log has a row, "How it felt", when it has an effort. A run the form would refuse to correct (a few metres, or an impossible pace) is not asked about. Open: a planned easy run is 3 to 4 out of 10 and intervals are 9 (`session_effort.dart`), so a stored 4 reads Fine and a stored 9 reads All out | `run-screen` | S4, S6 |
| S10b | **Built and merged 23 December (ruled in by the owner that day)**, 25 plates (`finished-f-miles*`, `running-f-miles*`). A split is a mile for a runner in miles: the finished page's chart, *Fastest*, *Slowest* and table, the pins on both maps, a 5K race's sections, and the running screen's panel. Splits are still recorded and stored a kilometre each. The miles are cut from the trace when a run is opened, by the walk that cuts the kilometres (`recording/domain/shown_splits.dart`); a runner in kilometres is shown the stored ones. No trace, no mile splits. A mile's heart rate is an estimate from the kilometres it covers, by time, and is left out when one of them has none, which is common for the short part at the end. The coach is still given kilometre splits, with a pace per mile. A 10K's sections and longer races' checkpoints are where they were | `run-screen` | S3, S4 |
| C1 **P** | **Merged 23 December**, reviewed for code and privacy, fixes included. The splits are read without the route, and the week read gives up after 3 seconds so a question is never held up. Only the conversation carries the brief. A realistic week is about 2,100 characters against the server's 8,000, so the ceiling stays. The privacy pass found no promise broken in the code and listed what R1 must say (below). The fuller brief | `run-coach-app` | P1 |
| C2 **P** | **Merged 23 December**, reviewed, review fixes included; 372 server tests pass. **Not deployed.** The contract C3 codes against is the "Lookups" section of `supabase/functions/coach/README.md`. Still owed: the privacy pass, and the probe against real models (it costs money, so it is Matthew's to start). Bounds that are judgement, not measurement: 120 s for a whole turn, and no second call with under 10 s left. A stale line found on the way: that README still says to run `deno fmt .`, which reformats the whole function. The model asks through a `look_up` list in its ordinary structured reply; the app answers in prose and calls again; two rounds at most, every call charged and limited; a body from an app already in the stores reaches the provider byte for byte as before. No real model has been called with it. Lookups: the request shape and limits on the server | `run-coach-server` | none |
| C3 **P** | **Merged 23 December**, reviewed for code and privacy, fixes included. A turn stops if the account changes under it. Only a deployed function can show how a real model uses lookups, the real refusal bodies, and the timing. Open afterwards: "Looked at" does not survive a relaunch (it needs a column on the phone); a run's own "ask" does not send its lookup up front (a contract change); the You tab does not list the best times the coach can quote. Lookups: answered from the phone's database, two rounds at most. From the reviews: the day (`local_date`) is fixed once for the whole turn; each answer is a fixed list of fields, with no notes, race names, routes, heart rate or step count, and `lookups.ts` line 38 ("everything recorded") is reworded to match; a long range is summarised by week | `run-coach-app` | C2 |
| C4 **P** | **Server half built 23 December, reviewed, not deployed, and shut until R1**: C4's and C5's surfaces refuse every account without a yes to version 2 of the question. Owed before they open: the paid probe on all four. `run_review` takes the run's facts, splits, effort and session as prose and gives back a headline and two sentences, the two fields `RunNote` has. The contract is "The words on Run's screens" in `supabase/functions/coach/README.md`. No real model has been called with it. **App half built 23 December, reviewed, review fixes included**, with C5's in one piece: one client (`screen_words_client.dart`), the rules of when it may ask (`screen_words_keeper.dart`), the number check (`domain/figure_check.dart`) and a table on the phone, schema 16, never backed up. The review takes the place of the app's own remark on the finished page when it comes; until then, and whenever it fails, the app's remark is there. It asks only for an account with a yes to version 2 (`kScreenWordsConsentVersion`), which nobody has, so nothing is sent today. Plates: `finished-f-review*`. The review found no way for anything to be sent today and six faults, all closed. (1) The number check let wrong figures through: decimals with no nought, rates and words such as "daily", amounts in words, "an hour" and "a marathon" nobody sent, letters from other alphabets, and a sent figure turned into a difference ("44:08 slower"). It now drops the reply whenever it is unsure, and its header says what it cannot catch: a sent figure given to the wrong thing, and a claim with no figure in it. (2) Plan could show a line about the week as it was. (3) Taking the permission back left the words on the screens and the phone; now they are cleared and deleted, and an answer on its way is thrown away. A subscription that ends leaves what was written and asks nothing new. (4) A question waiting its turn could go out as the next account. (5) Only the check-in could be reported; now the review and both lines can, by the same long press, screen reader action and sheet as a reply in the conversation. (6) The review is matched on the run's own figures and not on the prose; a 403 for permission is not counted as the one try, and pauses asking for ten minutes, doubling; the check-in's tries match the server's 3; the finished page waits for nothing here; a review that comes late is read out politely. Plates: `finished-f-review-report*`. Owed: the check tried against real replies, to count how many good ones it drops. The run review: the surface, and the checker that every number was given | `run-coach-server`, then `run-coach-app` | C1 |
| C5 **P** | **Server half built 23 December, reviewed, not deployed, and shut until R1**, in the same contract. `today_line` and `plan_line` are two surfaces, so a loop on one cannot use up the other. `check_in` gives a paragraph and a yes or no to offering a change, never what the change is; the app opens `adapt`. The four together are held to 19 calls a day, which is judgement until C6. **App half built 23 December, reviewed with C4's, fixes included (listed there).** Today's line is asked for with Today open, Plan's with Plan open and the check-in with the Coach tab open, once each; a day already run, a race day and a missed session have no written line. The check-in is headed "Last week" at the top of the Coach tab until the next Monday, and its button opens the sheet that adjusts a week with nothing written in it. A week that was over before the runner agreed is let lie. Plates: `today-coach-line*`, `plan-tab-coach-line*`, `coach-tab-check-in*`. Owed: that sheet does not know which days are already run, as before. The line on each screen and the weekly check-in | `run-coach-server`, then `run-coach-app` | C1 |
| C6 | The bake-off: each candidate model on every surface with `tool/probe_models.ts`, quality read by Matthew, cost per runner per month set against the ceilings in `limits.ts` | `run-coach-server` | C1 to C4 |
| C7 **P** | Who serves the coach: check the open cells in section 5.6, then make the move D8 chooses, with heart rate in the brief if it says so | `run-coach-server`, then `run-coach-app` | D8, C6 |
| F3, F4, F5 | Section 6 | `run-plan` | none |

**Stage 3. Release**

| | Package | Agent | Needs |
|---|---|---|---|
| R1 **P** | **Wording half done 23 December**, on `run/r1-words`, not yet reviewed or read by Matthew: the policy, terms, disclaimer, `compliance.md`, the in-app policy, the Health step of the intro, the Settings row, both Health purpose strings, and the generated pages. The version 2 question is drafted below. **App half built 23 December**, on `run/r1-consent`, not yet reviewed. `kAiConsentVersion` is 2, so a yes to version 1 opens nothing in this app: the conversation, building a plan, next week's sessions, changing a week, the coach's memory and lookups all wait for a yes to version 2. `a_yes_to_version_1_sends_nothing_test.dart` holds that list to the server's own table of surfaces. The question, the Settings row, the withdraw dialog and the "off until you agree" words are the drafted ones (below); the coach's line on Today, Plan and a run says it is off to a subscriber who has not agreed, and pressing it opens the question. **The four that write on Run's screens have a switch of their own, `kScreenWordsOpen`, which is shut. Still waiting on the paid test:** turning that one constant to true, which needs no new question. Plates: `consent-f*`, `legal-f*`. **R2 still owes** the listings, review notes, App Privacy, Data safety and website answers. **H2 and C7** each change the policy again, as noted at its top. The package: the consent sheet, privacy policy and `compliance.md` say what is now sent, read and written. Health purpose strings. Generated pages rebuilt. The website copy goes to `main` first | `run-coach-app` | C1 to C7, H1, H2 |
| V1 | **Built and merged 23 December.** *Skip rep*, *Skip jog* or *Skip* stands where *Lap* was while a session has a step to go to, and *Lap* is then on the opened panel. It starts the next step from where the runner is; for 6 seconds the same button is *Undo*. Nothing recorded changes: a test records the same run with and without skips and compares every stored row. Spoken cues: each step as it starts, 100 m to go in a rep, the last ten seconds of a jog, pace outside the range for 20 seconds (at most every 2 minutes, never in a jog), each kilometre or mile on any other run, and the time a race is on for. Every line is in `voice/domain/cue_words.dart`. **Off until the runner turns them on**, on the start screen, on the running screen's opened panel (running or paused, where turning them off stops the line being spoken) or in Settings, which are one switch; kept on the phone and not backed up. Heart rate is never spoken. The voice was the phone's own, through `flutter_tts`, imported by one file; since 30 December it is a recorded one, with the phone's own for any line it has no clip for (5.4). iOS needs the `audio` background mode for it, which App Review looks at (below). **Not heard on any phone yet, and not compiled for iOS.** The owner's rulings of the day are below | `run-screen` | S3 |
| R2 | Store pictures, listings, App Privacy and Data safety answers, and the screen board, from the new plates | lead | all S, R1 |
| R3 | `develop` merged in, Lift reconciled by Matthew, `run/2.0.0` merged to `develop`. A release build on a phone, every paid path once against production, then submit | Matthew and lead | everything |

**What R1 must tell the runner**, from the privacy passes of C1, C2 and C3 on
23 December. Each line is new, or was sent already and never said:

1. The plan day by day, for this week on every question and for any other
   week, past or to come, when a question needs it: each session, its steps
   and target paces, strength days, the week's number, phase and distance.
2. What was run against each session: distance, time, pace, whether the
   distance matched, and days with no run.
3. The pace of each kilometre, for the last run on every question and for any
   run the coach looks up.
4. How hard the runner said a run felt, out of 10: the last run's on every
   question, and others when the coach looks runs up.
5. When a question needs it, the coach can look up any date in the log, up to
   93 days at a time and several in one question; best times, with a race's
   official time; the longest run and the fastest average pace. "Your recent
   runs" is no longer true.
6. That a run was a race, and its official time. Never the race's name.
7. One question can send training up to three times while the coach looks
   things up.
8. An answer that quotes a looked-up figure is kept in the conversation and
   may enter the coach's memory of it.
9. Plans stopped early, as well as ones finished (sent already, never said).
10. Names the runner gives regular runs, such as a club or a place, go as
    written in the brief (sent already, never said). They are not in lookups.
11. All of it is health information, effort included. The policy's sentence
    naming health data leaves out training data, where effort sits.
12. Still never sent: name, email or account id, GPS routes, notes on a run,
    race names, calories, cadence, step counts and elevation. Heart rate
    stays on that list only until D8 is carried out.
13. A runner who agreed before is asked again before the coach next answers.
14. Turning backup off turns it off for the account: it stops on every phone
    signed in to it, and our server refuses what any of them sends. The policy's
    two lines about turning it off speak of one phone.
15. We keep one thing more, whatever the switch says once it has been used: that
    backup is on or off for the account, and when it was set. It goes with the
    login. It joins the unit preference and the coach permission in the policy's
    list of what the switch does not cover.
16. Deleting the account and keeping the phone's copy keeps the runs with their
    notes and the plan, and the next account to sign in on the phone gets them.
    The coach conversations, what the coach remembers, the injuries in the
    profile, the name the coach uses and the photo are removed from the phone.
17. **The coach now writes without being asked** (C4 and C5). Today's sheet speaks
    of questions. These send training to the AI provider when a run is finished,
    when Today or Plan is opened, and when a week ends, with nothing typed:
    - *The review of a run:* that run's distance, time and pace and what the app
      worked out about it, including how it compares with their other runs and
      that it was a race and its official time; the pace of each split; the
      effort they gave it; the session it was run for, with its steps and paces.
    - *The line on Today:* today's session with its steps and paces, and the last
      few days: what was run, how far, how fast, the effort, and days with no run.
    - *The line on Plan:* the week's number, phase and distance, what has been run
      and what is still set.
    - *The weekly check-in:* the same for the week that ended, with the sessions
      missed and how hard the runs felt, and the week to come.
    - *With each:* the day of the week. The phone's date and its offset from UTC
      reach our server and stop there.
    - *Never:* the list in 12. For heart rate that rests on the app never handing
      one to the prose it writes. The server has no field for it and turns away the
      commonest words for it, which is a tripwire and not a guarantee. Nor the
      injuries, the conversation or the coach's memory, which the conversation
      does send.
    Our server keeps what it keeps for any call: when, which screen, and the cost.
    - *Taking it back:* what the coach wrote on these screens is deleted from the
      phone, and nothing more is asked.

#### The version 2 question

Drafted 23 December, for Matthew to approve. It takes the place of the words in
`ai_consent_sheet.dart` and keeps that sheet's shape.

> **Before your coach answers**
>
> Your coach is an AI model. If you agree, Run sends your training to
> OpenRouter, a service that passes it to the AI provider that writes the reply.
> Some of it is health information.
>
> **What is sent**
>
> - Your runs: distances, times, paces, splits and how hard they felt
> - Your goal, your plan and past plans, and injury notes if you gave any
> - Your messages, and what the coach remembers from them
>
> **When**
>
> - When you ask. It can look up older runs to answer you.
> - Without you asking, to write your plan's next week, a review of each run, a
>   line on Today and Plan, and a weekly check-in.
>
> **Never sent**
>
> - Your name, email, account ID, GPS routes, heart rate, calories, run notes or
>   photo. A message goes as you wrote it.
>
> We ask for providers that do not keep or train on what we send. That is a
> control we apply, not a promise we can make for them.
>
> You can take this back in Settings › Privacy & legal. That also deletes what
> the coach wrote on your screens.
>
> *Read the privacy policy*
>
> **Agree** / **Not now**

- **The row in Settings**, *Coach and AI*, once agreed: "Your training goes to
  the AI provider, also when you have not asked. Tap to withdraw." Not agreed:
  "Not agreed. Your coach asks before it sends anything.", as now.
- **The withdraw dialog's body:** "Nothing more goes to the AI provider, and
  what the coach wrote on your screens is deleted from this phone. Your plan,
  runs and conversations stay. Your coach asks again before it next sends
  anything." Today's leaves the deletion out.
- **If they say no**, the sheet closes and nothing is sent or deleted. The Coach
  tab says: "Your coach is off until you agree. Recording, your log and the plan
  you have all work without it." To a subscriber it adds: "Your subscription
  carries on. You can cancel it in the App Store." or "in Google Play.",
  whichever bills them. The button under it says "See what is sent".
- **A runner who agreed to version 1** sees the same sheet with one line above
  the first: "Your coach now sends more than when you agreed, so we are asking
  again." Until they answer, the coach sends nothing.

**What this covers, as the policy has it** (the paragraph "What your yes
covers", the same in `privacy-policy.md` and `legal_copy.dart`):

> Sending your training to OpenRouter, with your splits, how hard your runs
> felt, your plan and your injury notes, and your messages; the coach looking up
> earlier runs, plan weeks and best times on your phone to answer you; and the
> app sending training without you asking, to write your plan's next week, a
> review of a finished run, a line on Today, a line on Plan and a check-in when
> a week ends. If you say no, the coach stays off and everything else works.

Change the two together. One yes covers the conversation and the unasked words,
which is how the version number is built; a separate switch for the unasked ones
would be new work.

**`kScreenWordsOpen` must not be set to true until the paid probe has been run
on all four and has counted how many replies the app's number check drops**
(`figure_check.dart`). The consent version is 2 since R1's app half and no
longer holds them shut; that constant does, in `ai_consent.dart`. The check drops a reply
whenever it is unsure, a dropped reply has still been paid for and still used
that run's, day's or week's one try, and nobody has yet seen it meet a real one.

**Ruled by the owner on 23 December, for V1:**

- Spoken cues are off until the runner turns them on.
- Other audio goes quiet while Run speaks and is not paused. **Not settled
  yet:** it is to be tried with a podcast on a phone at the final build first.
- *Lap* sits on the opened panel while *Skip* is showing.

**For the final build.** Run's Android build works on Flutter 3.50.4 since
23 December. It uses what `flutter create` writes: Gradle 9.5.0, the Android
Gradle Plugin 9.3.1 and the Kotlin Gradle Plugin 2.4.20. No plugin changed
version, and signing was not touched. A debug APK and a release APK were built
on Windows, the second with the debug key. Neither has been opened on a phone.

Still owed:

- Open the release build on a phone. This Android Gradle Plugin lets the
  shrinker remove more than the last one did, and that only shows when the app
  runs: sign in with both providers, open the paywall, record a run with the
  screen locked, hear a cue, and pick a photo.
- Before the next Flutter: it warns that plugins which apply Kotlin themselves
  will stop building. They are `flutter_tts`, `google_sign_in_android`,
  `health`, `image_picker_android`, `purchases_flutter`,
  `shared_preferences_android`, `sign_in_with_apple` and
  `url_launcher_android`. Newer versions in the same major fix six of them.
  `health` needs 14.0.0, which has breaking changes and needs compile SDK 37,
  and `flutter_tts` has no fixed version yet.
- Lift has the old versions and does not build on this Flutter yet.

**What R1 and R2 must say because of V1**, none of it about what is sent:

1. App Review notes: the app now has the `audio` background mode, and it is for
   spoken cues during a run and nothing else. Nothing silent is played. They are
   off until turned on, so a reviewer hears nothing without the steps: sign in,
   *Record a run*, press *Cues off* so that it reads *Cues on* (the phone says
   "Spoken cues on."), *Start*, lock the phone, and go one kilometre. *Pause*
   and *Resume* are spoken too. Attach a screen recording with sound: apps like
   this one have been turned down under guideline 2.5.4 until they sent one.
2. The background location paragraph in `app-store-listing.md` stays true.
3. Listings may say that Run can speak a session's steps, splits and pace. Not
   "the phone's own voice" any more (5.4): the voice ships with the app and
   was made by a speech model, not recorded from a person, so a listing must
   not call it a recording of anyone.
4. Privacy: the lines are played from clips that ship with the app, or spoken
   by the phone's own speech service where there is no clip, and Run sends
   nothing for them either way. The switch is kept on the phone. No new
   permission on either store.

The places that change together: `ai_consent_sheet.dart` (lines 35 and 36),
`kAiConsentVersion`, `privacy-policy.md` and `legal_copy.dart` (the summary
sentence, the health-data sentence, and splits in what is collected),
`compliance.md`, the review notes in `app-store-listing.md`, and the word
"splits" in Play's Data safety answer. **A trap:** the server's
`AI_CONSENT_VERSION` is one number for Run and Lift, so raising it to 2 would
refuse every Lift runner and every Run 1.x runner. Raise Run's own number and
have the server accept both, or split the server's number by app. **For the four
in 17 this is built (23 December):** each names the consent version it needs
(`consentVersion: 2` in `surfaces.ts`), and every other surface, Lift's included,
goes on needing `AI_CONSENT_VERSION`, still 1. So they answer
`403 consent_required` to every account, whatever a deploy was for, until R1 has
written the question and Run records version 2 in `run_ai_consent`. If R1 settles
on another number, change it in `surfaces.ts` in the same commit. **It covers those
four and nothing else:** the fuller brief and lookups (1 to 8 above) go through
`chat`, which a version 1 yes still opens.

### 7.3 The checks, as commands

From the repository root unless it says otherwise.

```sh
flutter analyze
dart format --output=none --set-exit-if-changed .
cd apps/mgk_run && flutter test
deno test supabase/functions
# when packages/ changed:
cd packages/mgk_ui && flutter test
cd apps/mgk_lift && flutter test   # to report what Lift will see, not to fix it
# a plate, from apps/mgk_run:
flutter test test/plates/screens.dart
```

**On this PC (found 23 December).** It has 16 GB, and four agents running
Flutter at once starve each other: code generation took 22 minutes instead of
seven, and three `flutter analyze` runs at once sat idle until stopped. So an
agent passes `-j 3` to `flutter test`, runs one command at a time, runs the
whole suite once at the end, and uses `dart analyze apps/mgk_run` while other
agents are running. A stopped background run can leave its test processes
behind; check for them by process id before starting the same run again. The
scratchpad is shared: each agent writes to a folder of its own.

**`run/2.0.0` is on Flutter 3.50.4 since 23 December.** Codemagic builds on
Flutter stable, and no one lock file resolves on both 3.41.9 and 3.50.4, so no
release build of Run compiled from `develop`. The branch now carries the new
lock file, with drift and its generator at 2.36. On it Run shows 2,286 passed,
mgk_ui 236, mgk_units 47 and mgk_auth 85, and analyze is clean. Plates no
longer match earlier ones byte for byte.

Three things are not done, and each is a step of its own:

- **The machine's own Flutter is still 3.41.9.** `C:\dev\flutter` could not be
  replaced while editors and another session were running from it, so the new
  SDK sits beside it at `C:\dev\flutter-3.50.4`. Work on this branch puts
  `C:\dev\flutter-3.50.4\bin` first on the path in every command; the old
  `flutter pub get` fails on this lock file.
- **`develop` is still on the old lock file.** The branch `chore/flutter-3.50`
  (off `develop`) holds the same change for it and has passed Lift's suite
  (1,172). It merges when Lift's session is ready to move, because that
  session's `flutter pub get` stops working on 3.41.9 the moment it does.
- **The move to `material_ui` and `cupertino_ui` is held.** Flutter 3.50 marks
  `package:flutter/material.dart` and `cupertino.dart` as deprecated in favour
  of those two packages, and analyze reports it 296 times in Run and mgk_ui
  (and 96 in Lift). The new packages are separate copies of every class, so a
  `ThemeData` from one is not a `ThemeData` to the other, and `packages/mgk_ui`
  cannot serve a moved Run and an unmoved Lift. Both apps and the shared
  package move in one sitting, after both revamps are on `develop`:
  `dart fix --apply` in each, the two packages added as dependencies, and
  `MaterialUiCompatibilityBridge` in the app's builder for the dependencies
  that have not moved. Until then `deprecated_member_use` is set to `ignore` in
  Run's `analysis_options.yaml` and in a new one in `packages/mgk_ui`, so
  `flutter analyze` passes on Codemagic; when it was set, that notice was the
  only one of its kind. The cost is that a newly deprecated call goes unseen
  until the line is removed.

A change to the database also needs `supabase db reset`, `supabase test db`
and `supabase db diff --linked` clean, against the local stack only.

Lift's analyzer errors and failing tests caused by a shared change do not block
a package on `run/2.0.0`. They are written into section 10.

## 8. Later: Run's training in any assistant

**What Matthew means by it (22 December):** Run is listed where an assistant's
users add tools, the way Claude's directory lists connectors, so that what a
runner does in Run can be found and talked about in the assistant they already
use. The runner chooses: Run's own coach, or the coach switched off and their
training read by their own assistant, with Run still doing the tracking.

Two rulings this needs before it is built: whether the connection is free or
part of a paid tier (a runner who brings their own assistant is not paying for
ours), and what "coach off" leaves in the Coach tab.

Wanted, and deferred. Some runners keep their training in an assistant they
already use (ChatGPT, Copilot, Claude). They should be able to record in Run
and ask that assistant about it.

What 2.0.0 does so this is cheap later:

- The lookups of 5.1 are the same questions an outside assistant would ask.
  They are written once, as plain functions over the training data.
- The same lookups, served from our server over the Model Context Protocol with
  sign-in, are what ChatGPT's apps use, and Claude's connectors. Whether
  Copilot can use the same server has not been checked.
- An outside assistant can only read what is on our server, so this needs the
  runner's backup switched on, and its own consent.
- A plain export the runner can hand to any assistant works everywhere and
  needs none of the above. It is the first step.

**What each assistant allows**, read on 22 December 2026 from each company's
own pages (most through a summarising reader, so exact wording is to be checked
before anything rests on it):

| Assistant | Can a runner add Run? | To be listed |
|---|---|---|
| Claude | Yes. A listed connector, or an unlisted one by its address on Free (one connector), Pro and Max | A public server over Streamable HTTP, sign-in by OAuth with PKCE, every tool marked read-only or not, a privacy policy, a support contact, public documentation, a declaration of whether it handles personal health data, a test account. Checked automatically, then listed as "Community". The submitter needs a paid Claude plan. No fee was found, and no page says it is free |
| ChatGPT | By listing. An unlisted server is documented for business and enterprise plans only; personal plans are unclear | A verified developer, a domain check, test cases, a video, a demo login. No "protected health information"; special-category data only where strictly necessary, with consent. No selling or promoting subscriptions, though existing subscribers may sign in |
| Microsoft Copilot | Not in the consumer app, as far as its pages show: it lists only Microsoft's and Google's own services. Organisations on Microsoft 365 Copilot can add one through an administrator | Not open to a consumer app today |

So one server reaches Claude and, with more conditions, ChatGPT. **A runner on
consumer Copilot is reached only by the plain export.**

The smallest build: one stateless server as a Supabase Edge Function, sign-in
through Supabase Auth acting as the OAuth server (in public beta, on every
plan), and three or four read-only tools over the backed-up data. Three things
to settle first. Heart rate is left out to begin with, because OpenAI's health
rule is the main doubt about listing. A connector's token carries the runner's
ordinary rights in the database, so writes have to be refused for it in row
level security. And ChatGPT's sign-in asks for something the beta may not do
yet, so the first trial is an unlisted Claude connector.

Known limits, read from OpenAI's published rules on 22 December 2026: a
ChatGPT app cannot sell a subscription, sensitive data needs explicit consent
and injury notes are best left out, and running the coach on a runner's own
ChatGPT plan is open only to selected partners by application.

### Later too: friends

Said by the owner on 23 December, for after 2.0.0 and not to be built before: runners share their runs and follow their friends' runs, because people are moved by friends. Not photo posts. The profile photo becomes part of the MGKFitness profile, on the account, shared with Lift; for 2.0.0 it is still never uploaded, and it already leaves a kept phone copy with the name (decision 0055).

What it reverses, and must change first: both store listings say "No feed, no followers, no leaderboards, no kudos. It is a training tool, not a social network, and it never becomes one." (`docs/app-store-listing.md`, `docs/play-listing.md`), and the site says the same twice (`web/app/(landing)/content.ts`). At the 2.0.0 submission the listings should at least lose "and it never becomes one". What it brings: an uploaded photo changes both stores' privacy answers; runners seeing each other brings the stores' rules on user content (report, block, someone who acts on reports); sharing a run shares a route and, from 2.0.0, heart rate, so it needs its own yes apart from backup. The lead's advice, not ruled on: friends by invitation only, no public feed, no search.

## 9. Done means

- Every package in 7.2 is done or written out of scope here, with the reason.
- Every plate is redrawn and the screen board shows 2.0.0.
- The privacy policy, the consent sheet, `compliance.md` and both stores'
  privacy answers agree about what is sent, read and written.
- The changelog says what a runner will notice.
- Lift builds and passes on `develop` with the shared changes in it.
- 2.0.0 is live on both stores, `main` holds it, and this page is in
  `history/`.

## 10. What changes for Lift

Every change on `run/2.0.0` to something Lift also uses, added in the commit
that makes it. This is the list the Lift pass works from.

Everything U3 added sits beside what was there. No existing token, default or
theme value changed, so Lift looks and behaves as it did until it takes a piece.

| Added or changed | What it will replace | What Lift does to take it | Package |
|---|---|---|---|
| Added to `AppColors`: `textSoft`, `textBody`, `textQuiet`, `textLabel`, `choiceEdge`, `hairline`, `rowHighlight`, `veil`, `veilEdge`, `fieldVeil`, `groundPhoto`, `ground`, `groundLive`. New beside it: `AppOpacity.disabled` | `textSecondary` and `textTertiary` as text, `bg` as the ground | Use the lighter greys on the darker grounds, together. Every older token keeps its value | U3 |
| Added to `AppRadius` and `AppSpacing`: `bubble`, `bubbleTail`, `screen` | The 20 point screen margin | Set a screen's side margin to `AppSpacing.screen` | U3 |
| `AppType`, `NumeralScale` | The theme's text styles on a direction F screen | Name a style from `AppType` on each `Text`. The theme is unchanged | U3 |
| `ThinNumeral` | `HeroNumeral` | Put the label in plain text above it. Its `semanticsLabel` stands for the unit as well, so write the unit into it. It takes a formatted string and does not count up, so a figure that must tick needs `CountUp` added first | U3 |
| `RuledTable`, `RuledRow`, `RuledHeader`, `RuledCell` | `AppCard` around a list of rows | Rebuild each list as rows and cells. A set log is the obvious first one. Use `RuledCell.drawing` for a cell that is not text, and give a row with more than one figure a `semanticsLabel` | U3 |
| `PillButton`, `PillButtonKind`, `PillButtonSize` | `PrimaryButton`, and `ActionPill` for the main action | Swap the name. `label`, `onPressed` and `busy` are the same. The fill goes from silver to white, and the height from 52 to 56. `DestructiveButton` and `SmallPill` have no new form yet | U3 |
| `CoachBadge` | `CoachAvatar`, and `CoachLetter` beside text | Swap it in beside anything the coach says | U3 |
| `CoachBar` | `CoachButton`, the floating mark | Give each screen one sentence from the coach. It has no unread dot | U3 |
| `IconTabBar`, `screenFoot` | `FloatingNavBar` | Pass the same destinations. Replace `kNavPillHeight` and `kFloatingChromeClearance` with `IconTabBar.heightOf(context)`, which already includes the safe area | U3 `unread` (added 23 December) marks a tab with a dot and has it announced as new; Lift passes nothing and sees no change |
| `PhotoGround`, `ScrimStop` | `PhotoBackdrop`, `PhotoBackdrop.hero` and `ScrimStrength` | Pass an image provider, not a path, and choose the crop and the scrim for each screen. A scrim is a list of `ScrimStop`s, not a named strength | U3 |
| `ChoicePills` | `OptionStack`, only for short fixed answers | Nothing until a screen asks such a question. The coach's own options stay in `OptionStack` | U3 |
| `SegmentProgress` | Nothing. `StepProgress` stays for questions | Nothing. It would suit sets in a session | U3 |
| `MessageComposer` | Each app's own composer (`ChatComposer` in Run) and the field in `CoachSheet` | Pass the controller and the send callback. The caller still decides what an empty message does. It has no `leading` slot, which `ChatComposer` uses for the way back into a collapsed conversation, so that control needs another place or the slot added | U3 |
| `QuestionBubble` | `ConversationBubble`, for the person's side only | Use it for the person's turns and set the coach's in `AppType.answer`. It reads as `You: ...` | U3 |
| `PressScale` takes keyboard focus when it has an `onTap`, and so do `ActionPill`, `SmallPill`, `ProviderSignInButton` and the tiers in `CoachPaywall`. `KeyboardPress`, `FocusRingPainter` and `AppRadius.pillAll` are new | Nothing | Nothing to take: it arrives with the package. Tab reaches these controls, Enter and Space press them, and a white ring shows round the one a keyboard is on. Nothing changes under touch or to a screen reader. Lift's own `PressScale`s with an `onTap` get a ring with 16 point corners: pass `focusRadius` where the shape is another one, and a negative `focusInset` where words stand at the edge | F18 |
| `TabStack` takes the focus from a tab that is not showing | Nothing | Nothing. A text field left focused in a tab loses the focus when the tab is left | F18 |
| `WalkthroughOverlay` holds the keyboard's focus on its card, and gives it back when it goes | Nothing | Nothing. Tab walks the card's buttons and not the screen under the veil. A field focused when a tour starts loses the focus | F18 |
| `PillButton` scales a label that is too wide down to one line, to 13 points at the smallest, then takes a second line, and never breaks a word. It has an optional `icon`, drawn before the label and not read out | Nothing | Nothing. It arrives with the package. Pass `icon` where two buttons have to be told apart at a glance | S9 |
| `ShrinkToFit` with `keep: ShrinkKeep.line` keeps a word whole even below its `minScale`. `ChoicePills` and `ThinNumeral` use it | Nothing | Nothing. A word that was broken in two in very large text is now smaller and whole | S9 |
| `WalkthroughOverlay` takes an optional `card`, which draws the card in the app's own look | The card in `mgk_ui`, once Lift's tour has the new look | Nothing until then: without it the card is the one it was. What is given must scroll, since the overlay limits its height | S9 |
