# Changelog

All notable changes to MGKFitness: Run are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html),
read for an app as [CONTRIBUTING.md](../../CONTRIBUTING.md) › Versions says: a
patch for fixes, a minor for a new screen or feature, a major for a substantial
change.

> **A note on the gap.** This file was written at the scaffold and then not kept
> for roughly 120 commits, because the repo's definition of done did not ask for
> it. The entries below were reconstructed from the ADRs and the commit log on
> 2026-08-21 rather than written as the work happened, so they describe *what
> the app does* rather than every step it took to get there. `CONTRIBUTING.md`
> now asks for a line in the same PR, which is the part that stops this
> recurring.

## [Unreleased]

This is 2.0.0: a redesign, which is what moves the first number
([CONTRIBUTING.md](../../CONTRIBUTING.md) › Versions). Its plan is
[docs/run-2.0.0.md](docs/run-2.0.0.md), and it is built on the branch
`run/2.0.0`, not on `develop`, until it is ready to merge.

### Added

- **The coach can write on the app's own screens, and does not yet.** A review
  of a run just finished, a line on Today, a line on Plan and a few words when a
  training week ends. Any with a figure in it that the app did not send is
  dropped, and the app's own words stay. It is closed until the coach's
  permission says what this sends and a runner agrees to that. What is written
  stays on the phone, goes when you sign out or take that permission back, and
  can be reported with a long press.

### Changed

- **Your coach asks you again before it next answers.** It now sends more than
  when you first agreed: your splits, how hard your runs felt, older runs it
  looks up to answer you, and training it sends without being asked, to write
  your plan's next week. The question says all of it, and what is never sent.
  Until you agree the coach is off and says so. Recording, your log and the
  plan you have work as before. Settings › Privacy & legal takes it back.
- *Back up my data* says that heart rate and calories from Health stay on the
  phone and are not backed up.
- **Home is now Today, and it opens on the session.** The date and the days
  left to your race are at the top. Under them is what to run, as a runner
  would say it (*4 × 1 km*), with every step: the warm-up, the reps and their
  pace, the jog after each and the cool-down. *Start* is under that, then a
  line from the coach about the session, and the week on one line, with a flag
  on race day. Pressing the
  coach's line opens the Coach tab with a question written for you, and nothing
  is sent until you send it. The week's figures, the treadmill run,
  your last run and the weekly chart are further down the same page.
- **In miles, a session has one distance.** An easy run that says 4 mi says it
  again in its steps, and reps are given closely enough to add up: *4 × 0.62 mi*
  is 2.5 mi.
- **The running screen says what to do now.** On a session of reps it names the
  one you are on (*Rep 3 of 4*), what is left of it and what comes next, and the
  pace is the large figure, with a sentence under it: *On pace. Hold 5:04 to
  5:14.* On a free run or a race the distance is the large figure. *Pause*
  and the rest have an icon beside the word. They stay at the foot of the
  screen at every text size, and the screen now works with the phone on its
  side. If your phone can read your heart rate, it
  is there too; if not, nothing is missing from the screen. The start screen
  shows the session's steps, and its time now counts the warm-up and the jogs.
- **You can skip a rep.** On a session with steps, *Skip rep* stands beside
  *Pause*. It starts the next step from where you are, and for a few seconds the
  same button is *Undo*. It works for a jog and the warm-up too. Your distance,
  time, splits and laps are not touched. *Lap* is on the panel you pull up, and
  is beside *Pause* on every other run.
- **Run can talk to you.** With *Spoken cues* on, it says each step as it starts,
  when a rep or a jog is nearly over, and when your pace has been off for a
  while. On any other run it says each kilometre or mile and its pace, and in a
  race what you are on for. It speaks in a voice that comes with the app, works
  with the screen locked and with no signal, and your music goes quiet while it speaks.
  It is off until you turn it on, at the start of a run or in Settings, and you
  can turn it off or on during a run from the panel you pull up.
- **A finished run and a finished race have a new page.** Your route is drawn on
  the photograph, with the distance or the race time under it, then the coach's
  line, a record if you set one, and your figures by name. The map of the
  streets is further down, and opens over the whole screen. Where they were
  measured, the page also shows your average and highest heart rate, your
  active energy in kcal, and the average heart rate of each split. Pressing the
  coach's line writes a question for you in the Coach tab and sends nothing.
- **"How did it feel?"** A run just finished asks, with four answers: *Easy*,
  *Fine*, *Hard* and *All out*. A press saves it and a second press takes it
  back. The form for adding or correcting a run asks the same question where it
  had a scale of 1 to 10. A number you gave before stays as it was until you
  press an answer. A run opened from your log says how it felt when it has an
  answer.
- **Splits are a mile each if you use miles.** They were a kilometre each with
  a pace per mile. The splits on a finished run, the pins on its map, the
  sections of a 5K race and the splits on the running screen now count miles.
  Runs already in your log are shown that way too. A split's average heart rate
  is worked out from the kilometres it covers. A run with no route shows no
  splits in miles. Nothing changes in kilometres.
- **The coach has its own tab.** The tabs are Today, Plan, Coach and You, and
  the C that floated over the other three is gone, with the line it said on
  Home. The conversation keeps its place and a half-written message while you
  look at another tab, and the tab's icon changes when the coach has noticed
  something new. A change it suggests is a small table, now and instead, with
  *Change it* and *Keep* under it.
- **The coach can look things up.** Ask about a run from last month, a week of
  your plan or your best times, and it asks your phone for that before it
  answers. It says what it is looking at while you wait, and under the answer
  what it looked at. It is given distances, times, paces, splits, how a run
  felt, and that a run was a race with its official time. It is never given
  your route, your notes, your heart rate or a run's name.
- **A question the coach could not take is kept.** If your subscription has ended
  or your permission is needed, the tab shows what to settle, and your question
  is back in the message box when you have. If this phone and our server do not
  agree about either, it says so and what to try.
- **The coach knows your week.** It is told each session with its steps, what
  you ran against it, and your last run's splits and the effort you gave it.
- **Opening the coach asks for nothing.** Without a subscription the tab says
  what needs one and what stays free, and *See the plans* goes
  straight to the plans. If your permission is still needed, the tab says so
  and waits for you to press *Continue*.
- **A question asked from another screen opens the Coach tab**, and closes the
  run it was asked from.
- **An earlier conversation reads back on the Coach tab's own page**, and a
  long answer fades out before it reaches the title.
- **You has the new look**, and its title matches its tab. Your distance leads
  the page as one large figure, and your records, your goal, your past plans
  and your runs are plain tables in place of cards. A run's distance has a
  column to itself, so a month of them can be compared at a glance.
- **Adding and correcting a run has the new look too.** Each line has its field
  beside it, Effort is two rows of five so every number is big enough to press,
  and what is wrong with a figure is said in white rather than in red.

- **Plan shows what you ran beside what was planned.** The race and a line of
  your weekly distance are at the top, and pressing them opens the whole block.
  Under them the week is a table: each day, its session, how far the plan asked
  for and how far you went, with a total. *Adjust this week* and *Calendar* are
  under it. Pressing a day opens that session with every step, under the name
  Today gives it. A line from the coach about the week is there too, and
  pressing it opens the Coach tab with a question written and not sent. In race
  week the total is the training before the race.
- **The calendar, a week and the whole block are in the new design too.** The
  block lists each week's distance and its long run. A plan for a far-off race
  names its base weeks and folds them, so the build is not eighty rows down.
- **Arriving and signing in have the new look.** The welcome leads with a
  photograph and says one thing, the coach's introduction looks like the Coach
  tab it leads to, and every step of signing in keeps its button and any error
  above the keyboard. On a small phone or with large text, the way back stays
  on screen. What is asked, and when, has not changed.
