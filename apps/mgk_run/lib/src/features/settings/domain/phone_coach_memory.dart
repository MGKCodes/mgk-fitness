/// What the coach knows of a runner on this phone, and who they are, and the way
/// to remove that and nothing else (ADR-0055).
///
/// A phone's copy can outlive its account, and then the next account to sign in
/// claims it. That passes on the training. It must not pass on what somebody
/// told the coach.
abstract interface class PhoneCoachMemory {
  /// Removes the conversations, what the coach remembers, the injury notes kept
  /// with the plan, the name the coach uses and the photo. The runs and the plan
  /// stay.
  ///
  /// Throws if any of it could not be removed, so that nobody hands the phone
  /// on as though it had been.
  Future<void> forget();
}
