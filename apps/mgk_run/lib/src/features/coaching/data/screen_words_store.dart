import '../domain/screen_words.dart';

/// One thing asked for a screen, and what came of it.
class KeptWords {
  const KeptWords({
    required this.account,
    required this.surface,
    required this.subject,
    required this.about,
    required this.tries,
    required this.at,
    this.words,
  });

  final String account;

  /// [ScreenSurface.wire], or [opened].
  final String surface;

  /// The run, the day or the plan week it is about.
  final String subject;

  /// What it was written about, as text, to tell when that has changed.
  final String about;

  /// How many times the server has been asked.
  final int tries;

  final DateTime at;

  /// Null for one that was asked and has nothing to show.
  final ScreenWords? words;

  /// The surface of the one row that is not an answer: when this account could
  /// first be written to on this phone.
  static const String opened = 'open';
}

/// Where the coach's words for the screens are kept: **on this phone and
/// nowhere else**, by account.
abstract interface class ScreenWordsStore {
  Future<KeptWords?> read(String account, String surface, String subject);

  /// Writes [row] whole, over any there for the same thing.
  Future<void> write(KeptWords row);

  /// Puts [words] in [asked]'s row, if it is still there and still the same
  /// question. Answers whether it was.
  Future<bool> fill(KeptWords asked, ScreenWords words);

  /// Deletes every account's but [account]'s, and everybody's when it is null.
  Future<void> keepOnly(String? account);

  /// Deletes everything of [account]'s.
  Future<void> forget(String account);
}

/// A [ScreenWordsStore] that lasts as long as the object. For tests and the
/// preview.
class InMemoryScreenWordsStore implements ScreenWordsStore {
  final Map<(String, String, String), KeptWords> rows =
      <(String, String, String), KeptWords>{};

  static (String, String, String) _key(KeptWords row) =>
      (row.account, row.surface, row.subject);

  @override
  Future<KeptWords?> read(
    String account,
    String surface,
    String subject,
  ) async => rows[(account, surface, subject)];

  @override
  Future<void> write(KeptWords row) async => rows[_key(row)] = row;

  @override
  Future<bool> fill(KeptWords asked, ScreenWords words) async {
    final there = rows[_key(asked)];
    if (there == null ||
        there.about != asked.about ||
        there.tries != asked.tries) {
      return false;
    }
    rows[_key(asked)] = KeptWords(
      account: there.account,
      surface: there.surface,
      subject: there.subject,
      about: there.about,
      tries: there.tries,
      at: there.at,
      words: words,
    );
    return true;
  }

  @override
  Future<void> keepOnly(String? account) async =>
      rows.removeWhere((key, _) => key.$1 != account);

  @override
  Future<void> forget(String account) async =>
      rows.removeWhere((key, _) => key.$1 == account);
}
