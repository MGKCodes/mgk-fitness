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
///  * nothing at all is asked while [kScreenWordsOpen] is false;
///  * nothing is sent unless somebody is signed in and subscribed, the coach is
///    on, and the account's yes covers these ([AiConsent.coversScreenWords]);
///  * one at a time, and once for each run, day and week. A question is
///    written down before it is sent, so an app closed half way has still
///    asked it;
///  * a question that never left the phone does not count, nor one the server
///    turned away because the yes had not reached it;
///  * an answer is kept only once every figure in it has been checked;
///  * a question goes out as the account it was asked for, or not at all;
///  * kept words are one account's, and are deleted when it leaves or takes its
///    yes back. An answer that lands after that is thrown away.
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
    this.isOpen = kScreenWordsOpen,
    DateTime Function()? now,
  }) : _client = client,
       _store = store,
       _consent = consent,
       _account = account,
       _mayAsk = mayAsk,
       _now = now ?? DateTime.now;

  /// Whether these are written at all. Shut, nothing is asked and nothing is
  /// shown, whoever has agreed to what. Deleting what was kept still works.
  final bool isOpen;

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

  /// And one week's check-in, also the server's limit.
  static const int checkInTries = 3;

  static int triesFor(ScreenSurface surface) => switch (surface) {
    ScreenSurface.runReview => runTries,
    ScreenSurface.todayLine || ScreenSurface.planLine => lineTries,
    ScreenSurface.checkIn => checkInTries,
  };

  /// How long nothing is asked after the server has said there is no yes,
  /// doubled each time it says so again: what it was sent went to somebody who,
  /// as far as it knows, has not agreed.
  static const Duration pause = Duration(minutes: 10);

  int _refusals = 0;
  DateTime? _pausedUntil;

  bool get _isPaused => _pausedUntil?.isAfter(_now()) ?? false;

  /// What was written about [about], or null.
  ///
  /// Only to an account whose yes covers these. Not only to one that is still
  /// subscribed: what was written stays readable.
  Future<ScreenWords?> kept(
    ScreenSurface surface, {
    required String subject,
    required String about,
  }) async {
    if (!isOpen) return null;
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
    if (!isOpen) return Future<ScreenWords?>.value();
    // Now, and not when its turn comes: by then somebody else may be signed in.
    final String? account;
    try {
      account = _account();
    } catch (_) {
      return Future<ScreenWords?>.value();
    }
    if (account == null) return Future<ScreenWords?>.value();
    final who = account;
    final done = _last.then(
      (_) => _wordsFor(who, request, subject, about, onlyIfOwed: onlyIfOwed),
    );
    // Never throws, so one that fails cannot stop the ones behind it.
    _last = done.then<void>((_) {});
    return done;
  }

  Future<ScreenWords?> _wordsFor(
    String account,
    ScreenRequest request,
    String subject,
    String about, {
    required bool onlyIfOwed,
  }) async {
    try {
      if (!await _isCovered(account)) return null;
      final surface = request.surface;
      final before = await _store.read(account, surface.wire, subject);
      final isSame = before?.about == about;
      if (before == null ? onlyIfOwed : isSame && before.tries > 0) {
        return before?.words;
      }
      if ((before?.tries ?? 0) >= triesFor(surface)) return null;
      if (!await _mayAsk() || _account() != account) return null;

      final at = _now();
      KeptWords row(String about, int tries) => KeptWords(
        account: account,
        surface: surface.wire,
        subject: subject,
        about: about,
        tries: tries,
        at: at,
      );
      // What the row says when this turns out not to have been a try.
      final owed = row(before?.about ?? about, before?.tries ?? 0);
      if (_isPaused) {
        if (before == null) await _store.write(owed);
        return null;
      }
      final asked = row(about, (before?.tries ?? 0) + 1);
      // Before it goes. If this cannot be written, nothing would remember that
      // it was asked, so it is not.
      await _store.write(asked);
      // The last thing before it leaves. Anything above may have taken long
      // enough for them to sign out or to take the yes back.
      if (!await _isCovered(account)) {
        await _store.forget(account);
        return null;
      }

      final reply = await _client.ask(request);
      if (!await _isCovered(account)) {
        await _store.forget(account);
        return null;
      }
      switch (reply) {
        case ScreenNotSent() || ScreenNotAgreed():
          if (reply is ScreenNotAgreed) {
            _pausedUntil = _now().add(pause * (1 << _refusals.clamp(0, 6)));
            _refusals++;
          }
          // Only if the question is still there: a run deleted meanwhile must
          // not have a row put back for it.
          if (await _store.read(account, surface.wire, subject) != null) {
            await _store.write(owed);
          }
          return null;
        case ScreenNoAnswer():
          return null;
        case ScreenAnswered(:final data):
          _refusals = 0;
          final words = screenWordsFrom(request, data);
          if (words == null || !await _store.fill(asked, words)) return null;
          // Taken back while it was being written down.
          if (await _isCovered(account)) return words;
          await _store.forget(account);
          return null;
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
    if (!isOpen) return null;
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

  /// Whether the runner's yes covers these. Null when nobody is signed in, whose
  /// words went when they left, and when it could not be told: false is what
  /// their words are deleted on.
  Future<bool?> isAgreed() async {
    try {
      final account = _account();
      if (account == null) return null;
      return await _isCovered(account);
    } catch (_) {
      return null;
    }
  }

  /// Deletes everything kept for whoever is signed in, whose yes was taken back.
  /// False when it could not, to be tried again at the next look.
  Future<bool> forgetMine() async {
    try {
      if (_account() case final String account) await _store.forget(account);
      return true;
    } catch (_) {
      return false;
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
