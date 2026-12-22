# Heart rate proof

A test build, never merged. It answers one question on a real phone before any
of the heart rate work in [run-2.0.0.md](run-2.0.0.md) section 5.5 is built:
when this app starts a running workout on an iPhone with iOS 26, does heart rate
from AirPods Pro 3 reach it live, and is the active energy at the end
believable?

The build adds a row at the top of Settings, **Heart rate proof (test build)**.
It opens one screen that starts a workout session, shows what arrives, and saves
or discards the workout. Recording a run in the app is unchanged. Nothing on the
proof screen is stored by the app, logged or sent anywhere. "End and save" puts
one workout in Apple Health.

## What the research found

Read on 22 December 2026.

**The API.** An iPhone app can run its own workout from iOS 26:
[`HKWorkoutSession(healthStore:configuration:)`](https://developer.apple.com/documentation/healthkit/hkworkoutsession/init(healthstore:configuration:)),
its [`associatedWorkoutBuilder()`](https://developer.apple.com/documentation/healthkit/hkworkoutsession/associatedworkoutbuilder()),
and an [`HKLiveWorkoutDataSource`](https://developer.apple.com/documentation/healthkit/hkliveworkoutdatasource)
on that [builder](https://developer.apple.com/documentation/healthkit/hkliveworkoutbuilder).
The order here follows [Apple's sample for iPhone](https://developer.apple.com/documentation/healthkit/building-a-workout-app-for-iphone-and-ipad)
(from [WWDC25 session 322](https://developer.apple.com/videos/play/wwdc2025/322/)):

1. Create the session, builder and data source, and set both delegates.
2. `startActivity(with:)`, then begin collection.
3. On each `workoutBuilder(_:didCollectDataOf:)`, read
   `statistics(for:)`: the most recent quantity for heart rate, the sum for
   active energy.
4. `stopActivity(with:)`, wait for the `stopped` state, end collection,
   `finishWorkout`, then `end()`.

Apple also suggests `prepare()` and a three second countdown, so a sensor can
connect before the clock starts. This build does not do that, so its time to
first reading is the slow case.

**Permission.** The sample asks to save workouts and to read what it shows.
[Apple's page for AirPods Pro 3](https://support.apple.com/en-gb/guide/airpods/dev1b40fb47d/web)
says a third-party app needs to read heart rate and to read and record workouts.
This build asks for those and active energy. The app can learn whether it may
save. [It can never learn whether it may read](https://developer.apple.com/documentation/healthkit/hkhealthstore/authorizationstatus(for:)):
a refusal looks like no data.

**Plist and entitlements.** The two Health purpose strings and the HealthKit
entitlement, all of which the app already had.
[Apple's table of background modes](https://developer.apple.com/documentation/xcode/configuring-background-execution-modes)
lists `workout-processing` for watchOS only. Apple's iPhone sample declares
`processing` instead, without explaining it. This build adds neither, so it also
tests whether a session alone keeps the app running. The app's existing
`location` mode does not help here, because the proof does not use location.

**The lock screen.** Health data is normally closed to apps while the phone is
locked. Session 322 says that iOS asks, the first time a workout session starts,
whether the app may use workout data while locked.

**Where heart rate comes from.** The phone has no sensor.
[Apple's page for the session](https://developer.apple.com/documentation/healthkit/hkworkoutsession)
says it needs an external one, and session 322 names Bluetooth heart rate
monitors and Powerbeats Pro 2. Apple documents no call that starts the AirPods
measuring. The support page says to connect them, wear at least one, and start a
workout in the app. The Heart Rate switch in the AirPods' settings must be on.
With an Apple Watch on as well, iOS picks the better source from moment to
moment.

**Others have it working.** These are developers' own reports, not Apple's:

- [One open source app](https://github.com/cagnulein/qdomyos-zwift/pull/6315)
  counted 105 readings from AirPods Pro 3, about 5 seconds apart, 33 of them
  during 165 seconds with the phone locked.
- [Another](https://github.com/endurain-project/endurain-flutter/pull/23)
  reports live readings with the screen locked on iOS 27.0, with none in the
  first few seconds. It was recording location at the same time.

**Known problems.** The Apple forum threads could only be read through search
extracts, so open them before relying on the detail.

- [Calories](https://developer.apple.com/forums/thread/792607): a report from an
  iOS 26 beta. The extract says walking and running looked right, and that
  strength training and jump rope were wrong. No confirmation of a fix found.
- [Saving while locked](https://developer.apple.com/forums/thread/825838):
  reports from iOS 26.4 of `finishWorkout` returning no workout and no error,
  with the workout missing afterwards.
  [Apple documents](https://developer.apple.com/documentation/healthkit/hkworkoutbuilder/finishworkout(completion:))
  the empty answer as a success on a locked phone. When this build gets it, it
  looks in Health and says yes or unknown.
- [Deleting a workout](https://developer.apple.com/forums/thread/853054): a
  report that active energy and exercise minutes from the session stay behind.

## The test

You need the iPhone on iOS 26 or later and AirPods Pro 3. Take off any Apple
Watch for all three goes, or its readings may be used instead.

### Before you start

1. Install the build from TestFlight.
2. In the Health app, tap your picture, then Health Details. Check that date of
   birth, sex, height and weight are filled in. Calories are estimated from
   them.
3. Put the AirPods in and check they are connected. In the iPhone's Settings,
   tap the AirPods' name and check Heart Rate is on (it may be under Privacy).
4. In Run, open Settings and tap **Heart rate proof (test build)**. "Live
   workout available" should say yes. If it says no, take a screenshot and stop.
5. Tap **Ask for Health permission** and turn everything on.
   Take a screenshot of the permission sheet, then of the screen afterwards.

### Go 1: AirPods in, 10 minutes outdoors

6. With the AirPods in and connected, tap **Start**. If iOS asks whether Run may
   use workout data while the phone is locked, allow it, and screenshot the
   question.
7. Run or walk briskly. Stay on the screen until the big number appears, up to
   two minutes. Take a screenshot.
8. After about 3 minutes, lock the phone and keep it locked for 4 minutes.
9. Unlock it. Take a screenshot straight away, with "Readings while locked or
   away", "Longest gap" and "Longest delay in arriving" showing.
10. At 10 minutes, with the phone unlocked, tap **End and save**. Wait for the
    summary.
11. Take screenshots of the summary and the whole event list. Scroll for the
    rest.

### Go 2: no AirPods

12. Put the AirPods in their case and close it. Make sure no other heart rate
    sensor is connected.
13. Tap **Start** and walk for 3 minutes. The big number should stay as two
    dashes. Take a screenshot.
14. Tap **End and save**. Average and maximum should say none, not 0. Take a
    screenshot of the summary and the events.

### Go 3: Apple's Fitness app

15. Put the AirPods back in. In Apple's Fitness app, start an Outdoor Run, or an
    Outdoor Walk if you walked in go 1. Cover the same route for 10 minutes at
    the same effort.
16. End it and screenshot its summary, with active calories and heart rate.

The proof always records an outdoor run. If you walked go 1, expect some
difference in calories because the workout types differ. Running both is the
fairer test.

### Afterwards, in the Health app

17. Search for Workouts, then open the list of all data. Find the workout from
    go 1. Open it and note its duration, active energy and heart rate.
18. Search for Heart Rate and open the list of all data. Open a sample from
    go 1 and note its source and device. Take a screenshot. A device name can
    contain your own name: crop it before sharing the picture.
19. Compare the average and maximum there with the proof's summary.

### Clearing up

20. In Health, open Workouts, then the list of all data. Swipe left on each test
    workout, or tap Edit, and delete it. If Health offers to delete the data
    recorded with it, choose that.
21. Look at Active Energy and Heart Rate for the same times. If anything from
    the tests is still there, delete it the same way.
22. If the app closed during a test, open the proof screen again and tap
    **Discard**. It ends a session iOS kept alive.

Menu names in Health and Fitness can differ a little between iOS versions.

## What happened

| Question | Go 1, AirPods | Go 2, none | Go 3, Fitness |
|---|---|---|---|
| iOS version | | | |
| Run or walk | | | |
| Heart rate arrived live (yes or no) | | | |
| Seconds to first reading | | | not shown |
| Readings, and minutes run | | | not shown |
| Longest gap between readings | | | not shown |
| Source and device named | | | |
| Average, on the screen and in Health | | | |
| Maximum, on the screen and in Health | | | |
| Active energy, on the screen and in Health | | | |
| Readings arrived while locked (yes or no) | | not tested | not tested |
| Longest delay in arriving | | | not shown |
| Workout saved, and found in Health | | | |
| Any error text | | | |

The typical gap is the minutes run times 60, divided by the number of readings.

**Reading the lock screen result.** Readings while locked with a short longest
delay mean the session kept the app running. A long delay means the app was
suspended and caught up afterwards. A gap with nothing in it means the data was
lost or never measured. A failure here would not settle the matter for the real
feature, which records location at the same time and so already runs in the
background.

## What could not be checked

This was written on Windows. The Swift has not been compiled, and none of the
iPhone side has been run. The screen has been tested only against a stand-in for
the phone. Whether the project file edit builds, whether the permission sheet
reads well, whether AirPods deliver anything, and whether the figures are right
are all for the first build and this test to show.
