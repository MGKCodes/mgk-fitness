# Lift 3.0.0

One large update: Lift's own look on every screen, the coach as a tab, and
heart rate and calories from the phone's health store. No 2.0.2 in between.

What was ruled, and when:

| Ruling | Where it is written |
|---|---|
| One progression rule: reps first, then weight | [0007](decisions/0007-a-session-opens-on-reps-first-then-weight.md) |
| A plan's day is a saved workout | [0008](decisions/0008-a-plans-day-is-a-saved-workout.md), [0009](decisions/0009-once-a-week-is-said-not-refused.md), [0010](decisions/0010-a-routine-is-offered-before-a-plan-is-built.md) |
| The coach speaks first | [0011](decisions/0011-the-coach-speaks-first-from-the-apps-own-sums.md) |
| Lift's own look: the sheet, heavy figures, the bar | [0012](decisions/0012-lift-has-a-look-of-its-own.md) |
| Four tabs, the coach one of them | [0013](decisions/0013-the-coach-is-a-tab.md) |
| Health figures stay on the phone and the coach does not see them | [0015](decisions/0015-health-figures-stay-on-the-phone.md) |
| Health is a package both apps share | [0016](decisions/0016-health-comes-from-a-shared-package.md) |
| "How did it feel?" after a session adjusts the next | [0014](decisions/0014-how-a-session-felt-tempers-the-next.md) |

## The picture to build to

`test/plates/lift_mix.dart` draws the nine screens that were accepted. Run it
from `apps/mgk_lift` and read the PNGs in `plates/`:

    flutter test test/plates/lift_mix.dart

Those are drawings with typed figures. A real screen matches their layout and
weight, and departs from them wherever the real screen has more to say than
the drawing did: more sets, a longer name, an empty state, an error.

## The pieces

In `lib/src/design/` (`design.dart` exports them). Drawn from the real widgets
by `test/plates/lift_pieces.dart`.

| Piece | For |
|---|---|
| `LiftType`, `CapLabel`, `HeroFigure` | Type: the black cut, tracked capitals, the leading figure |
| `SetSheet`, `SheetLine`, `SheetSquare` | A session as lifts down and sets across |
| `SlabButton` | The button. One filled to a screen |
| `FigureTile`, `MoveChip` | The figures that sum a session up, and the mark that says a lift moved |
| `showConfirmSheet` | The one question before something is deleted or thrown away |
| `showLiftSheet`, `MenuSheet` | A sheet on plain ground, and what a "More" button opens on it |
| `CoachFrame` | The coach's line, opening the conversation |
| `LoadedBar`, with `BarLoad` in `tracking/domain` | The bar as it has to be loaded |

From `mgk_ui`, unchanged: `IconTabBar`, `CoachBadge`, `PhotoGround`,
`PressScale`, `AppColors`, `AppSpacing`.

## The pieces of work

One at a time, each on the branch `lift/3.0.0`, each with plates of the real
screen.

| | Piece | State |
|---|---|---|
| L0 | The design pieces | Done |
| L1 | The shell: four tabs, the coach as one, the walkthrough's steps | Done |
| L2 | Today | Done |
| L3 | A set, and the rest between sets | Done |
| L4 | Finished, with "How did it feel?" | Done |
| L5 | Plan | Done |
| L6 | Coach: the conversation, and a proposed change as rows of the sheet | Done, but for a proposed change in the conversation, which needs the coach function |
| L7 | You | Done. A past session shows what Health measured (H2); You itself has no health figures |
| L8 | The screens behind those: workouts, history, a movement, settings, sign in, the sales screen, photos, the menus and the questions asked before something goes | Done. The steps of signing in, the sales screen's cards, the deletion choice and the question asked of a second account are drawn in mgk_ui and take only Lift's type, fields and buttons |
| H1 | Health: the ask, and what is read | Dart side built and tested; native side uncompiled; first proven at a device build |
| H2 | Heart rate in a session, and the workout saved to Health | Dart side built and tested; native side uncompiled; first proven at a device build. When a workout runs is [decision 0017](decisions/0017-a-workout-belongs-to-a-session-that-is-being-trained.md) |

## Settled on 2026-12-29

Matthew's answers to what the rebuild left open, where they are not plain from
the screens themselves:

- **You outlines the days the plan still has to come**, on its four weeks of
  squares. He asked for it, and it is built. Today and later days only: a day
  gone by is never marked as planned or missed, and a day that was trained
  looks the same whether it was planned or not.
- **The consent sheet stays as it is.** *Not now* is the same size as *Agree*.
- **The dash in the first plan question is still there.** The same text is sent
  to the coach, so it is reworded when the coach function is next touched, and
  not before.