- **The plans and your account have the new look.** The page that sells the
  coach stands on the same ground as the Coach tab's door, and its two tiers are
  two lines of one table with the price as the largest figure in each. Account
  leads with your name, then your details and your subscription as plain tables.
- **Settings, the legal pages and deleting your account have the new look.**
  Each is one column of plain tables, readable with large text and with the
  phone on its side. If a backup or a payment has failed, that is marked beside
  the line it is about. The privacy policy is set larger, and its parts are
  headings to a screen reader. What each page does has not changed.
- **Setting up a plan is one pass, not two.** What the coach understood is shown
  under each answer as you give it, and pressing a line puts that one answer
  right. The long form at the end is now a short table of what the plan is built
  from, with one button. A race less than six weeks off is said straight away,
  with both ways on, in place of after the last question. Distances are in your
  own unit, where the form was always in kilometres. What a plan is built from
  has not changed.
- **A day is picked on the app's own calendar**, for a race and for a run you
  add yourself. The week starts on the day your phone says it does, a day that
  cannot be picked is dimmed, and the button names the day you are choosing.
- **An answer the plan cannot use says what to change**, in your own unit: *A
  plan needs at least 5 km a week to build on.* Choosing to keep your runs
  without a plan ends on *Start without a plan*.
- **Saying how your race went, and the end of a plan, have the new look.**
- **Your new plan arrives in the new look**, its weeks as one large figure.
- **On an iPhone with iOS 26 or later, a run also measures heart rate and active
  energy.** Heart rate needs a sensor that Apple Health takes it from, such as
  AirPods Pro 3 or a watch. The average, the maximum, the average of each split
  and the energy are kept with the run. They are not backed up to your
  MGKFitness account and not sent to the coach. The run is also sent to Apple
  Health to be saved as a workout. Health is asked for this once, on the way to
  the start screen, and a run records exactly as before if you say no or nothing
  is worn.
- **The privacy policy, the terms and the Health questions say what 2.0.0
  does.** What the coach is sent, asked and unasked, has a part of its own.
  Heart rate and calories from Apple Health stay on your phone, a finished run
  is saved to Health as a workout, and turning backup off turns it off for your
  account. Settings and the first conversation name everything Health is asked
  for, where they named steps alone. The medical disclaimer says the app does
  not watch your heart rate for signs of a problem.
- **The tour points at the four tabs**, and says plainly that a day's run comes
  with a plan and that asking the coach needs the subscription.
- **The Android app is built with newer tools:** Gradle 9.5.0, the Android
  Gradle Plugin 9.3.1 and Kotlin 2.4.20, which Flutter 3.50.4 asks for. Nothing
  in the app changes.

### Fixed

- **A run that never started recording no longer shows 0.00 km.** The screen
  says what stopped it and what to do, and nothing else.
- **"The race could not be saved" has room of its own.** It covered your splits,
  and went away by itself.
- **Marking a race opens with the time in view.** The official time now comes
  before the race's name.
- **Marking a run as a race of another distance no longer fails.** Choosing
  *Other* on a run that was not yet a race broke the sheet.
- **The new buttons, rows and tabs work from a keyboard.** Tab reaches them,
  Enter or Space presses the one it is on, and a white ring shows which that
  is. In 2.0.0's new design Tab had passed over them. Nothing changes under
  touch.
- **The tour lights your week on a small phone.** With a plan it lit the tab bar
  in front of the week instead. On a day with no start button, its last line no
  longer says to press one.
- **A long price stays in one piece on the Subscribe button,** with its
  "/month", in place of breaking between them.
- **Your plan keeps its days when you travel.** On a phone taken west, a plan
  began a day early and race day moved to the day before. Plans already on
  your phone are put right too.
- **Race day is the day you chose** in a plan set up before 2.0.0, some of which
  kept a time with the date.
- The whole block, the line over your plan and the calendar give a week the same
  distance: what its days add up to. The block could be a kilometre out, and
  did not show a week you had changed.
- A plan built around regular runs asks for the distance you already run. A
  parkrun or club night with no distance given to it was added on top of the
  week, so 30 km a week came out as 40, and the plan said 30 over it. A runner
  whose regular runs are all the days they run is no longer given one more.
  One with no distance is never cut to a token kilometre by the others.
  Weeks already written stay as they are, and are now described as what they
  add up to.
- **A week you change on its own page is changed on Today too.** Today went on
  showing the week, and the day's session, as they were.
- **Opening a week of your plan no longer waits for its backup.** With backup
  on and a poor connection, Today and Plan could sit loading over a week that
  was already on the phone. The upload now finishes behind the screen, or is
  given up on after 30 seconds.
- **A conversation with the coach stays with the account it was had on.** What
  had been said, what the coach remembers of it and a plan it was still writing
  could outlast the account, or reach the phone after its data had been removed
  from it, and the next account would find them there. They no longer do, and a
  past conversation left open closes when the account goes. The
  same account signing back in finds its conversation where it was, except for a
  reply that was still loading when it signed out.
- **Signing out with no signal removes your data when you asked it to.** With
  *Also remove my data from this phone* on and no connection, it signed you out,
  removed nothing and did not say so. It no longer waits for our server either,
  or for Google's sign-out.
- **A name saved as you sign out does not come back.** On a slow connection it
  could be put back on a phone whose data had just been removed, and the coach
  would use it for the next runner.
- **Signing in while another account's backup is still being fetched brings back
  yours.** On an empty phone it brought back nothing until the app was next
  opened.
- **A route cut off while it was being backed up is finished the next time the
  app opens.** It was left as it was, so a new phone would have brought back part
  of the route and no splits. Runs already like that are put right too.
- **Your plan and what the coach remembers are caught up in the backup when the
  app opens.** Only your runs were. If the signal went while a plan was being
  saved, or you turned backup off and on again, a new phone could have come back
  with your runs and no plan.
- **Opening an old phone no longer changes a plan week you have changed on your
  new one.** With both on the same account, the old phone could put its own
  version of this week over the backup's. A session marked on the new phone also
  keeps its time when it is brought back.
- **A backup still going up when you sign out stops there.** If somebody else
  signed in on the same phone before it had finished, the rest of your runs,
  routes included, could be saved to their account.
- **Nothing is backed up while your data is being deleted.** Turning backup off,
  or deleting your account, while runs were still going up could leave some of
  them on our server.
- **Turning backup off turns it off for your account, not just this phone**
  ([ADR-0054](docs/decisions/0054-backup-off-is-off-for-the-account.md)). It
  deleted what we had stored, and another phone still signed in with backup on
  sent it all up again. That phone now stops, and says once that backup was
  turned off on another phone. Turned off with no signal, it is off and deleted
  the next time the app opens with some, even if another phone has turned backup
  on since.
- **Deleting your account and keeping this phone's copy keeps your runs and
  plan, and not what you told the coach**
  ([ADR-0055](docs/decisions/0055-a-kept-copy-passes-on-the-training-not-the-coach.md)).
  The next account to sign in on the phone was given your coach conversations,
  injury notes, name and photo too.
- **A backup still being fetched when you sign out goes no further.** It went on
  arriving on the phone, even after its data had been removed.
- **The calendar opens on this week,** whatever the length of the plan or the
  size of your text. Later in a long plan it could open several weeks away.
- **Plan keeps up with your log.** A run you had just recorded, added, corrected
  or deleted, and a week the coach had changed, did not show there until the
  app was opened again.
- **A week's heading in the calendar is the sum of its days.** For weeks further
  off it could be a kilometre or more out. A new plan's biggest week and longest
  run are now read off the same days.
- **Near the end of a plan the calendar shows the weeks before this one,**
  instead of a blank space.
- **Distances on the Plan screens are never cut off,** on a small phone or in
  larger text.
