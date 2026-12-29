# mgk_health

Heart rate and energy beside a workout, for the MGKCodes fitness suite. An app
starts a session when its workout starts, shows the heart rate as it arrives,
and is handed the average, the maximum and the energy at the end, while the
workout is saved to Apple Health. It came out of Run, where it runs beside a
recorded run.

- **`LiveWorkout`**: the session beside one workout: `start`, `pause`,
  `resume`, `finish`, `discard`, and the heart right now. `ChannelWorkout` is
  the real one, over the native channel. Made for one workout and not
  reused.
- **`LiveHeart`**: what a screen can say about the heart: `HeartOff`,
  `HeartWaiting`, `HeartReading`, `HeartLost`. Only a reading carries a number,
  and it becomes `HeartLost` once it is 15 seconds old.
- **`WorkoutFigures`**: what was measured, once finished. A figure there was
  nothing for is null, never 0. Figures do not mean the workout was saved:
  nothing knows whether it was, so no screen may say so.
- **`WorkoutWarmUp`**: what is asked before a workout begins: the Health sheet,
  if there is anything on it still to ask, and waking the sensor.
  `HealthWarmUp` is the real one.
- **`HealthKitWorkouts`**: the Health permission request (`requestAccess`), and
  a read of the workouts other apps saved, with duplicates removed. No app calls
  the read today.

Not UI, and nothing about running or lifting. Splits, steps and cadence are
Run's and stay there.

## What each app supplies

1. **Its channel names**, as a `WorkoutChannel`. The same two strings are
   written in the Swift, in that app's `WorkoutChannelConfiguration`.
2. **Its list of Health types**: what it reads, which of those it writes, and
   which only a live workout needs. Each type widens the sheet a person is
   shown, so the list is that app's product decision. A type left off has no
   symptom: iOS answers it with nothing for the life of the install.
3. **Its own bundle identifier**, so that its copy of a workout wins over
   another app's.
4. **One call in its `AppDelegate`**, below, with what goes with it: the
   HealthKit entitlement, an iOS deployment target of 15.0 or later, and `NSHealthShareUsageDescription` and
   `NSHealthUpdateUsageDescription` in `Info.plist` saying what that app does.

Run's are in `apps/mgk_run/lib/src/features/health/data/run_health.dart` and
`health_read_types.dart`.

At launch an app also calls `endLeftoverWorkout`, which ends a session iOS kept
alive after the app was closed in the middle of a workout.

## The native contract

As `ios/mgk_health/Sources/mgk_health/WorkoutChannel.swift` has it. A change to
one is made to the other in the same commit. There is no Android half: there every call throws `MissingPluginException`, which the classes here
turn into a workout with no figures.

**iOS 26 or later.** An iPhone cannot run a live workout before it. Below that
`isAvailable` answers `false` and every other call answers the error
`unavailable`.

One session at a time. Methods, on the method channel, none with arguments:

| Method | What it does | Answers |
|---|---|---|
| `isAvailable` | Nothing | `true` on iOS 26 or later where Health exists, otherwise `false` |
| `prepare` | Makes a session and wakes the sensor. Let go after 15 seconds if nothing starts it. Does nothing if there is a session already | null, or the error `no_health` or `create_failed` |
| `start` | Starts the session, using the prepared one if there is one | null once HealthKit is collecting, or the error `busy`, `no_health`, `create_failed`, `begin_failed` or `stopped` |
| `pause`, `resume` | Pauses or resumes a session that is starting or running | null, or the error `not_running` |
| `end` | Stops the session, answers, then saves the workout | A map, below, within 4 seconds. The error `not_running` if none was running, or `lost` if it failed while stopping |
| `discard` | Ends the session and saves nothing. A workout already being saved is left to finish | null |
| `endLeftover` | Ends a session iOS kept from an earlier launch, saving nothing. Does nothing if this launch has one | null |

What `end` answers with:

| Field | Type | |
|---|---|---|
| `readings` | int | How many heart rate samples were counted. Always there |
| `averageBpm`, `maximumBpm` | double | Beats per minute. Left out when Health has none |
| `activeKilocalories` | double | Kilocalories. Left out when Health has none |

A figure Health has nothing for is left out, never sent as 0. The answer comes
before the save, and nothing reports how the save went.

Events, on the event channel, each a map with a `type`:

| `type` | Fields | When |
|---|---|---|
| `heartRate` | `bpm` (double), `measuredAtMs` (int, milliseconds since the epoch, when it was measured and not when it arrived) | Each new sample, once |
| `energy` | `activeKilocalories` (double), the total so far | Each time the total is collected |
| `lost` | none | The session failed or ended without being asked to. It will not come back |

## The Swift

The package is a Flutter plugin on iOS, and both apps are to build this one
source. Run does. Lift has a copy of its own until it moves over.

```
ios/
  mgk_health.podspec                    CocoaPods
  mgk_health/
    Package.swift                       Swift Package Manager
    Sources/mgk_health/
      WorkoutChannel.swift              the channel and the session
      MgkHealthPlugin.swift             for Flutter's registrant; does nothing
```

Flutter uses `Package.swift` unless Swift Package Manager is turned off, and the
podspec if it is. `health` has no `Package.swift`, so it still comes through
CocoaPods, in the same build.

What differs between the apps is a `WorkoutChannelConfiguration`: the two
channel names, the kind of workout and whether it is indoors. `.run` and `.lift`
are written in the Swift. The generated registrant cannot say which app it is
in, so each app registers the channel itself, in `AppDelegate.swift`:

```swift
import mgk_health

if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WorkoutChannel") {
  WorkoutChannel.register(with: registrar.messenger(), configuration: .run)
}
```

An app must not keep a `WorkoutChannel` of its own in its Runner. It would hide
this one.

### It has never been compiled

Nothing on the machine this was written on can compile Swift, so the first iOS
build is the first proof. In December 2026 a separate test build showed the order
of the calls working on a real phone. That build did not try `prepare`, `pause`
or `resume`, nor `end` answering before the save. What could go wrong first:

- **A compile error in `WorkoutChannel.swift` itself**, most of all in the iOS 26
  HealthKit calls.
- **`import mgk_health` not found in the Runner**, if the build did not add the
  package to the Xcode project.
- **Something an `AppDelegate` needs that is not `public`.** The Runner is
  another module now. The tests check the names known to be needed.
- **A deployment target below 15.0** in the app, which the package refuses.
- **A missing plugin at run time**, which looks like a phone with no heart rate:
  `isAvailable` throws `MissingPluginException` and the Dart says nothing.

`test/native_half_test.dart` reads the Swift as text. It checks names and
`public`, and cannot say that it builds.

## A reading stays on the phone

Heart rate and energy are health data.

- This package makes no network call, writes nothing to disk and logs nothing,
  in Dart or in Swift.
- `HeartReading.toString()` has no number in it, on purpose: it ends up in test
  failures and crash reports. The same goes for every type here that holds a
  reading.
- An error from the native half carries no reading.
- What an app does with the figures afterwards is that app's to answer for, in
  its own privacy policy.

`test/readings_stay_on_the_phone_test.dart` checks the first two, and
`test/native_half_test.dart` the first for the Swift.

## Nothing throws

`LiveWorkout`, `WorkoutWarmUp`, `requestAccess` and `endLeftoverWorkout` never
throw: a refusal, a phone with no Health and a failure all end as a workout with
no figures, because iOS does not let an app tell them apart. `finish` waits 6
seconds at most. `WorkoutChannel` itself does throw, so an app goes through the
others.

`start`, `pause`, `resume`, `discard` and `prepare` finish when the phone
answers, and have no limit of their own. Do not hold a workout up on them.

## Tests

```
cd packages/mgk_health && flutter test
```