- **A stale lift is swapped from Plan.** This sends the coach the day's lifts
  with no session under way. The AI disclosure spoke only of a swap "during a
  session", so he approved a new line on 29 December: "When you ask to swap a
  movement, during a session or from your plan: what you asked, and the
  movements in that session or that day." It is in `legal_copy.dart`,
  [ai-disclosure.md](ai-disclosure.md) and the page on the site, which shows it
  once the site is next published. **Nobody is asked again for it** (his
  ruling, the same day): it is the same kind of thing going to the same place,
  and Plan's Swap asks anybody who has not agreed. The app now tells the coach
  a swap came from Plan (`from_plan` in the request), and the coach function
  has an opening of its own for it, so it is no longer told "The lifter is
  mid-session". **That half waits for the function to be deployed**: until it
  is, the flag is ignored and a swap from Plan is answered as before.

## Health: what is needed outside the code

The iPhone half is written and has never been compiled or run. It is one
Swift file in `packages/mgk_health`, shared with Run, which the app's
`AppDelegate` registers as Lift
([decision 0016](decisions/0016-health-comes-from-a-shared-package.md)). What
a phone has proved is the order of the calls, in a test build of Run.

### Before the next iOS build, or signing fails

Lift now asks for the HealthKit entitlement. A profile is a snapshot of the
App ID's capabilities, so the one in use does not carry it.

- [ ] Apple Developer › Identifiers › Lift's App ID › tick **HealthKit** ›
      Save. Leave *Clinical Health Records* off. Check that Sign in with Apple
      is still on.
- [ ] Apple Developer › Profiles › *Lift MGKFitness App Store* › Edit › choose
      MGKFitness's own certificate, **the one expiring 2027-09-30** (Apple
      offers every certificate in the team and has picked the wrong one
      before) › Save › Download.
- [ ] Codemagic › iOS provisioning profiles › delete the old one and upload
      the new one under **the same reference name**. Lift's profile is
      uploaded by hand and is not fetched. The steps are as in
      [store-setup.md](store-setup.md), 7b.

### What the Dart side settled, and what it left

- Lift's iOS target went from 13.0 to 15.0, to match Run: the `health` plugin
  (13.2.0) needs 14.0. That ends updates for phones on iOS 13 and 14. Android's
  went from API 24 to 26, which the plugin needs, and ends them for Android 7.
  Matthew agreed both on 2026-12-29.
- The words of the question and of the sheet in Settings were approved by
  Matthew on 2026-12-29. The question has one button, *Continue*: he took
  *Not now* off it, for the reason in decision 0017.
- The drawing's row for body weight was dropped: nothing in Lift would show it.
- A session opened again after the app was closed, and one forgotten
  overnight, have their rules in
  [decision 0017](decisions/0017-a-workout-belongs-to-a-session-that-is-being-trained.md).
- Starting a workout may end one another app is running, as a comment in Run's
  code warns. A lifter recording on a watch would lose theirs, or have the
  session in Health twice.
- iOS never says that reading was refused. A refusal looks like no data, so
  the screen shows nothing and gives no reason.

### On a phone

iOS 26 or later, with something worn that measures heart rate.

- [ ] The build compiles, signs and uploads.
- [ ] The Health sheet appears once, asks for heart rate, active energy and
      workouts and nothing else, and shows Lift's two sentences. It does not
      come back at the next session.
- [ ] The first workout may bring a second question, about workout data while
      the phone is locked. Try both answers.
- [ ] A reading shows within about fifteen seconds of the session starting.
- [ ] Readings go on with the phone locked, through a rest of several minutes
      and with Lift behind another app. Run also has location to keep it
      awake. Lift has only the workout.
- [ ] The rest alert still fires, with the phone locked and unlocked.
- [ ] Take the sensor off: the reading goes away after about fifteen seconds.
      Put it back: it returns.
- [ ] Pausing, if Lift offers it, stops the figures counting, and resuming
      starts them again. Lift has no pause today.
- [ ] Finishing gives average and highest heart rate and calories, and the
      summary is not held up for more than about six seconds.
- [ ] **The calories are believable for a whole lifting session.** A developer
      reported this API giving wrong calories for strength training on an iOS
      26 beta, and no confirmed fix was found. Compare with a watch, or with a
      session in Apple's Fitness app. If they are wrong, do not ship them.
- [ ] The workout is in Health as traditional strength training, indoor, with
      the right start and end, once.
- [ ] Finish with the phone locked. From iOS 26.4 the save can return nothing
      and no error, so the workout may be missing. The app must not claim it
      was saved.
