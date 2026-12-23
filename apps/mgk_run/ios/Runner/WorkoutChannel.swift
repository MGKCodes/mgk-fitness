import Flutter
import Foundation
import HealthKit

/// The iPhone half of heart rate and calories: a workout session that runs
/// beside a recorded run, passes heart rate to Dart as HealthKit collects it,
/// and saves the workout to Health when the run is finished.
///
/// The Dart side is `WorkoutChannel`. Both channel names are written in both
/// places.
///
/// An iPhone app can run a live workout from iOS 26. The app itself runs on
/// 15, so everything that touches the session is behind `#available`, and on
/// anything older `isAvailable` says so and the other calls answer with an
/// error. The run is recorded either way.
///
/// The order of the calls was proved on a phone in December 2026, except
/// `prepare`, `pause` and `resume`, which that build did not use.
///
/// Heart rate and energy are health data. Nothing in this file may print or
/// log a value, or put one in an error.
enum WorkoutChannel {
  static let methodName = "com.mgkcodes.fitness.run/workout"
  static let eventName = "com.mgkcodes.fitness.run/workout/events"

  static func register(with messenger: FlutterBinaryMessenger) {
    let events = FlutterEventChannel(name: eventName, binaryMessenger: messenger)
    events.setStreamHandler(WorkoutEvents.shared)

    let methods = FlutterMethodChannel(name: methodName, binaryMessenger: messenger)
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
        RunWorkout.shared.prepare(result)
      case "start":
        RunWorkout.shared.start(result)
      case "pause":
        RunWorkout.shared.pause(result)
      case "resume":
        RunWorkout.shared.resume(result)
      case "end":
        RunWorkout.shared.end(result)
      case "discard":
        RunWorkout.shared.discard(result)
      case "endLeftover":
        RunWorkout.shared.endLeftover(result)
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
final class RunWorkout: NSObject {
  static let shared = RunWorkout()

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
  private var startedAt: Date?
  private var pendingEnd: FlutterResult?
  private var lastReadingAt: Date?

  // MARK: - Calls from Dart

  /// Wakes the sensor before the run starts. A session nobody starts within 15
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
    startedAt = now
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

    // A session that never answers must not be left running. Dart has stopped
    // waiting by then.
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
      guard self.session === session, self.phase == .stopping else { return }
      self.save(endingAt: endedAt)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
      guard self.session === session, self.phase == .saving else { return }
      self.answerEnd(Self.failure("timed_out", "HealthKit did not finish saving the workout."))
      self.tearDown(discarding: false)
    }
  }

  /// Ends the session and saves nothing. A workout already being saved belongs
  /// to a run that was finished, and is left to finish.
  func discard(_ result: @escaping FlutterResult) {
    if phase == .prepared {
      tearDown(discarding: false)
    } else if phase == .starting || phase == .running {
      tearDown(discarding: true)
    }
    result(nil)
  }

  /// Ends a session iOS kept alive after the app was closed mid-run, saving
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
    configuration.activityType = .running
    configuration.locationType = .outdoor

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
    return nil
  }

  // MARK: - Ending

  private func save(endingAt date: Date) {
    guard let builder = builder, let session = session, phase != .saving else { return }
    phase = .saving
    builder.endCollection(withEnd: date) { success, _ in
      DispatchQueue.main.async {
        guard self.session === session, self.phase == .saving else { return }
        var summary = self.figures(of: builder)
        guard success else {
          summary["saved"] = "no"
          self.answerEnd(summary)
          self.tearDown(discarding: true)
          return
        }
        self.finish(builder, of: session, summary: summary)
      }
    }
  }

  private func finish(
    _ builder: HKLiveWorkoutBuilder,
    of session: HKWorkoutSession,
    summary: [String: Any]
  ) {
    builder.finishWorkout { workout, error in
      DispatchQueue.main.async {
        guard self.session === session, self.phase == .saving else { return }
        var summary = summary
        if workout != nil {
          summary["saved"] = "yes"
          self.answerEnd(summary)
          self.tearDown(discarding: false)
        } else if error != nil {
          summary["saved"] = "no"
          self.answerEnd(summary)
          self.tearDown(discarding: false)
        } else {
          // No workout and no error is Apple's documented answer when the
          // phone is locked, and developers report it on iOS 26.4 with
          // nothing saved at all. So Health is asked.
          self.lookForSavedWorkout { found in
            guard self.session === session, self.phase == .saving else { return }
            summary["saved"] = found ? "yes" : "unknown"
            self.answerEnd(summary)
            self.tearDown(discarding: false)
          }
        }
      }
    }
  }

  private func lookForSavedWorkout(_ done: @escaping (Bool) -> Void) {
    let since = startedAt?.addingTimeInterval(-1)
    let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
      HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate),
      HKQuery.predicateForObjects(from: HKSource.default()),
    ])
    let query = HKSampleQuery(
      sampleType: HKObjectType.workoutType(),
      predicate: predicate,
      limit: 1,
      sortDescriptors: nil
    ) { _, samples, _ in
      DispatchQueue.main.async {
        done(samples?.isEmpty == false)
      }
    }
    store.execute(query)
  }

  /// What the builder holds. A figure HealthKit has nothing for is left out,
  /// never sent as 0.
  private func figures(of builder: HKLiveWorkoutBuilder) -> [String: Any] {
    var figures: [String: Any] = [:]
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
    startedAt = nil
    phase = .idle
    oldSession?.end()
    if discarding {
      oldBuilder?.discardWorkout()
    }
  }

  /// The session failed or ended without being asked to.
  private func lost(_ reason: String) {
    if phase == .prepared {
      // The run has not started. It makes a session of its own when it does.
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
extension RunWorkout: HKWorkoutSessionDelegate {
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
extension RunWorkout: HKLiveWorkoutBuilderDelegate {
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
    events.send(
      "heartRate",
      ["bpm": bpm, "measuredAtMs": Self.milliseconds(measuredAt)])
  }
}
