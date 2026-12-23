/// How a run felt, as the runner answers it: one of four words.
///
/// **A way of answering a field that was already there.** A run's effort is a
/// number from 1 to 10 (`RunDraft.rpe`), and it is the number that is stored,
/// backed up and given to the coach. Nothing here is saved.
enum RunFeel {
  easy('Easy', 3),
  fine('Fine', 5),
  hard('Hard', 8),
  allOut('All out', 10);

  const RunFeel(this.word, this.effort);

  final String word;

  /// What choosing this one stores.
  final int effort;

  /// The word for a stored effort. Every whole number from 1 to 10 has one,
  /// because runs were given all ten before there were words. Null for no
  /// effort, and for a number that is not one.
  static RunFeel? of(int? effort) => switch (effort) {
    1 || 2 || 3 => easy,
    4 || 5 || 6 => fine,
    7 || 8 => hard,
    9 || 10 => allOut,
    _ => null,
  };
}
