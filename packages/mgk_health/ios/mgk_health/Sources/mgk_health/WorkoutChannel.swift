import Flutter
import Foundation
import HealthKit

/// What differs between the apps, and all that does. Each app's `AppDelegate`
/// passes its own to `WorkoutChannel.register`.
///
/// The names are also written in each app's Dart. The package's tests compare
/// the two.
public struct WorkoutChannelConfiguration {
  public let methodName: String
  public let eventName: String
  public let activityType: HKWorkoutActivityType
  public let locationType: HKWorkoutSessionLocationType

  // Written out because the one Swift makes for a struct is never public.
  public init(
    methodName: String,
    eventName: String,
    activityType: HKWorkoutActivityType,
    locationType: HKWorkoutSessionLocationType
  ) {
    self.methodName = methodName
    self.eventName = eventName
    self.activityType = activityType
    self.locationType = locationType
  }

  public static let run = WorkoutChannelConfiguration(
    methodName: "com.mgkcodes.fitness.run/workout",
    eventName: "com.mgkcodes.fitness.run/workout/events",
    activityType: .running,
    locationType: .outdoor)

  public static let lift = WorkoutChannelConfiguration(
    methodName: "com.mgkcodes.fitness.lift/workout",
    eventName: "com.mgkcodes.fitness.lift/workout/events",
    activityType: .traditionalStrengthTraining,
    locationType: .indoor)
}

/// The iPhone half of heart rate and calories: a workout session that runs
/// beside what an app records, passes heart rate to Dart as HealthKit collects
/// it, and saves the workout to Health when it is finished.
///
/// The Dart side is also called `WorkoutChannel`. README.md has the contract.
///
/// An iPhone app can run a live workout from iOS 26. The apps themselves run on
/// 15, so everything that touches the session is behind `#available`, and on
/// anything older `isAvailable` says so and the other calls answer with an
/// error. What the app records does not depend on it.
///
/// **This file has not been compiled or run.** The order of the calls was proved
/// on a phone in December 2026, in a separate test build, except `prepare`,
/// `pause` and `resume`, which that build did not use, and `end`, which here
/// hands the figures over before the save instead of after it.
///
/// Only what an `AppDelegate` names is `public`. The rest stays inside the
/// package.
///
/// Heart rate and energy are health data. Nothing in this file may print or
/// log a value, or put one in an error.
public enum WorkoutChannel {
  /// Set by `register`, before anything can call in.
  fileprivate static var configuration: WorkoutChannelConfiguration!

  public static func register(
    with messenger: FlutterBinaryMessenger,
    configuration: WorkoutChannelConfiguration
  ) {
    self.configuration = configuration

    let events = FlutterEventChannel(
      name: configuration.eventName, binaryMessenger: messenger)
    events.setStreamHandler(WorkoutEvents.shared)

    let methods = FlutterMethodChannel(
      name: configuration.methodName, binaryMessenger: messenger)
    methods.setMethodCallHandler { call, result in
      if call.method == "isAvailable" {
        if #available(iOS 26.0, *) {
          result(HKHealthStore.isHealthDataAvailable())
        } else {
          result(false)
        }
        return
      }

      guard #available(iOS 26.0, *) else {
        result(
          FlutterError(
            code: "unavailable",
            message: "A live workout on iPhone needs iOS 26 or later.",
            details: nil))
        return
      }

