import 'dart:async';

import '../domain/ai_consent.dart';
import '../domain/screen_words.dart';
import 'screen_words_client.dart';
import 'screen_words_store.dart';

/// Asks the coach for the words on Run's screens, once each, and keeps them.
///
/// The rules are the server's contract ("What the app must do" in
/// `supabase/functions/coach/README.md`):
///
///  * nothing is sent unless somebody is signed in and subscribed, the coach is
///    on, and the account's yes covers these ([AiConsent.coversScreenWords]);
///  * one at a time, and once for each run, day and week. A question is
///    written down before it is sent, so an app closed half way has still
///    asked it;
///  * a question that never left the phone does not count;
///  * an answer is kept only once every figure in it has been checked;
///  * kept words are one account's, and are deleted when it leaves.
///
/// **Never throws, and never holds anything up.** Every way this can fail
/// answers null, and the screen goes on showing the app's own words.
class ScreenWordsKeeper {
  ScreenWordsKeeper({
    required ScreenWordsClient client,
    required ScreenWordsStore store,
    required AiConsentStore consent,
    required String? Function() account,
    required FutureOr<bool> Function() mayAsk,
    DateTime Function()? now,
  }) : _client = client,
       _store = store,
       _consent = consent,
       _account = account,
       _mayAsk = mayAsk,
       _now = now ?? DateTime.now;

  final ScreenWordsClient _client;
  final ScreenWordsStore _store;
  final AiConsentStore _consent;
  final String? Function() _account;

  /// Whether the runner is subscribed, the coach is on and the training on this
  /// phone is theirs. The rest is asked here.
  final FutureOr<bool> Function() _mayAsk;

  final DateTime Function() _now;

  /// The last call to be asked for, which the next one waits on.
  Future<void> _last = Future<void>.value();

  /// The most times one run may be asked about: once, and once more if its
  /// figures are corrected.
  static const int runTries = 2;

  /// And one day's line, whose subject can change several times in a day. The
  /// server's limit, so that a changing plan cannot run into it.
  static const int lineTries = 4;

  /// What was written about [about], or null.
  ///
  /// Only to an account whose yes covers these. What becomes of kept words when
  /// it is taken back is R1's to decide; until then they are not shown.
  Future<ScreenWords?> kept(
    ScreenSurface surface, {
    required String subject,
    required String about,
  }) async {
    try {
      final account = _account();
      if (account == null || !await _isCovered(account)) return null;
      final row = await _store.read(account, surface.wire, subject);
      return row != null && row.about == about && _account() == account
          ? row.words
          : null;
    } catch (_) {
      return null;
    }
  }

  /// [kept], or else asked for now.
  ///
  /// [onlyIfOwed] asks only when it was asked for before and either never left
  /// the phone or was about something that has since changed. For a run opened
  /// from the log: one the coach was never asked about, because it is older than
  /// the subscription or came from a backup, stays that way.
  Future<ScreenWords?> wordsFor(
    ScreenRequest request, {
    required String subject,
    required String about,
    bool onlyIfOwed = false,
  }) {
    final done = _last.then(
      (_) => _wordsFor(request, subject, about, onlyIfOwed: onlyIfOwed),
    );
    // Never throws, so one that fails cannot stop the ones behind it.
    _last = done.then<void>((_) {});
    return done;
  }

  Future<ScreenWords?> _wordsFor(
    ScreenRequest request,
    String subject,
    String about, {
    required bool onlyIfOwed,
  }) async {
    try {
      final account = _account();
      if (account == null || !await _isCovered(account)) return null;
      final surface = request.surface;
      final before = await _store.read(account, surface.wire, subject);
      final isSame = before?.about == about;
      if (before == null ? onlyIfOwed : isSame && before.tries > 0) {
        return before?.words;
      }
      final most = surface == ScreenSurface.runReview ? runTries : lineTries;
      if ((before?.tries ?? 0) >= most) return null;
      if (!await _mayAsk() || _account() != account) return null;

      final asked = KeptWords(
        account: account,
        surface: surface.wire,
        subject: subject,
        about: about,
        tries: (before?.tries ?? 0) + 1,
        at: _now(),
      );
      // Before it goes. If this cannot be written, nothing would remember that
      // it was asked, so it is not.
      await _store.write(asked);

      switch (await _client.ask(request)) {
        case ScreenNotSent():
          // Only if the question is still there: a run deleted meanwhile must
          // not have a row put back for it.
          if (await _store.read(account, surface.wire, subject) != null) {
            await _store.write(
              KeptWords(
                account: account,
                surface: surface.wire,
                subject: subject,
                about: before?.about ?? about,
                tries: before?.tries ?? 0,
                at: asked.at,
              ),
            );
          }
          return null;
        case ScreenNoAnswer():
          return null;
        case ScreenAnswered(:final data):
          final words = screenWordsFrom(request, data);
          if (words == null || _account() != account) return null;
          return await _store.fill(asked, words) ? words : null;
      }
    } catch (_) {
      return null;
    }
  }

  /// Since when the coach has been able to write to this account's screens, or
  /// null while it cannot.
  ///
  /// The later of the yes and the first time this phone saw everything in
  /// place, which it writes down here. **Nothing that was over before then is
  /// asked about.** A runner who signs out and in again starts from then: the
  /// record of what was asked went with them, and this keeps a week from being
  /// asked about twice.
  Future<DateTime?> openSince() async {
    try {
      final account = _account();
      final answer = await _consent.agreement();
      if (account == null || answer == null || !answer.coversScreenWords) {
        return null;
      }
      if (!await _mayAsk() || _account() != account) return null;
      var row = await _store.read(account, KeptWords.opened, '');
      if (row == null) {
        row = KeptWords(
          account: account,
          surface: KeptWords.opened,
          subject: '',
          about: '',
          tries: 0,
          at: _now(),
        );
        await _store.write(row);
      }
      return row.at.isAfter(answer.at) ? row.at : answer.at;
    } catch (_) {
      return null;
    }
  }

  /// Deletes what was kept for anybody but whoever is signed in, and all of it
  /// when nobody is.
  Future<void> forgetOthers() async {
    try {
      await _store.keepOnly(_account());
    } catch (_) {
      // Read only by account, so what could not be deleted is not shown. The
      // next launch tries again.
    }
  }

  Future<bool> _isCovered(String account) async =>
      ((await _consent.agreement())?.coversScreenWords ?? false) &&
      _account() == account;
}
