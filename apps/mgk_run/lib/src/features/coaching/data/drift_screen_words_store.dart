import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/screen_words.dart';
import 'screen_words_store.dart';

/// The real [ScreenWordsStore]: the `coach_screen_words` table.
///
/// A table and not a file, because a run deleted or corrected has to take its
/// review with it, and `AppDatabase` does that in the same transaction.
class DriftScreenWordsStore implements ScreenWordsStore {
  const DriftScreenWordsStore(this._db);

  final AppDatabase _db;

  @override
  Future<KeptWords?> read(
    String account,
    String surface,
    String subject,
  ) async {
    final row = await _db.screenWords(account, surface, subject);
    if (row == null) return null;
    final body = row.body;
    return KeptWords(
      account: row.accountId,
      surface: row.surface,
      subject: row.subject,
      about: row.about,
      tries: row.tries,
      at: row.askedAt,
      words: body == null
          ? null
          : ScreenWords(
              headline: row.headline,
              text: body,
              offerChange: row.offerChange,
            ),
    );
  }

  @override
  Future<void> write(KeptWords row) => _db.saveScreenWords(_companion(row));

  @override
  Future<bool> fill(KeptWords asked, ScreenWords words) => _db.fillScreenWords(
    accountId: asked.account,
    surface: asked.surface,
    subject: asked.subject,
    about: asked.about,
    tries: asked.tries,
    headline: words.headline,
    body: words.text,
    offerChange: words.offerChange,
  );

  @override
  Future<void> keepOnly(String? account) =>
      _db.forgetScreenWordsExcept(account);

  @override
  Future<void> forget(String account) => _db.forgetScreenWordsOf(account);

  static CoachScreenWordsCompanion _companion(KeptWords row) =>
      CoachScreenWordsCompanion.insert(
        accountId: row.account,
        surface: row.surface,
        subject: row.subject,
        about: row.about,
        tries: Value(row.tries),
        // Every column, so that writing over an old row leaves none of it.
        headline: Value(row.words?.headline),
        body: Value(row.words?.text),
        offerChange: Value(row.words?.offerChange ?? false),
        askedAt: row.at,
      );
}