- **A plan that ends the week before its race says when the race is.** Some
  plans built before 2.0.0 do. In race week the last week no longer shows a day
  of it as today.
- **What you said before withdrawing your permission is not lost to the
  coach's memory.** Nothing is sent while it is withdrawn, as before; if you
  give it again before closing the app, the coach catches up.
- **Opening the Coach tab and typing nothing no longer uses up the coach's
  allowance.**
- **Asking the coach something while it is still answering no longer loses the
  question.** The conversation stays as it was and the new question waits in
  the message box.
- **A race plan reaches race day**
  ([ADR-0052](docs/decisions/0052-a-race-plan-ends-in-race-week.md)). Many race
  plans ended the week before the race, every one built on a Monday among them,
  and race day showed a long run. The last week is now always the week of the
  race. Plans already saved stay as they are.
- **A race more than 24 weeks off can be planned**
  ([ADR-0053](docs/decisions/0053-a-far-race-gets-base-weeks-first.md)). It was
  refused, with a message saying the race was too close. The plan now opens with
  easy base weeks at the distance you already run, then builds for 24 weeks to
  race day.

## [1.1.0] — released 2026-10-30, build 33

Submitted to both stores on 30 October 2026 from the commit tagged
`run/build-33`, promoted to `main` alone. App Review approved it without a
rejection, and the App Store released it by itself at 16:57 UTC the same day;
Play's production track has it. The first version numbered by the
rule that a new feature moves the minor number
([CONTRIBUTING.md](../../CONTRIBUTING.md) › Versions,
[ADR-0046](docs/decisions/0046-a-version-is-submitted-once.md)).

### Added

- **A tour of the app after the coach's intro**
  ([ADR-0050](docs/decisions/0050-run-tours-the-app-after-the-intro.md)).
  On *Get started*, once the coach has met you, it lights Home's Today card,
  your week, Plan, Profile, Settings and the coach's C one at a time, with a
  line from the coach beside each, and ends on the button that starts a run.
  It starts nothing. *Skip* ends it anywhere. *I already have an account*
  goes past it, and an update from 1.0.x does not play it.
  *Settings › Show me around* plays it again.

## [1.0.2] — submitted 2026-10-29, build 32

Submitted to both stores on 29 October 2026 from the commit tagged
`run/build-32`, promoted to `main` alone, with Lift 2.0.1 still on `develop`.

### Changed

- **Signing in with email asks for the address first**
  ([ADR-0047](docs/decisions/0047-email-first-a-code-to-confirm-a-name-on-the-account.md)).
  *Continue with email* takes the address alone, then shows the one step it
  needs: *Welcome back* and the password, *This address signs in with Apple*
  (or Google) with that button, or *Create your account*. A new account's
  password needs 8 characters, a number and a symbol, ticked off as it is
  typed, and the account is confirmed with a 6-digit code from the email,
  typed into the app. There is no sign-in or sign-up switch to choose first.
  A wrong password is called a wrong password, *Forgot your password?* says
  which address the link went to, a likely typo gets *Did you mean …?*, and
  no connection keeps what was typed. The address is on every step, with
  *Change*.
- **The name is the account's.** The email form no longer asks for one: a new
  account meets the coach, who asks what to call you, with your first name
  from Google already typed in for a Google account and nothing asked after
  Sign in with Apple. It is kept as the account's `display_name`, which Google
  cannot overwrite, and the name Run kept before is copied across once.

### Fixed

- **When the coach's server finds no permission on your account, Run asks
  again** rather than showing *The coach hit a problem*, or quietly building
  a plan without the coach
  ([ADR-0036](docs/decisions/0036-the-coach-asks-before-it-sends.md),
  amended 27 October). It happens when you agreed with no signal and the
  answer had not reached your account yet, or took it back on another phone.

## [1.0.1] — released 2026-10-19, build 31

Submitted to both stores on 16 October 2026 from `1acf955` (tag
`run/build-31`). Google Play published it the same day. App Review approved
it on 19 October, with the *Run Coach* group and both subscriptions in the
same submission, and it released itself at 19:45 UTC.

1.0.0 (build 29) was rejected by App Review on 16 October 2026 (guideline 4,
Sign in with Apple), and never released on the App Store; it was live on
Google Play from 5 October. 1.0.1 is the first version on the App Store and
the second on Play.

### Added

- **A race has its own finish**
  ([ADR-0049](docs/decisions/0049-a-race-is-a-run.md)). A run near 5K, 10K,
  half or marathon asks "Was this a race?", and any outdoor run can be marked
  as one. A race leads with its time, official where you add it, with what
  your phone had beside it; says whether it is your first or fastest at the
  distance; shows how you ran it, half by half and 5K by 5K, measured against
  the course rather than the phone's longer reading; and, when a plan was
  aimed at that day, the training behind it. The run on a plan's race day is
  marked for you, and saving its time closes the plan. Race results are
  backed up with the run.
- **Race on the start screen.** Choose Run or Race before you set off, and a
  race's distance. The run counts down to the finish and says what finish
  you are on for at your pace so far, and it is marked as your race when you
  stop. On a plan's race day it opens on Race.
- Settings › About says the app is open source. *Source code* (AGPL-3.0)
  opens Run's code in the public repository, and *Report a problem* opens an
  email to support with the app and its version already written in, for
  anybody who wants to tell us something is wrong without going near the
  code. Lift's Settings has the same two rows.

### Changed

- Splits on a run with more than five fold to one line: a small chart of every
  kilometre, the fastest and the slowest, and "Show all". The heart-rate
  column only appears when a split has a heart rate, so a run without one no
  longer ends every row in a dash.
- A race counts as its own time in Profile's figures and in "Fastest … yet",
  not the shorter stretch the phone measured inside it: a half marathon run in
  2:00:30 no longer shows as 1:57:40.
- Kilometre markers on a run's map no longer pile up where a route passes the
  same spot twice. A marker that would sit on an earlier one is left out, and
  zooming in brings it back.
- The records card lists each record beside its own time. With several set at
  once it used to show only the shortest one's, so "Fastest 5K, 10K and Half
  marathon yet · 25:16" read as a 25-minute half marathon.
- The sign-in screen says which app it is and whose account: Run's icon and
  name above *MGKFitness Account*, where it said *MGKFitness Profile*. Lift's
  sign-in draws the same head with its own icon, from one shared piece, so the
  two cannot drift. The title shrinks to fit a small phone rather than
  wrapping, and "sign-in" no longer breaks across two lines.
- The sign-in is laid out as Lift's: a photograph at full strength above
  (the night road), the choices at the foot on the dark it fades into, and the
  terms and privacy line under them on every step. The list of what an account
  gives is gone from the sign-up, as Lift's sign-in has none.
- Delete account calls the login an *MGKFitness account* too, where it said
  *MGKFitness profile*. The privacy policy says *account* too, in the app and
  on the published page, from 16 October 2026.
- Delete account asks how much, as Lift's always has: *Delete this app's
  data*, or *Delete my whole MGKFitness account*, which erases what Lift holds
  as well and the login itself. Until now the second meant emailing us. It is
  the suite's shared screen: the app's icon and name at the head, the same
  choice cards, login note, phone-copy switch and outcome sentences as Lift's.
  A login kept because Lift uses it no longer comes with an address to email
  for the rest, and a login that could not be removed shows the warning icon.
  The privacy policy's deletion paragraph describes both choices, in Lift's
  words, where it said to email us for the rest.
- The paywall is the suite's, as Lift's: one screen that fits without
  scrolling, with Run's icon and name where the decision is made, three short
  benefit lines that open their detail on tap, the two tiers side by side
  with Coach chosen to start, and one *Subscribe* button that names the chosen
  price. The renewal terms are one line, with Restore, Terms and Privacy at
  the foot. Coach is labelled *Recommended*, the coach's own C sits beside
  the app's name, everything read to decide sits on charcoal, and the
  photograph is the night road rather than the fog.