- [ ] Refuse everything: the session logs and finishes as before, with no
      figures, no zeros and no error.
- [ ] Discard a session: nothing is saved to Health.
- [ ] Leave a session for an hour with no set, phone locked: the workout ends
      by itself, and finishing the session still gives its figures.
- [ ] Close the app in the middle of a session: iOS may keep the workout until
      Lift is opened again. After opening it nothing is left running and
      nothing was saved.
- [ ] Below iOS 26: no sheet, no figures, and the session works.
- [ ] Run still measures a run, with both apps installed.

### Before release

- [ ] **The two purpose strings** in `ios/Runner/Info.plist` are approved. They
      describe H1 and H2, so no build goes to review without both.
- [ ] **The privacy policy gains a Health paragraph**, here, in the app's copy
      and on the site together, with a new date. *Draft for approval, not
      published anywhere:*

  > **Apple Health.** On an iPhone with iOS 26 or later, and only if you allow
  > it, Lift reads your heart rate and active energy from Apple Health during
  > the sessions you record, to show your heart rate and calories on each
  > session. Heart rate needs something you wear that measures it and passes
  > it to Health. We never receive these figures. They are kept on your phone,
  > they are not part of the backup to our servers, so signing in on a new
  > phone does not bring them back, and they are never sent to the coach or to
  > any AI provider. They are not used for advertising and are not shared with
  > anyone.
  >
  > If you allow it, each session you record is also saved to Apple Health as
  > a workout, with when it started and ended and what Health measured during
  > it. Your iPhone also asks to let Lift read workouts, because Apple needs
  > that before it measures heart rate. Lift does not read or import your
  > other workouts. A workout saved to Health is yours from then on, and other
  > apps you let read Health can see it. Deleting a session, your account or
  > Lift itself does not remove it: delete it in the Health app. To stop Lift
  > reading or saving, use Settings › Privacy & Security › Health on your
  > iPhone. Your sessions log the same without it.
  >
  > On Android, Lift asks for no health permissions.

- [ ] **App Store Connect, App Privacy.** Matthew answers the form. What the
      app does: heart rate and active energy are read on the phone, shown on
      the phone, and never sent to us or to anyone else. Apple counts data as
      collected when it leaves the device, and the form has no answer for
      data that does not. *Health* and *Fitness* are already answered Yes in
      [store-listing.md](store-listing.md), for injury notes, coach messages
      and logged sessions, so check that those answers still stand and that
      their notes do not suggest heart rate is among what is collected.
- [ ] **The listing and the review notes.** Apple's guideline 2.5.1 asks an
      app to say in its description that it uses HealthKit. Say what it reads
      and saves, and that it needs iOS 26 and something worn. In the review
      notes say where Health is asked for, and that the app works when it is
      refused.
- [ ] **Screenshots**, only if one shows heart rate or calories: it must be a
      screen the app really has, and must not suggest the phone measures heart
      rate by itself.

### Android

Android gets no health figures in 3.0.0. Lift's manifest has no health
permission and none is to be added, so there is no health permission to
declare to Play for this. The existing health apps declaration, that Lift is a
fitness tracker, stays as it is in [store-listing.md](store-listing.md). If the
shared package's plugin adds a health permission to the merged release
manifest, it has to be taken out there: read the merged one, not only ours.
Run's merged one, with the same plugin, has no health permission. It gains one
exported service, `HealthDataSdkService`, from Google's Health Connect library.
Lift's has not been built and read yet.

## Rules for whoever builds a piece

1. **Nothing is lost.** Everything a screen does today it still does, or the
   report says what went and why. Read the screen and its tests before
   changing either.
2. **Tests move with the screen.** A test that pinned the old layout is
   rewritten for the new one. A test that pins behaviour stays. No test is
   deleted to make a run pass.
3. **Narrow and large.** Every rebuilt screen is tested at 320 by 568 and at
   twice the text size, with no overflow.
4. **Nothing under 13**, and `LiftType` for type.
5. **Plates of the real screen**, in `test/plates/`, in a file not named
   `*_test.dart`, with figures from fixtures. Look at every one.
6. **Lift only.** Not `packages/`, not `supabase/`, not `apps/mgk_run`, not
   `tool/screen_board.json`.
7. **One Flutter command at a time**, and only the test files touched:
   `flutter test --no-pub -j 2 <files>`. The whole suite is run once, at the
   end of a piece, by the lead.
8. Flutter 3.50.4: `export PATH="/c/dev/flutter-3.50.4/bin:$PATH"`.
9. Plain words on screen. No dashes used as punctuation.