      switch call.method {
      case "prepare":
        LiveWorkout.shared.prepare(result)
      case "start":
        LiveWorkout.shared.start(result)
      case "pause":
        LiveWorkout.shared.pause(result)
      case "resume":
        LiveWorkout.shared.resume(result)
      case "end":
        LiveWorkout.shared.end(result)
      case "discard":
        LiveWorkout.shared.discard(result)
      case "endLeftover":
        LiveWorkout.shared.endLeftover(result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Where events go out to Dart. Flutter wants them sent on the main thread and
/// HealthKit calls back on its own queues, so `send` always hops.
final class WorkoutEvents: NSObject, FlutterStreamHandler {
  static let shared = WorkoutEvents()

  private var sink: FlutterEventSink?

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func send(_ type: String, _ fields: [String: Any] = [:]) {
    var event = fields
    event["type"] = type
    DispatchQueue.main.async {
      self.sink?(event)
    }
  }
}

/// One workout session at a time, and what HealthKit collected for it.
///
/// Every stored property is read and written on the main queue only. The
/// HealthKit callbacks arrive on background queues and hop before touching
/// anything.
@available(iOS 26.0, *)
final class LiveWorkout: NSObject {
  static let shared = LiveWorkout()

  private enum Phase {
    case idle
    /// Warmed up during the count-in. Nothing is being collected.
    case prepared
    case starting
    /// Running or paused: the session itself knows which.
    case running
    /// `stopActivity` has been called and the session has not said it stopped.
    case stopping
    /// Collection is being closed and the workout saved.
    case saving
  }

  private let store = HKHealthStore()
  private let events = WorkoutEvents.shared
  private let heartRate = HKQuantityType(.heartRate)
  private let activeEnergy = HKQuantityType(.activeEnergyBurned)
  private let beatsPerMinute = HKUnit.count().unitDivided(by: HKUnit.minute())

  private var phase = Phase.idle
  private var session: HKWorkoutSession?
  private var builder: HKLiveWorkoutBuilder?
  private var pendingEnd: FlutterResult?
  private var lastReadingAt: Date?
  private var readings = 0

  // MARK: - Calls from Dart

  /// Wakes the sensor before the workout starts. A session nobody starts within 15
  /// seconds is let go, so an abandoned count-in leaves nothing running.
  func prepare(_ result: @escaping FlutterResult) {
    guard phase == .idle else {
      result(nil)
      return
    }
    if let error = makeSession() {
      result(error)
      return
    }
    guard let session = session else {
      result(Self.failure("create_failed", "There is no session."))
      return
    }
    phase = .prepared
    session.prepare()
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
      guard self.session === session, self.phase == .prepared else { return }
      self.tearDown(discarding: false)
    }
    result(nil)
  }

  func start(_ result: @escaping FlutterResult) {
    if phase == .idle, let error = makeSession() {
      result(error)
      return
    }
    guard phase == .idle || phase == .prepared,
      let session = session, let builder = builder
    else {
      result(Self.failure("busy", "A session is already running."))
      return
    }

    let now = Date()
    phase = .starting

    session.startActivity(with: now)
    builder.beginCollection(withStart: now) { success, error in
      DispatchQueue.main.async {
        guard self.session === session, self.phase == .starting else {
          // Discarded, or the session failed, while this was on its way.
          result(Self.failure("stopped", "The session ended before it began collecting."))
          return
        }
        guard success else {
          self.tearDown(discarding: true)
          if let error = error {
            result(Self.failure("begin_failed", error))
          } else {
            result(Self.failure("begin_failed", "HealthKit did not begin collecting."))
          }
          return
        }
        self.phase = .running
        result(nil)
      }
    }
  }

  func pause(_ result: @escaping FlutterResult) {
    guard phase == .starting || phase == .running, let session = session else {
      result(Self.failure("not_running", "No session is running."))
      return
    }
    session.pause()
    result(nil)
  }

  func resume(_ result: @escaping FlutterResult) {
    guard phase == .starting || phase == .running, let session = session else {
      result(Self.failure("not_running", "No session is running."))
      return
    }
    session.resume()
    result(nil)
  }

  /// Ends the session and answers with what the builder holds, as soon as
  /// collection has ended and within 4 seconds whatever happens. The save goes
  /// on after the answer, and nobody is told how it went.
  func end(_ result: @escaping FlutterResult) {
    guard phase == .running, let session = session else {
      // Still starting: there is nothing worth saving. Already saving: that
      // finishes by itself.
      if phase == .prepared {
        tearDown(discarding: false)
      } else if phase == .starting {
        tearDown(discarding: true)
      }
      result(Self.failure("not_running", "No session is running."))
      return
    }
    let endedAt = Date()
    pendingEnd = result
    phase = .stopping
    // The rest happens when the session says it has stopped, the order Apple's
    // sample uses: stop, end collection, finish, end the session.
    session.stopActivity(with: endedAt)

    // Dart waits 6 seconds. A session still stopping, or collection still
    // closing, is answered for from what the builder holds now.
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
      guard self.session === session, let builder = self.builder else { return }
      self.answerEnd(self.figures(of: builder))
    }
    // A session that never says it stopped must not be left running.
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
      guard self.session === session, self.phase == .stopping else { return }
      self.save(endingAt: endedAt)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
      guard self.session === session, self.phase == .saving else { return }
      self.tearDown(discarding: false)
    }
  }