- The coach is headed by Run's icon and "Coach", as Lift's is, and waits on a
  breathing orb with *Thinking…* rather than three dots. The message field
  says *Ask your coach*.
- The coach sheet is the suite's, Lift's design: glass over a photograph
  (the night road) where it was a solid panel, the header floating over the
  conversation, and 0.88 of the screen where it was 0.62. The bubbles are
  Lift's: the coach's replies are boxed rather than text beside a mark, and a
  proposed change to the week sits under its reply. The suggested questions
  are centred under a lead line. Holding a reply still reports it, an error
  is said under the message it belongs to rather than above the field, and
  the close button is called *Close*.

### Fixed

- Signing in with Apple no longer leads to "What should I call you?". The
  coach's first conversation skips the name for an Apple account, and the
  coach goes without one unless you add it in Settings. App Review rejected
  1.0.0 for asking (guideline 4, 16 October 2026).
- Signing in after meeting the coach no longer plays the whole conversation
  again on the next launch. The meeting is recorded against the account, and
  the name you gave the coach goes to it if it has none.

## [1.0.0] — submitted 2026-10-02, build 29

Submitted to the App Store and Google Play on 2 October 2026, both from
`9204036` (tag `run/build-29`); the date here is the submission's. Google Play
had it live by 5 October. App Review rejected it on 16 October (guideline 4),
so it never went on sale on the App Store: 1.0.1 replaced it there.

It is the first version, so everything the app does is listed under it.

> **A second note on the gap.** This file stopped being kept again after build
> 14. The block below was written on the day of the submission from the build
> tags, the decision records and the release plan, and it itemises builds 26 to
> 29 only. Builds 15 to 25 are in
> [`docs/history/app-store-1.0.0-record.md`](docs/history/app-store-1.0.0-record.md)
> and the tags `run/build-17` to `run/build-25`, not here.

### Builds 26 to 29 — what the store builds added

- **A run's distance, time and pace while the phone is locked.** A Live
  Activity on the iPhone's lock screen, and a notification on Android, which
  Android 16 does not show on the lock screen unless the runner turns that on
  (ADR-0045).
- **The start screen shows where you are**, with a GPS line that says when the
  fix is good, and what today's session asks for: its pace, about how long,
  the effort and how it should feel.
- **A map that is ready before Start and sharp on a phone.** The basemap is
  Esri's, credited on the map; the phone keeps the tiles it has shown and loads
  the ones around the runner when the app opens (ADR-0043).
- **Race week is a week of its own**, with race day on the plan as the race
  and the runs before it short and easy (ADR-0044).
- **Adjust this week** on the Plan tab, not only inside an opened week.
- **A run can be deleted**, from its edit form, and is removed from the backup
  with it.
- **A treadmill run can be added from Home**, as a row on the week tile.
- **A launch animation**, and tabs that slide instead of cutting.
- **The coach's line on Home opens out of its mark, is held long enough to
  read, and closes back.**
- **Sign in with Apple and with Google**, beside email and password, and a new
  email address is confirmed before it can sign in.
- **The coach asks before it sends anything** to the AI provider, says what is
  sent and what never is, and the permission can be taken back in Settings
  (ADR-0036). A coach reply can be reported by pressing and holding it.
- **The phone's training belongs to one account** (ADR-0035), deleting an
  account clears the phone as well as the server, and a run interrupted by the
  app being killed is recovered at the next launch.
- **The paywall says what each tier buys**, links to managing the subscription,
  and Premium is a better AI model for replies and a bigger allowance
  (ADR-0041).
- **The privacy policy is in the app**, the same text as the published page,
  and the terms of use are linked from it.

### Build 14 — the build 13 field test's answers

- The in-run map pans, and following is a mode: a pan parks the camera and a
  recentre control puts it back. Rotation stays declined (ADR-0022).
- A third resting place on the in-run panel: a strip showing distance and time
  with the map full screen.
- Icons on the in-run controls, and a chequered finish flag where the route
  ends.
- One floating nav pill, shared by Run and Lift from `mgk_ui` rather than
  hand-written twice.
- A plan starts on the coming Monday, so week one no longer opens with days
  already spent.
- Profile says where the runner's training actually is, and paints from the
  phone before the network.
- The restore announces itself once per sign-in rather than on every token
  refresh, and reports the runs it added rather than the runs it fetched.
- The coach's tier is re-read when the app comes back, so a withdrawn
  subscription closes the door without a relaunch.
- The run start screen draws a map instead of the word "Finding you".

### Removed

- `NSHealthUpdateUsageDescription` from `Info.plist`. The app requests read
  access for workouts and steps and nothing else, so this described a
  permission the binary never exercises — Guideline 5.1.1. It goes back in the
  same commit as the write, not before.

  **It went back, and not with a write.** App Store Connect refuses an upload
  that links HealthKit without the key (error 90683), so 1.0.0 carries it
  while writing nothing to Health. The read list is steps alone: workouts came
  off it on 2026-09-29.

### Added

**Recording a run**
- GPS run recording that is offline-first: the device owns a run in progress and
  points are persisted as they arrive, never held only in memory.
- Two accuracy gates rather than one — 50 m to draw a point on the map, 20 m
  before it is allowed to affect distance.
- Live route map, automatic kilometre splits, and manual laps.
- Climb and high point computed from the trace and stored with the run, and
  reported as absent rather than guessed from GPS altitude. **Absent is what
  they always are today** — see the note under *After the finish line* below.
  This line previously claimed "barometric climb on devices with a barometer",
  which the app has never had: `altitudeMeters` is written null on every fix,
  and the `CMAltimeter` channel the code's own comments referred to was never
  built. The refusal to substitute GPS altitude was real; the barometer behind
  it was not.
- An in-run screen built as one surface: a full-bleed map with the numbers on a
  glass panel over it, distance as a hero numeral, and two resting positions for
  the panel rather than three.
- A pace band showing where the current effort sits against the session's
  target, with hysteresis so the verdict does not flicker.
- Android as a supported target, with a foreground service so a run survives the
  screen locking.

**The coach**
- Training plans generated from a conversation rather than a form, validated
  in Dart before anything is shown — the model proposes, the validator disposes.
- Plans have a shape derived from what the runner said (block, horizon, rhythm,
  log), and prescribed distances are round numbers in the runner's own unit.
- The coach appears as a mark at the app shell rather than as a tab, and speaks
  in a conversation that carries validated proposals inline.
- Effort briefs and pace bands computed locally, so they render with no signal.
- Weekly adaptation: a week can be adjusted or swapped, and the plan reconciles
  every missed week rather than only the latest.
- **A conversation is a session, not one endless transcript.** It ends after
  30 minutes of silence, whether the app was closed in between or merely put
  down, and a suggested question always starts its own. Reopening the app the
  next morning opens on nothing rather than on yesterday. Before this, the dock
  restored whatever was last spoken in — which is how the coach came to answer
  "You ran 10 km in 60 minutes yesterday" about a run logged a week earlier
  (ADR-0025).
- **Previous conversations are kept and readable**, from a history button in the
  conversation sheet. Read-only: saying something new starts a new conversation.
- **Past conversations reach the coach by recall, not by replay.** A few of the
  runner's own turns that match what is being asked, each rendered with when it
  was said and under a paragraph saying they are recollections rather than the
  current picture. `recall()` had been built with the memory and called by
  nothing; this is its first caller.
- **Every run in the coach's brief carries when it happened**, and the brief
  tells the coach not to describe a run as more recent than its date, or to
  describe one that is not in the log.
- **A coach with no runs logged is told to say so** rather than describe one,
  including the case where a run was mentioned in conversation and never logged.
