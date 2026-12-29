/// What Health measured beside a session: its average and highest heart rate,
/// and the calories it burned.
///
/// **On the phone and nowhere else** (decision 0015): not backed up, not sent
/// to the coach, and with no `toString` that prints one. A figure there was
/// nothing for is null, never 0, and is not shown.
class SessionFigures {
  const SessionFigures({
    this.averageBpm,
    this.maximumBpm,
    this.activeKilocalories,
  });

  static const SessionFigures none = SessionFigures();

  final int? averageBpm;
  final int? maximumBpm;
  final double? activeKilocalories;

  bool get isEmpty =>
      averageBpm == null && maximumBpm == null && activeKilocalories == null;
}