  /// Ends the session and saves nothing. A workout already being saved belongs
  /// to a session that was finished, and is left to finish.
  func discard(_ result: @escaping FlutterResult) {
    if phase == .prepared {
      tearDown(discarding: false)
    } else if phase == .starting || phase == .running {
      tearDown(discarding: true)
    }
    result(nil)
  }

  /// Ends a session iOS kept alive after the app was closed mid-workout, saving
  /// nothing. Asked once at launch. A session this launch has started is not
  /// touched.
  func endLeftover(_ result: @escaping FlutterResult) {
    guard phase == .idle, HKHealthStore.isHealthDataAvailable() else {
      result(nil)
      return
    }
    store.recoverActiveWorkoutSession { recovered, _ in
      DispatchQueue.main.async {
        if let recovered = recovered, self.phase == .idle {
          let leftover = recovered.associatedWorkoutBuilder()
          recovered.end()
          leftover.discardWorkout()
        }
        result(nil)
      }
    }
  }

  // MARK: - Starting

  /// Makes the session, builder and data source. Answers the error, or nil when
  /// they are in hand.
  private func makeSession() -> FlutterError? {
    guard HKHealthStore.isHealthDataAvailable() else {
      return Self.failure("no_health", "Health is not available on this phone.")
    }
    let configuration = HKWorkoutConfiguration()
    configuration.activityType = WorkoutChannel.configuration.activityType
    configuration.locationType = WorkoutChannel.configuration.locationType

    let session: HKWorkoutSession
    do {
      session = try HKWorkoutSession(healthStore: store, configuration: configuration)
    } catch {
      return Self.failure("create_failed", error)
    }
    let builder = session.associatedWorkoutBuilder()
    builder.dataSource = HKLiveWorkoutDataSource(
      healthStore: store,
      workoutConfiguration: configuration
    )
    session.delegate = self
    builder.delegate = self

    self.session = session
    self.builder = builder
    lastReadingAt = nil
    readings = 0
    return nil
  }

  // MARK: - Ending

  private func save(endingAt date: Date) {
    guard let builder = builder, let session = session, phase != .saving else { return }
    phase = .saving
    builder.endCollection(withEnd: date) { success, _ in
      DispatchQueue.main.async {
        guard self.session === session, self.phase == .saving else { return }
        self.answerEnd(self.figures(of: builder))
        guard success else {
          self.tearDown(discarding: true)
          return
        }
        // The session is held until the save has finished, which on a locked
        // phone can come back with neither a workout nor an error.
        builder.finishWorkout { _, _ in
          DispatchQueue.main.async {
            guard self.session === session, self.phase == .saving else { return }
            self.tearDown(discarding: false)
          }
        }
      }
    }
  }

  /// What the builder holds. A figure HealthKit has nothing for is left out,
  /// never sent as 0.
  private func figures(of builder: HKLiveWorkoutBuilder) -> [String: Any] {
    var figures: [String: Any] = ["readings": readings]
    if let beats = builder.statistics(for: heartRate) {
      if let average = beats.averageQuantity() {
        figures["averageBpm"] = average.doubleValue(for: beatsPerMinute)
      }
      if let maximum = beats.maximumQuantity() {
        figures["maximumBpm"] = maximum.doubleValue(for: beatsPerMinute)
      }
    }
    if let energy = builder.statistics(for: activeEnergy)?.sumQuantity() {
      figures["activeKilocalories"] = energy.doubleValue(for: HKUnit.kilocalorie())
    }
    return figures
  }