- **The coach is told where the race is in plain words**, so a block past its
  date no longer reads as "-2 days out from the event". On race day it is told
  to keep it short; afterwards it is told to ask how it went, once, and to wait
  for the answer. Races the runner has finished are carried in the brief with
  the times they ran.
- **The coach asks before anything leaves the phone** (ADR-0036). The first
  time a runner opens the coach, asks it anything or builds a plan, a sheet
  says where their training goes — OpenRouter, and the AI model provider
  behind it — what is sent and what never is, and asks. "Not now" sends
  nothing. The answer is kept per account and can be taken back in Settings ›
  Privacy & legal. The conversation now shows the medical disclaimer too, which
  only the plan flow did before, and a signed-out runner tapping the coach
  mark is asked for an account first instead of meeting a paywall that could
  not sign them in.
- **A coach reply can be reported from where it was read.** A long press on
  any of the coach's replies, in the conversation or the plan intake, opens a
  short report: a reason — harmful or unsafe, wrong or misleading, offensive,
  something else — and an optional note. It is kept with the account for
  review. A report that does not send says so and keeps what was written.

**Race day, and the end of a plan** (ADR-0027)
- **Race day is its own moment.** The Today card reads "Race day" over the
  distance and a Start button that says what it starts, rather than the same
  prescription-and-effort-cue it draws on a Tuesday. From ten days out the card
  carries a countdown above the session — a taper week that says why it is
  small — and the day before is named rather than counted.
- **A result, read from the log and confirmed by the runner.** A run recorded on
  the day fills the sheet in; the time can be corrected before it is confirmed,
  because a chip time and a GPS time disagreeing is normal rather than an error.
  Both are kept and shown, and the race distance is the distance entered — a
  marathon is 42.195 km however far the weaving added.
- **The plan ends.** Something finally writes `plans.status = 'completed'`,
  which the schema has documented since it was written and nothing had ever
  produced: a block used to end by being quietly superseded the next time
  somebody built a plan.
- **A runner who never races does not carry the plan forever.** Race day passing
  leaves the card asking for fourteen days; after that the app closes the plan
  itself from the run log. Injury, a cancelled event and an entry never made all
  land here, and no screen uses the word "abandoned".
- **A finish screen**, assembled from what already existed: the result laid out
  the way a finished run is, the block arc drawn complete for the first time,
  the weeks and runs and distance inside the plan's own window, and one line
  from the coach — derived in Dart, with the conversation a tap away for the
  part that needs judgement.
- Past plans on Profile carry the time they were for.
- Schema 10 adds `plans.finished_at` and `plans.race_time_s`, nullable and not
  backfilled. Neither has a counterpart in the `run` Postgres schema, so the
  Supabase mirror does not carry them — the gap is documented at the seam,
  beside the ones `runs.steps` and `elevation_max_m` already leave.

**Elsewhere**
- Home, Plan and Profile tabs, with lifetime totals, records, training standing
  and the full run log.
- **Personal bests at 5K, 10K, half marathon and marathon**, on Profile beside
  the longest run and the fastest pace. A best is the fastest *continuous
  stretch of that distance inside a run*, found by sliding a window over the
  trace — never the whole run's time. The 23 Aug test run covered 10.18 km in
  58:28 and its real 10K was about 57:25, so the easy version would have
  understated a runner's own record by a minute and said nothing about doing it
  (ADR-0026). Both window edges are interpolated, and a window never spans a
  gap in the trace: the straight line across a hole is a line nobody ran.
- The window runs once, when the run finishes, beside the splits and the
  elevation figures that come out of the same walk over the trace. Computing it
  when Profile opened would mean reading every point of every run in the log on
  every visit to a tab.
- **A run with no route sets no record**, and the whole-run time is not
  substituted for it — a hand-entered marathon and a measured one are different
  kinds of evidence, and one records table cannot hold both. The records card
  says so in a line, but only for a runner it could actually confuse: somebody
  with a run long enough to have set a record that set none.
- All four rows are on the page from the first launch, empty. A runner who has
  never run 10 km sees the 10K row with a dash in it — the row names a distance,
  it does not claim a time.
- Records for runs recorded before this existed are computed on upgrade, from
  traces already on the phone. Unlike the step count in the version before, this
  is not the app inventing a figure: it is the same window over the same
  evidence, so the answer is the record rather than an estimate of it.
- The lifetime **time** figure scales to fit instead of clipping. Past a hundred
  hours it gained a character and drew straight through the streak beside it,
  and a `Text` inside a bounded box clips in silence.
- Account deletion scoped to the app asking, with an export beforehand.
- Health integration designed for absence: a denied read is indistinguishable
  from no data, so it is never an error state.

**After the finish line**
- **A record is called out where it was set.** “Fastest 10K yet”, above the
  numbers that contain it, with the rule stated beside it — a best set inside
  a longer run is otherwise surprising, since somebody who ran 12 km is not
  expecting to be told about a 10K. Strictly faster than everything before it,
  never on a tie, and one line however many were set at once: a marathon can
  set three, and three banners would bury the run under its own confetti.
- **The route draws itself on, and the distance counts up.** An hour of running
  arriving over a second, which is the one moment this screen has to be an
  arrival rather than a record. Only when a run has just finished — opening
  last Tuesday from the log is looking something up, and a route that redraws
  itself every time is a flourish that has outstayed its moment. Both jump
  straight to the finished state when the platform asks for reduced motion.
- Everything follows the head of the line while it draws: a kilometre pin the
  line has not reached, or an endpoint at a finish not yet drawn, is a mark on
  a route that does not exist. On a closed loop that mistake hides under the
  start marker, so it is asserted rather than left to the eye.
- **A run completed screen.** Pressing Finish now arrives somewhere: the run
  summary, headed *Run complete* and dated *Just now*, with the route, the
  numbers, the coach's read of them and the splits. It used to pop the screen —
  an hour of effort ended with the display going away.
- **The route with a pin per kilometre**, each carrying the time it turned over
  and how far into the run that was. The pins and the splits list come from one
  walk over the trace, so a pin and its row can never disagree.
- **Splits are kept.** They were computed live for the in-run readout and stored
  nowhere, so a finished run had none; they are written to the device when the
  run finishes, alongside its distance and time.
- **A run opened from the log brings its trace with it**, which is what lets the
  summary draw a route for a run that was not just recorded.
- **A word from the coach on the run, and a way to keep asking** — the note is
  one true sentence by design, and *Ask your coach about this run* is the way
  past that, at the moment the answer is worth the most.
- **Steps on the summary, read from Health.** A GPS trace cannot count steps, so
  nothing did — Strava's summary for the same 10 km said 8,468 and ours said
  nothing. The run's own window is asked of Health when the run finishes, after
  the run is already safe on the phone, so a slow or refusing Health store costs
  a pause on the Finish button and nothing more. Absent far more often than not,
  and absent is drawn as no tile: a denied read is indistinguishable from no
  data, and `0` would be a claim that somebody who just ran 10 km took no steps.
- **Elevation gain is kept, and the route's high point is kept beside it.**
  Climb was computed on every fix for the in-run readout and stored nowhere —
  the splits' bug exactly — so an hour of watching it tick up ended with a
  summary that had no column to read it back from. It is written when the run
  finishes now, from the same walk over the trace as the distance and the
  splits. The maximum sits beside it because it answers a different question:
  hill repeats are enormous gain over an unremarkable high point, and one long
  climb is the reverse. The two elevation tiles are named apart for the same
  reason. **Both stay empty for now**, and honestly so: elevation comes from a
  barometer or it does not come at all (ADR-0024), and the app has no barometric
  source yet — GPS altitude is wrong by enough to invent a few hundred metres of
  climb on a flat run, so it is not substituted. Everything from the trace to
  the tile is built and waiting on `CMAltimeter`.
