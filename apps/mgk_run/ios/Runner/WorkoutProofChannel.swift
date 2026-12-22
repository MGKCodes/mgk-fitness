import Flutter
import Foundation
import HealthKit

/// The iPhone half of the heart rate proof (docs/heart-rate-proof.md): runs a
/// workout session on the phone and passes what HealthKit collects to Dart.
///
/// The Dart side is `ChannelWorkoutProof`. Both channel names are written in
/// both places.
///
/// An iPhone app can run a live workout from iOS 26. The app itself runs on
/// 15, so everything that touches the session is behind `#available`, and on
/// anything older `isAvailable` says so and the other calls answer with an
/// error.
///
/// Heart rate and energy are health data. Nothing in this file may print or
/// log a value, or put one in an error.
enum WorkoutProofChannel {
  static let methodName = "com.mgkcodes.fitness.run/workout_proof"
  static let eventName = "com.mgkcodes.fitness.run/workout_proof/events"

  static func register(with messenger: FlutterBinaryMessenger) {
    let events = FlutterEventChannel(name: eventName, binaryMessenger: messenger)
    events.setStreamHandler(WorkoutProofEvents.shared)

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
      case "requestAuthorization":
        WorkoutProof.shared.requestAuthorization(result)
      case "start":
        WorkoutProof.shared.start(result)
      case "end":
        WorkoutProof.shared.end(result)
      case "discard":
        WorkoutProof.shared.discard(result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Where events go out to Dart. Flutter wants them sent on the main thread and
/// HealthKit calls back on its own queues, so `send` always hops.
final class WorkoutProofEvents: NSObject, FlutterStreamHandler {
  static let shared = WorkoutProofEvents()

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

  /// The domain, code and message of an error, and where it happened.
  func send(error: Error, during step: String) {
    let failure = error as NSError
    send(
      "error",
      [
        "step": step,
        "domain": failure.domain,
        "code": failure.code,
        "message": failure.localizedDescription,
      ])
  }
}

/// One workout session at a time, and what HealthKit collected for it.
///
/// Every stored property is read and written on the main queue only. The
/// HealthKit callbacks arrive on background queues and hop before touching
/// anything.
@available(iOS 26.0, *)
final class WorkoutProof: NSObject {
  static let shared = WorkoutProof()

  private enum Phase {
    case idle
    case starting
    case running
    /// `stopActivity` has been called and the session has not said it stopped.
    case stopping
    /// Collection is being closed and the workout saved.
    case saving
  }

  private let store = HKHealthStore()
  private let events = WorkoutProofEvents.shared
  private let heartRate = HKQuantityType(.heartRate)
  private let activeEnergy = HKQuantityType(.activeEnergyBurned)
  private let beatsPerMinute = HKUnit.count().unitDivided(by: HKUnit.minute())

  private var phase = Phase.idle
  private var session: HKWorkoutSession?
  private var builder: HKLiveWorkoutBuilder?
  private var startedAt: Date?
  private var pendingEnd: FlutterResult?
  private var lastReadingAt: Date?
  private var readingSource = false
  /// The source query fails the same way on every reading while the phone is
  /// locked. Once per code is enough.
  private var sourceErrorsSent = Set<Int>()

  // MARK: - Calls from Dart

  func requestAuthorization(_ result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable() else {
      result(Self.failure("no_health", "Health is not available on this phone."))
      return
    }
    // Apple's page for AirPods Pro 3 asks for exactly these: read heart rate,
    // and read and record workouts. Active energy is the figure being checked.
    let share: Set<HKSampleType> = [HKObjectType.workoutType()]
    let read: Set<HKObjectType> = [HKObjectType.workoutType(), heartRate, activeEnergy]
    store.requestAuthorization(toShare: share, read: read) { asked, error in
      DispatchQueue.main.async {
        if let error = error {
          self.events.send(error: error, during: "requestAuthorization")
        }
        // `asked` means the request was handled, not that anything was
        // allowed. iOS tells an app whether it may write and never whether it
        // may read.
        let answer: [String: Any] = [
          "asked": asked,
          "canSaveWorkouts": self.saveAnswer(),
        ]
        result(answer)
      }
    }
  }

  func start(_ result: @escaping FlutterResult) {
    guard phase == .idle else {
      result(Self.failure("busy", "A session is already running."))
      return
    }
    guard HKHealthStore.isHealthDataAvailable() else {
      result(Self.failure("no_health", "Health is not available on this phone."))
      return
    }

    let configuration = HKWorkoutConfiguration()
    configuration.activityType = .running
    configuration.locationType = .outdoor

    let session: HKWorkoutSession
    do {
      session = try HKWorkoutSession(healthStore: store, configuration: configuration)
    } catch {
      events.send(error: error, during: "create session")
      result(Self.failure("create_failed", error))
      return
    }
    let builder = session.associatedWorkoutBuilder()
    builder.dataSource = HKLiveWorkoutDataSource(
      healthStore: store,
      workoutConfiguration: configuration
    )
    session.delegate = self
    builder.delegate = self

    let now = Date()
    self.session = session
    self.builder = builder
    startedAt = now
    lastReadingAt = nil
    readingSource = false
    sourceErrorsSent = []
    phase = .starting

    session.startActivity(with: now)
    builder.beginCollection(withStart: now) { success, error in
      DispatchQueue.main.async {
        if let error = error {
          self.events.send(error: error, during: "beginCollection")
        }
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
        result(["startedAtMs": Self.milliseconds(now)])
      }
    }
  }

  func end(_ result: @escaping FlutterResult) {
    guard phase == .running, let session = session else {
      result(Self.failure("not_running", "No session is running."))
      return
    }
    let endedAt = Date()
    pendingEnd = result
    phase = .stopping
    // The rest happens when the session says it has stopped, the order Apple's
    // sample uses: stop, end collection, finish, end the session.
    session.stopActivity(with: endedAt)

    // A session that never answers must not leave the screen waiting.
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
      guard self.session === session, self.phase == .stopping else { return }
      self.events.send("note", ["message": "No stopped state after 10 seconds. Saving anyway."])
      self.save(endingAt: endedAt)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
      guard self.session === session, self.phase == .saving else { return }
      self.answerEnd(Self.failure("timed_out", "HealthKit did not finish saving the workout."))
      self.tearDown(discarding: false)
    }
  }

  /// Ends the session and saves nothing. With no session in hand it looks for
  /// one iOS kept alive after the app was closed mid workout, and ends that.
  func discard(_ result: @escaping FlutterResult) {
    if session != nil {
      answerEnd(Self.failure("discarded", "The session was discarded."))
      tearDown(discarding: true)
      result(true)
      return
    }
    store.recoverActiveWorkoutSession { recovered, error in
      DispatchQueue.main.async {
        if let error = error {
          self.events.send(error: error, during: "look for a leftover session")
        }
        guard let recovered = recovered else {
          result(false)
          return
        }
        let leftover = recovered.associatedWorkoutBuilder()
        recovered.end()
        leftover.discardWorkout()
        result(true)
      }
    }
  }

  // MARK: - Ending

  private func save(endingAt date: Date) {
    guard let builder = builder, let session = session, phase != .saving else { return }
    phase = .saving
    builder.endCollection(withEnd: date) { success, error in
      DispatchQueue.main.async {
        if let error = error {
          self.events.send(error: error, during: "endCollection")
        }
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
        if let error = error {
          self.events.send(error: error, during: "finishWorkout")
        }
        guard self.session === session, self.phase == .saving else { return }
        var summary = summary
        if let workout = workout {
          summary["saved"] = "yes"
          summary["durationSeconds"] = workout.duration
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
    ) { _, samples, error in
      DispatchQueue.main.async {
        if let error = error {
          self.events.send(error: error, during: "look for the saved workout")
        }
        done(samples?.isEmpty == false)
      }
    }
    store.execute(query)
  }

  /// What the builder holds. A figure HealthKit has nothing for is left out,
  /// never sent as 0.
  private func figures(of builder: HKLiveWorkoutBuilder) -> [String: Any] {
    var figures: [String: Any] = ["durationSeconds": builder.elapsedTime]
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
    events.send("lost", ["message": reason])
    answerEnd(Self.failure("lost", reason))
    tearDown(discarding: true)
  }

  // MARK: - Small things

  private func saveAnswer() -> String {
    switch store.authorizationStatus(for: HKObjectType.workoutType()) {
    case .sharingAuthorized: return "yes"
    case .sharingDenied: return "no"
    case .notDetermined: return "not asked"
    @unknown default: return "unknown"
    }
  }

  private static func milliseconds(_ date: Date) -> Int {
    return Int(date.timeIntervalSince1970 * 1000)
  }

  private static func failure(_ code: String, _ message: String) -> FlutterError {
    return FlutterError(code: code, message: message, details: nil)
  }

  private static func failure(_ code: String, _ error: Error) -> FlutterError {
    let cause = error as NSError
    return FlutterError(
      code: code,
      message: "\(cause.domain) \(cause.code): \(cause.localizedDescription)",
      details: nil)
  }

  private static func name(of state: HKWorkoutSessionState) -> String {
    switch state {
    case .notStarted: return "not started"
    case .prepared: return "prepared"
    case .running: return "running"
    case .paused: return "paused"
    case .stopped: return "stopped"
    case .ended: return "ended"
    @unknown default: return "unknown"
    }
  }
}

// MARK: - The session

@available(iOS 26.0, *)
extension WorkoutProof: HKWorkoutSessionDelegate {
  func workoutSession(
    _ workoutSession: HKWorkoutSession,
    didChangeTo toState: HKWorkoutSessionState,
    from fromState: HKWorkoutSessionState,
    date: Date
  ) {
    events.send(
      "state",
      [
        "from": Self.name(of: fromState),
        "to": Self.name(of: toState),
        "atMs": Self.milliseconds(date),
      ])
    DispatchQueue.main.async {
      guard self.session === workoutSession else { return }
      if toState == .stopped && self.phase == .stopping {
        self.save(endingAt: date)
      } else if (toState == .stopped || toState == .ended)
        && (self.phase == .starting || self.phase == .running)
      {
        self.lost("The session ended without being asked to.")
      }
    }
  }

  func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
    events.send(error: error, during: "session")
    DispatchQueue.main.async {
      // While saving, the save reports its own outcome.
      guard self.session === workoutSession, self.phase != .saving else { return }
      self.lost("The session failed.")
    }
  }
}

// MARK: - What it collects

@available(iOS 26.0, *)
extension WorkoutProof: HKLiveWorkoutBuilderDelegate {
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
        self.reading(bpm, measuredAt: measuredAt, receivedAt: receivedAt)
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

  private func reading(_ bpm: Double, measuredAt: Date?, receivedAt: Date) {
    // The builder can call twice about one sample. Count each sample once.
    if let measuredAt = measuredAt {
      if let last = lastReadingAt, measuredAt <= last { return }
      lastReadingAt = measuredAt
    }
    events.send(
      "heartRate",
      [
        "bpm": bpm,
        "measuredAtMs": Self.milliseconds(measuredAt ?? receivedAt),
        "receivedAtMs": Self.milliseconds(receivedAt),
      ])
    readSource()
  }

  /// Who measured the latest sample. Statistics do not carry the device, so
  /// this reads the newest heart rate sample itself.
  private func readSource() {
    guard !readingSource, let since = startedAt, let asking = session else { return }
    readingSource = true
    let query = HKSampleQuery(
      sampleType: heartRate,
      predicate: HKQuery.predicateForSamples(
        withStart: since, end: nil, options: .strictStartDate),
      limit: 1,
      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
    ) { _, samples, error in
      DispatchQueue.main.async {
        guard self.session === asking else { return }
        self.readingSource = false
        if let error = error {
          if self.sourceErrorsSent.insert((error as NSError).code).inserted {
            self.events.send(error: error, during: "read the source")
          }
          return
        }
        guard let sample = samples?.first else { return }
        var source: [String: Any] = ["app": sample.sourceRevision.source.name]
        if let product = sample.sourceRevision.productType { source["product"] = product }
        if let device = sample.device?.name { source["device"] = device }
        if let model = sample.device?.model { source["model"] = model }
        if let maker = sample.device?.manufacturer { source["maker"] = maker }
        self.events.send("source", source)
      }
    }
    store.execute(query)
  }
}