  /// Answers a waiting `end` once. After that there is nobody to answer.
  private func answerEnd(_ answer: Any) {
    let waiting = pendingEnd
    pendingEnd = nil
    waiting?(answer)
  }

  /// Lets go of the session. The references are cleared first, so whatever the
  /// session still says on its way out is ignored.
  private func tearDown(discarding: Bool) {
    let oldSession = session
    let oldBuilder = builder
    session = nil
    builder = nil
    phase = .idle
    oldSession?.end()
    if discarding {
      oldBuilder?.discardWorkout()
    }
  }

  /// The session failed or ended without being asked to.
  private func lost(_ reason: String) {
    if phase == .prepared {
      // The workout has not started. It makes a session of its own when it does.
      tearDown(discarding: false)
      return
    }
    events.send("lost")
    answerEnd(Self.failure("lost", reason))
    tearDown(discarding: true)
  }

  // MARK: - Small things

  private static func milliseconds(_ date: Date) -> Int {
    return Int(date.timeIntervalSince1970 * 1000)
  }

  private static func failure(_ code: String, _ message: String) -> FlutterError {
    return FlutterError(code: code, message: message, details: nil)
  }

  private static func failure(_ code: String, _ error: Error) -> FlutterError {
    let cause = error as NSError
    return FlutterError(code: code, message: "\(cause.domain) \(cause.code)", details: nil)
  }
}

// MARK: - The session

@available(iOS 26.0, *)
extension LiveWorkout: HKWorkoutSessionDelegate {
  func workoutSession(
    _ workoutSession: HKWorkoutSession,
    didChangeTo toState: HKWorkoutSessionState,
    from fromState: HKWorkoutSessionState,
    date: Date
  ) {
    DispatchQueue.main.async {
      guard self.session === workoutSession else { return }
      if toState == .stopped && self.phase == .stopping {
        self.save(endingAt: date)
      } else if (toState == .stopped || toState == .ended)
        && (self.phase == .prepared || self.phase == .starting || self.phase == .running)
      {
        self.lost("The session ended without being asked to.")
      }
    }
  }

  func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
    DispatchQueue.main.async {
      // While saving, the save reports its own outcome.
      guard self.session === workoutSession, self.phase != .saving else { return }
      self.lost("The session failed.")
    }
  }
}

// MARK: - What it collects

@available(iOS 26.0, *)
extension LiveWorkout: HKLiveWorkoutBuilderDelegate {
  func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

  func workoutBuilder(
    _ workoutBuilder: HKLiveWorkoutBuilder,
    didCollectDataOf collectedTypes: Set<HKSampleType>
  ) {
    let receivedAt = Date()

    if collectedTypes.contains(heartRate),
      let statistics = workoutBuilder.statistics(for: heartRate),
      let latest = statistics.mostRecentQuantity()
    {
      let bpm = latest.doubleValue(for: beatsPerMinute)
      let measuredAt = statistics.mostRecentQuantityDateInterval()?.end
      DispatchQueue.main.async {
        guard self.builder === workoutBuilder else { return }
        self.reading(bpm, measuredAt: measuredAt ?? receivedAt)
      }
    }

    if collectedTypes.contains(activeEnergy),
      let total = workoutBuilder.statistics(for: activeEnergy)?.sumQuantity()
    {
      let kilocalories = total.doubleValue(for: HKUnit.kilocalorie())
      DispatchQueue.main.async {
        guard self.builder === workoutBuilder else { return }
        self.events.send("energy", ["activeKilocalories": kilocalories])
      }
    }
  }

  private func reading(_ bpm: Double, measuredAt: Date) {
    // The builder can call twice about one sample. Count each sample once.
    if let last = lastReadingAt, measuredAt <= last { return }
    lastReadingAt = measuredAt
    readings += 1
    events.send(
      "heartRate",
      ["bpm": bpm, "measuredAtMs": Self.milliseconds(measuredAt)])
  }
}