- Health is asked once, in onboarding, for everything the app reads — workouts
  and now steps. A permission sheet arriving at the end of a first run, in front
  of somebody who has just stopped and wants their numbers, is the version of
  this that does not ship.

**Home**
- **The last run is read against the session it answered.** For a runner paying
  for a coach, Home shows what was asked for beside what was done — 9 km
  threshold at 5:10, against 8.6 km at 5:22 — and says whether the session was
  answered rather than whether the runner did well. The interpretation is the
  coach’s job and it has a conversation to do it in.
- **The free product keeps every number that is the runner’s own.** Distance,
  pace, time, history and the year are never gated: a tracker that hides your
  own pace behind a paywall is not a tracker. What is bought is the coach’s
  reading of them, which only exists when a coach set the session — so a
  runner with no plan is never shown a lock at all.
- **Longest run, fastest pace and runs logged left Home for Profile.** They are
  facts about a career on the screen a runner opens to find out about a day.
- **Home is a grid of tiles, each carrying one fact.** It was a wordmark, one
  session card and then two-thirds of a screen of nothing. It now holds today,
  the week, four squares of the runner's own record — last run, runs logged,
  longest run, fastest pace — and a note from the coach, in that order, over the
  charts that were already there.
- **A week tile**, with the seven days across the top and two figures under
  them. With a plan those are sessions done and distance covered, and it ends by
  naming the next session and the day it falls on. The *Next ·* line moved here
  off the rest-day card, where it was the only place in the app that said it.
- **A tile for the coach that is always on the page.** It used to be dropped
  whenever the coach had nothing notable to say — which is exactly the state a
  runner on day one is in, so the one surface saying anybody is paying attention
  was missing from the screen somebody decides on. It is held open now, saying
  what will land there, and it claims nothing about training it has not read.
- **The last run, the furthest and the quickest are on the front page**, one
  figure each rather than the three-row log Profile already owns properly.
  Tapping the last run opens it.

### Changed

- **The app opens without an account, and asks for one where it buys
  something.** `AuthGate` used to return the signed-out flow whenever there was
  no session, putting recording, the log, the year and Profile all behind an
  email and a password — for nothing, since the on-device database has been the
  source of truth since the scaffold. The intro is the door now, and it ends on
  a working tracker with nothing signed in. An account is raised at exactly two
  points: asking for a plan, because the coach costs money per request, and
  turning on backup, because that is the entire thing an account does for a
  database that already works offline
  ([ADR-0019](docs/decisions/0019-onboarding-is-two-moments.md)).
- **Backup after the first runs, rather than at a launch nobody asked for.** A
  runner with no account is asked once, after their **second** recorded run,
  when the phone holds a log they would mind losing. One run is a trial; asking
  at launch would be asking permission to store data that does not exist, from
  somebody who has not watched the app do anything. Saying yes raises sign-up —
  the dialog says so before it is tapped — and an abandoned sign-up writes
  nothing, so the question comes back rather than being counted as a refusal
  ([ADR-0012](docs/decisions/0012-backup-is-consented-restore-only-adds.md)).
- **Settings stops assuming there is an account.** It was written when every
  runner had one. Now it leads with *You* — the name the coach was given, and
  when the runner started — and the account section states the position instead
  of printing an address that is not there. Sign out and Delete account appear
  only when there is something to sign out of or delete; in their place is one
  row naming the two things an account actually buys. The account actions also
  moved up under their own heading, having sat below the unit picker.
- **A runner with no plan gets a Home about their running, not about the plan
  they have not bought.** Free Home was a plan Home with the contents taken out:
  a card headed *No plan yet* over an empty screen, which is the counter-signal
  [ADR-0019](docs/decisions/0019-onboarding-is-two-moments.md) names for its own
  reversal, in as few words as it is possible to put it. Every permanent tile
  now answers off the run log when there is no plan behind it — today is the run
  they have done or the one they have not, and the week counts runs where a plan
  would have counted sessions. Same tiles, different facts, no outline of
  something they were never offered.
- **Home's empty state states its structure.** Following the Profile tab: every
  figure is held open at a dash with a line saying what will fill it, because a
  dash is an absence where `0.0 km` would be a claim.
- **"TODAY" over "Threshold" was two headings and no sentence.** The eyebrow is
  a date now — *TODAY · MONDAY 24 AUG* — and the line under it names the
  activity with the hour on it: *Afternoon threshold run*. The Start button
  keeps the plain name, because "Start · 9 km afternoon threshold run" is
  nobody's sentence.
- **One clock for the whole of Home.** The header carried a private copy of
  `timeOfDayName` with the same three words and the same two boundaries, kept in
  step by hand — two answers to "what time of day is it" in one app, waiting for
  somebody to move one boundary and give a header reading *Evening* over a card
  reading *Afternoon easy run*. There is one function and one reading of the
  clock per build.
- **A session is named for the activity, not the physiology — and dated only
  where the app knows the date.** "Threshold", "Easy" and "Recovery" name an
  intensity; on their own they tell a runner how hard and never what they are
  doing. Every kind now reads as something a person does — *Easy run*,
  *Threshold run*, *Long run* — and where the hour is genuinely known, on
  today's session and on a run already recorded, it is named as an occasion:
  *Afternoon easy run*. A planned Wednesday four days out gets no time of day,
  because it does not have one yet. The runner's own word for a session still
  beats all of it.
- **The Plan tab is the week, and nothing beside it claiming to be the plan.**
  The card headed "The whole block" sat under the week at the same weight and
  read as a second, competing plan. The block view survives — it is still the
  only place the shape of nine or sixteen weeks can be seen — and is now reached
  by tapping the goal at the top of the tab, which is the line ("week 3 of 9")
  that raises the question. Its arc and the sentence describing it moved onto
  that screen, and it is no longer headed with block vocabulary for runners on
  plans that have no block.
- **A profile with no runs on it shows what it is going to say, not that it has
  nothing to say.** The page collapsed to a single "No runs yet" card over bare
  background, which reads as an app that is broken rather than one that is new.
  The lifetime figure, the runs / time / streak row, both records, the coach's
  read and the log now all render before the first run, with their figures held
  open as dashes rather than filled in with zeroes — a zero is a claim, a dash
  is an absence. The one sentence worth keeping moved into the lifetime card,
  where it captions the totals it was always describing, and *Add a run* is
  reachable from an empty log instead of being hidden behind having already
  recorded one (ADR-0019).
- **The in-run screen leads with the numbers, and the map earns its area.**
  During the first 400 m — or three minutes, whichever comes first — the panel
  carries the session's effort brief, and hands that height back to the map once
  the route has a shape worth the space.
- **The coach holds its verdict until the run has earned one.** Every run starts
  from a standstill, so the first rolling pace is an acceleration; until the
  warm-up threshold passes, the screen says it is still finding your pace rather
  than telling you to speed up.
- **On an easy, recovery or long session the pace band is a ceiling, not a
  corridor.** Running under it is the session working, so only "ease off" is
  offered. On threshold, marathon pace and time trials both directions apply.
- **The pace rail names its ends** — slower on the left, faster on the right,
  with the unit — because a pace runs backwards to every other number on the
  screen.
- On a planned session the third figure counts down what is left instead of
  averaging what has passed.
- The whole app now answers a touch: controls settle under the finger and tick,
  screens arrive rather than appear, and both pages move through a transition.
- A kilometre turning over, and the signal dropping, are felt as well as shown —
  the two things that matter to somebody who cannot look at the screen.
- **A run cannot be ended from the running state.** Lap, Pause and Finish sat
  side by side with Finish as the filled one — the loudest, most findable
  control on the screen, and the only one of the three that cannot be undone.
  While the run is going there is Lap and Pause; Finish appears once the runner
  has paused, and Resume is the prominent one when it does.
- **The RPE figure is gone from the in-run screen.** A number on a ten-point
  scale is a thing to convert before it is a thing to act on. The sentence
  underneath already says how the session should feel, in words that survive
  being read at a glance while moving; the scale itself belongs on a session
  brief, read before the run.
- **The weekly load block is gone from the in-run screen.** Nobody eight
  kilometres into a Sunday long run needs to know what Thursday looks like.
  Where the week stands is Home's question.

### Fixed

- **Adding a run shows the unit on an empty Distance field.** It appeared
  only once you tapped into the field, so nothing said whether it wanted
  kilometres or miles.
- **A run that never started no longer shows today's session.** When
  location stopped a run before it began, the panel still carried the
  session's effort text and "To go 5.00". It now shows the problem, what
  was recorded (nothing) and Close.
- **Before a new plan starts, the Plan tab's header and the coach say so.**
  The header read "112 days · week 1 of 16" over a week headed "Starts
  Monday 5 Oct", and the coach was told the runner was already in week 1. The
  header now reads "112 days · starts Monday 5 Oct", and the coach is told the
  plan starts on that date and nothing is set before it.
- **A week that cannot be opened says so in plain words.** Opening a week
  from the calendar when the phone could not read it showed the app's own
  internal error text.
- **Strength days stay in the plan after the app is reopened.** A week kept
  its strength days only while it was still in memory; read back from the
  phone, every strength day was a rest day, and Home said "Rest day" over a
  gym day. Weeks written before this update cannot get theirs back; the next
  week the plan writes keeps them.
- **The plan calendar opens with this week at the top.** A few weeks into a
  plan it opened with "This week" and its dates tucked under the header.
- **The coach's consent sheet shows when there is more to read.** On a small
  phone "Never sent" and how long things are kept were below the fold with
  nothing to say so. The foot of the text now fades while there is more, and
  stops once you reach the end.
- **Confirmations at the foot of the screen are dark, like the rest of the
  app.** "Withdrawn. Your coach will ask before it sends anything." and every
  other one arrived as a white bar with dark text.
- **The weekday chips on the plan's confirmation screen show M and W
  whole.** On a 393pt iPhone both were drawn with their right edge faded out.
- **The start screen names today's session the way Home does.** It read
  "6.00 km · easy" one tap after Home said "6 km", and showed two kinds by
  their code names ("marathonPace", "timeTrial"). It now reads "6 km · easy
  run".
- **The spinners on Resume and Finish while a run saves sit clear of their
  labels,** and Resume's is no longer dark on the grey of a disabled button.
- **A run that location stopped before it began offers only what applies.**
  With location refused, off, approximate or failing at the start, the run
  screen showed Resume and Finish over a run that had not started. It now
  shows the problem's own fix (Continue or Open Settings, where one exists)
  and Close, which leaves without asking about progress there is none of.
- **The medical notice's "I understand" is full width**, like every other
  step's main action, and the panel behind it reaches the bottom of the
  screen instead of stopping short of it.
- **Adding a run by hand no longer opens on errors, or on Treadmill.** "How
  far did you go?" and "How long did it take?" showed in red before anything
  had been typed; a field now says what is wrong once you have typed in it or
  left it. Kind starts on Outdoor.
- **A run's note shows on its summary.** The note was only in Edit, so a run
  the app recovered after it was closed mid-run gave no sign of it where the
  run is read. The summary now shows "Recovered automatically", or whatever
  note the run carries, under the numbers.
- **The backup screens no longer list heart rate.** The backup prompt and
  Back up my data named heart rate among what is backed up; the app records
  none. A heart rate typed into a run by hand still goes with that run, as the
  privacy policy already says.
- **Account's payment-failed line starts its sentence with a capital.** It
  read "Your last payment did not go through. the App Store is retrying it".
- **The days before a new plan starts say so.** A plan starts on the coming
  Monday, and until then Home set that weekday's session from next week as
  today's ("5 km today") and counted "0 of 7" against it, while the Plan tab
  headed next week "This week" and lit the same day of it as today. Home now
  says when the plan starts and what comes first, sets nothing for today and
  counts the week from your runs; the Plan tab and the calendar head that week
  "Starts Monday 5 Oct" with no day lit.
- **A race too close to plan for is caught before anything is built.** The
  confirmation screen says a plan needs six weeks before race day, under the
  date, and holds Build my plan until the race moves later or comes out
  ("Build without a race"). If the builder refuses a plan anyway, it says why
  in plain words rather than printing its own error, and offers a way back to
  the details instead of a Try again that would fail the same way.
- **A run the phone stopped halfway is recovered, not lost.** If the app was
  killed during a run -- iOS reclaiming memory, a swipe from the app switcher,
  a reboot, a crash -- the run stayed on the phone, invisible, forever. The next
  launch now finishes it from the route it saved and marks it "Recovered
  automatically"; a run with no route saved is removed. Pauses are saved as they
  happen, so a recovered run's time leaves them out.
- **Back during a run no longer hides it.** On Android, Back closed the run
  screen while GPS and the recording notification carried on, with no way back
  to the run. Back now asks whether to finish or discard.
- **Tapping Finish twice no longer leaves a blank screen.** The second tap
  closed the app's home screen as well as the run. Finish now answers once, and
  the run is saved before the backup upload starts rather than after it ends.
- **Allowing location mid-run carries on with the same run.** After location
  was refused and allowed again mid-run, the app started a second run over the
  first, lost the first half and counted every point twice.
- **A plan never puts a session on race day, in any week.** The check only ran
  for the first two weeks a plan wrote; the weeks written later, and the weeks
  rewritten from a chat, were never checked.
- **A race less than six weeks away is refused, not built wrong.** A plan
  needs six weeks; a nearer race used to get six weeks anyway, with race day
  somewhere in the middle and the taper after it.
- **Day counts are right across a clock change.** "Yesterday", "in 3 days" and
  the dates the coach is told were a day short across the spring change.
- **Precise Location off says so.** With approximate location, the run screen
  showed "Acquiring GPS" for the whole run and saved nothing. It now asks for
  Precise Location in Settings (iPhone; Android does not report which it has).
- **A killed update can no longer break the database.** An app update that was
  interrupted while upgrading the phone's database left it unreadable on every
  launch after. The upgrade now completes or leaves the old version intact.
- **This app's coach no longer touches Lift's.** Tidying old coach
  conversations deleted Lift's old ones too, which stopped Lift's coach
  remembering anything new; and restoring onto a new phone brought Lift's
  coach conversations into this app, where they were sent to the coach as
  running history. Both now reach only this app's conversations.
- **The paywall stops telling you nothing was charged when it cannot know.**
  Every refusal from the store read "That did not go through. Nothing has been
  charged." -- including a payment still pending, which may well be charged, a
  dropped connection, and a subscription you already had. Each now says what
  happened: the payment is pending, there is no connection, or your store
  account already has the subscription and Restore purchases is the way to it.
  A restore finishes on "Restored." rather than "Payment went through".
- **Deleting your account while subscribed says the subscription goes on.**
  Deleting the account does not cancel a subscription, and the screen never
  said so, so a runner could delete everything and keep paying. It now says
  "Deleting your account does not cancel your subscription. Cancel it in
  Google Play, or it will keep renewing." (or the App Store), before you
  confirm and again afterwards, with a link to manage it.
- **Account has a "Manage subscription" link, to the store that bills you.**
  It said to cancel in the store and linked nowhere, and it named the store the
  app was running on rather than the one charging: an App Store subscriber
  signed in on Android was told to cancel in Google Play. The link opens this
  app's subscription in Google Play, or Apple's subscriptions page.
- **A subscription bought after signing out goes to an account, not to the
  last one.** Signing out never detached the store, so a purchase made signed
  out -- or before a new sign-in had reached the store -- was credited to the
  account that had left, and whoever paid got nothing. Signing out now detaches
  it, buying or restoring needs an account signed in, and the paywall offers a
  way to sign in when it refuses.
- **Deleting your account no longer leaves the phone ready to upload it all
  again.** The phone's yes to backing up survived the deletion, so signing back
  in -- or making a new account on the same phone -- sent every deleted run
  straight back. A deletion now resets that answer, removes this app's settings
  from a login kept for Lift, and erases this phone's copy too unless you
  switch that off; the screen says which. It also stopped telling runners who
  use Lift that their login had been removed when it had been kept, and says so
  honestly when a login could not be removed.
- **A second account signing in no longer gets the first one's training.** The
  phone's runs, plan, coach conversations, photo and name said nothing about
  whose they were, so the next account to sign in saw all of it, the coach
  briefed itself from it, and the launch backfill pushed the first runner's runs
  and routes into the new account. The phone now knows whose training it holds,
  and a different account is asked first: erase this phone's training and
  continue, or sign out. Nothing is restored or uploaded until it answers. A yes
  to backing up now belongs to the account that gave it, and signing out can
  also remove your data from the phone (off unless you turn it on).
- **A subscription that has run out closes the coach, even if the store's
  final word never arrives.** A cancelled subscription stays live until an
  expiry notice ends it, and if that notice was lost nothing else checked the
  date — a lapsed test subscription kept the paid coach for seventeen days.
  The app and the server now both read the expiry date, a day late on purpose,
  so a renewal that is still on its way does not lock out somebody who has
  paid.
- **The name the coach is given is not forgotten on the way to the first screen
  that uses it.** Removing the account left the runner's name with two homes and
  a wire between them that was built at both ends and joined at neither:
  `AuthGate` read the name off the install store into a field it never passed
  on, so the coach greeted a runner it had just been introduced to as a
  stranger, and sign-up asked for a name they had given five minutes earlier.
  The name is now read account-first and install-second, written to both
  wherever it changes, and editable in Settings with no account at all — which
  it was not, because that row read and wrote auth metadata only.
- **A sign-up raised from inside the app dismisses itself.** `SignInScreen` was
  written as a state of the signed-out flow, where a session swaps the whole
  subtree for the shell and there is nothing left to close. Raised as a route
  over a running shell — which is how the plan gate raises it — nothing popped
  it: the runner completed the sign-up they had been asked for and sat on the
  finished form, with the plan they wanted behind a back gesture nobody had
  mentioned.
- **Backup cannot be switched on without an account to attribute it to.** The
  switch would have read "On" while every push failed on a row-level policy —
  a promise the app could not keep, made by the one section whose whole job is
  not making those. It raises sign-up first, and writes nothing if that is
  refused. Withdrawal is never gated: consent has to be at least as easy to take
  back as it was to give.
- **The countdown stops being a countdown at zero.** The Plan header read
  "0 days · week 16 of 16" on race day and "Event passed" after it — a
  subtraction carried all the way to the screen, and a shrug at the most
  significant day in the block. Both now say what the day is.
- **The wheel picker's numerals are Inter.** `CupertinoPicker` wraps its
  children in a `DefaultTextStyle` carrying San Francisco, so the one control in
  the suite made of nothing but numbers was drawn in a different typeface from
  every other number on the screen. Invisible on an iPhone until the two are put
  side by side; a column of placeholder boxes anywhere the family is absent,
  which is how it was found. Fixed in `packages/mgk_ui`, so Liftio's coach
  screen gets it too.
- **A prescribed distance is a whole number, on every screen that shows one.**
  Plan said "4 km" and Home said "4.1 km" for the same Tuesday, because nine
  surfaces formatted the session by hand instead of going through the one
  function that decides what a prescription reads like. Underneath, the
  whole-kilometre grid the plan documented was never applied when a session was
  generated, so the stored number really was 4,137 m. Sessions are now generated
  onto the grid and every surface reads it the same way. Distances a runner
  actually covered keep their decimal — a 10.18 km run is not a 10 km run.
- **The training log is read from the phone, not from the backup.** A recorded
  run appeared only if it had been successfully mirrored to Supabase, so a run
  that was complete and correct on the device was shown nowhere if the runner
  had declined backup, if the push failed, or if the read itself failed — and
  none of the three said so. The first real 10 km run recorded with this app
  vanished overnight that way. History now reads the on-device database, which
  was the source of truth all along, and Supabase is the mirror ADR-0012 always
  described (ADR-0023).
- A backup that fails is written down and reported in Settings, next to the
  switch that offered it, instead of being swallowed by a `catch` and forgotten.
- The live pace no longer survives the fixes it was computed from: when the
  signal goes, it dashes instead of holding its last value beside a distance
  that has stopped growing.
- A refused location permission that can be asked for again now offers to ask
  again, instead of sending people to the system Settings app.
- The coach says nothing at all on a screen that has just reported it is
  recording nothing.
- The pace marker keeps showing *by how much* when the effort is well outside
  the band, instead of pinning to the end of the rail.
- Button labels are set in Inter, like the rest of the app, instead of falling
  back to the platform's own font.
- Autopause was removed: it stopped runs that had not stopped.
- **The in-run countdown counts against what the runner was told.** A 7 km
  session reads as "4 mi" on Plan, and the third column converted the stored
  number instead — so the same session opened at 4.35 under a plan that said 4.
- **And it goes past the prescription instead of stopping at it.** The figure
  clamped at zero under a heading still reading TO GO, so running further froze
  it at `0.00` and a suggestion read as done-or-failed. The label changes to
  PAST and the figure counts up again, because a prescription is a suggestion
  and running past one is a decision rather than an overrun.
- **The black band at the foot of the Plan tab.** The shell reserved 64pt of
  bottom padding for the floating coach mark, on top of the room every tab
  already leaves for it. Home and Profile ignored the reserve outright; Plan's
  `SafeArea` spent it as a viewport inset, so the last card was cut through
  mid-row and the strip beneath it showed the backdrop's near-opaque foot as a
  full-width band. The reserve is gone; the per-tab clearance that was always
  doing the work stays.
- **The backup switch no longer claims nothing leaves the phone.** The empty
  Plan tab, the backup screen and the in-app privacy policy all said, in one
  form or another, that nothing left the phone unless backup was on. The coach
  sends a summary of the runner's training to the AI provider whatever the
  switch says. All three now say what the switch decides — our servers — and
  the backup screen admits the phone's own backup can hold a copy.
- **What Health is asked for is what Health is used for: steps.** The Health
  prompt, the intro and Settings promised to bring in runs recorded on a watch
  and show them to the coach; nothing ever imported a workout, and steps never
  reach the coach. Workouts are no longer requested, and every sentence about
  Health now says it reads the step count over a run recorded here. Buttons in
  front of a system permission prompt say "Continue" rather than "Allow",
  the Health write string says the app never writes, and sign-up no longer
  lists the coach as something a free account gets.
- **The profile photo is described as it is: never sent to us or to the
  coach.** Account, the photo permission string and the privacy policy also
  said it was kept out of backup, so a new phone would start again with
  initials. Nothing kept it out: the phone's own iCloud or Google backup can
  carry it, as it can the rest of the app's data. The policy's "your phone is
  the only copy" gets the same correction.
- **The privacy policy catches up with the app.** It says the coach asks before
  anything reaches the AI provider and where that is taken back, that a
  reported reply is kept for review and deleted with the account, that a
  conversation also sends up to four older messages the coach recalls, and
  that a note written on a run is backed up with it. Dated 29 September 2026,
  and the published pages no longer carry a "DO NOT PUBLISH" banner that had
  outlived its reason.

[Unreleased]: https://github.com/MGKCodes/mgk-fitness/commits/main
