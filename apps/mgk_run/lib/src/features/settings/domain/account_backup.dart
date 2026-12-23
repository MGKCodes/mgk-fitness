import 'backup_consent.dart';

/// What the account says about backing up, whichever phone it was said on
/// (ADR-0054).
///
/// [setAt] is the server's stamp, and is only ever compared with another of
/// them. Phones' clocks disagree, so no time of theirs is used.
typedef AccountBackupAnswer = ({bool on, String setAt});

/// What a runner is told when another phone turned backup off, once.
const String kBackupOffElsewhere =
    'Backup was turned off on another phone. Nothing is being backed up from '
    'this one.';

/// Where the account's answer is kept: the server, in the running app.
abstract interface class AccountBackupStore {
  /// The answer, or null when none has been given, which means allowed.
  ///
  /// Throws when it could not be read.
  Future<AccountBackupAnswer?> read(String account);

  /// Gives it, and answers with it as stored. Null when the server has nowhere
  /// to keep one. Throws when it did not arrive.
  Future<AccountBackupAnswer?> write(String account, {required bool on});
}

/// What this phone last knew of its account's answer.
typedef BackupAnswerNote = ({
  /// Whose it is. A note of another account's says nothing.
  String? account,

  /// The stamp of the answer this phone last saw or gave.
  String? seen,

  /// Whether what was last said here has still to reach the server.
  bool unsent,

  /// Whether backup went off here because it was turned off on another phone,
  /// and the runner has not been told yet.
  bool offElsewhere,
});

const BackupAnswerNote kNoBackupAnswerNote = (
  account: null,
  seen: null,
  unsent: false,
  offElsewhere: false,
);

/// Where the note is kept. Neither throws.
abstract interface class BackupAnswerNotes {
  Future<BackupAnswerNote> read();
  Future<void> write(BackupAnswerNote note);
}

class InMemoryBackupAnswerNotes implements BackupAnswerNotes {
  BackupAnswerNote _note = kNoBackupAnswerNote;

  @override
  Future<BackupAnswerNote> read() async => _note;

  @override
  Future<void> write(BackupAnswerNote note) async => _note = note;
}

/// What a look at the account's answer came to.
enum BackupAnswerCheck {
  /// Nothing changed here, or it could not be read.
  nothing,

  /// Backup was turned off on another phone, and is now off on this one.
  turnedOff,

  /// An off said here with no signal has now reached the account. What was
  /// stored has still to be removed.
  offArrived,
}

/// This phone's answer about backing up, kept in step with its account's.
///
/// **Off on one phone is off for the account** (ADR-0054). The phone's own yes
/// still decides whether anything leaves it, and a yes given on one phone turns
/// backup on on no other. What the account adds is that a yes stops counting
/// once backup has been turned off somewhere else.
///
/// Everything that reads the answer reads it here, off the phone. The account
/// is asked at launch and when the app comes back to the front ([check]), never
/// for each upload: the server refuses what is sent in between.
class AccountBackupConsent implements BackupConsentStore {
  AccountBackupConsent({
    required BackupConsentStore phone,
    required AccountBackupStore account,
    required BackupAnswerNotes notes,
    required String? Function() signedIn,
    this.timeout = const Duration(seconds: 5),
  }) : _phone = phone,
       _account = account,
       _notes = notes,
       _signedIn = signedIn;

  final BackupConsentStore _phone;
  final AccountBackupStore _account;
  final BackupAnswerNotes _notes;
  final String? Function() _signedIn;

  /// How long the server gets. A launch and a switch both wait on it.
  final Duration timeout;

  /// One at a time, so a look that began before the switch was used cannot
  /// undo it with what it read.
  Future<void> _last = Future<void>.value();

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final Future<T> mine = _last.then((_) => work());
    _last = mine.then<void>((_) {}, onError: (_) {});
    return mine;
  }

  Future<BackupAnswerNote> _noteFor(String account) async {
    final note = await _notes.read();
    return note.account == account
        ? note
        : (account: account, seen: null, unsent: false, offElsewhere: false);
  }

  @override
  Future<BackupConsent> read() => _phone.read();

  /// Records the answer here and, when backup is being turned on or off, on
  /// the account.
  ///
  /// Off is written here first, so nothing waits on the server to stop, and on
  /// the account before this completes, so what another phone sends while the
  /// stored copy is being deleted is refused. On is the other way about.
  ///
  /// **A no from a phone that was not backing up is that phone's alone.** It is
  /// the answer to "keep a copy?" on a new phone, and must not end the backup
  /// of the one it replaces.
  @override
  Future<void> write(BackupConsent consent) async {
    final account = _signedIn();
    if (consent == BackupConsent.unknown || account == null) {
      await _phone.write(consent);
      await _notes.write(kNoBackupAnswerNote);
      return;
    }
    final on = consent.allowsBackup;
    if (!on) {
      final was = await _phone.read();
      await _phone.write(consent);
      if (!was.allowsBackup) return;
    }
    await _inTurn(() async {
      if (_signedIn() != account) return;
      final note = await _noteFor(account);
      await _notes.write((
        account: account,
        seen: note.seen,
        unsent: true,
        offElsewhere: false,
      ));
      await _give(account, on: on);
      if (on && _signedIn() == account) await _phone.write(consent);
    });
  }

  /// Tells the account. Kept as unsent when it could not be told.
  Future<bool> _give(String account, {required bool on}) async {
    try {
      final given = await _account.write(account, on: on).timeout(timeout);
      await _notes.write((
        account: account,
        seen: given?.setAt,
        unsent: false,
        offElsewhere: false,
      ));
      return true;
    } on Object {
      return false;
    }
  }

  /// Learns what the account says now, and acts on it.
  ///
  /// An answer given here with no signal is passed on, but only while the
  /// account's is still the one this phone last saw. If it has moved, somebody
  /// answered on another phone and nothing says which came later, so off is
  /// what counts.
  ///
  /// Asks nothing for a phone with no yes and nothing to pass on. Never throws.
  Future<BackupAnswerCheck> check() => _inTurn(() async {
    try {
      return await _check();
    } on Object {
      return BackupAnswerCheck.nothing;
    }
  });

  Future<BackupAnswerCheck> _check() async {
    final account = _signedIn();
    if (account == null) return BackupAnswerCheck.nothing;
    final here = await _phone.read();
    final note = await _noteFor(account);
    if (here.needsAsking || (!here.allowsBackup && !note.unsent)) {
      return BackupAnswerCheck.nothing;
    }

    final theirs = await _account.read(account).timeout(timeout);
    if (_signedIn() != account) return BackupAnswerCheck.nothing;
    if (note.unsent && theirs?.setAt == note.seen) {
      final arrived = await _give(account, on: here.allowsBackup);
      return arrived && !here.allowsBackup
          ? BackupAnswerCheck.offArrived
          : BackupAnswerCheck.nothing;
    }
    // Looked at again: the switch may have been used while this was waiting.
    final stops =
        theirs != null && !theirs.on && (await _phone.read()).allowsBackup;
    if (stops) await _phone.write(BackupConsent.declined);
    await _notes.write((
      account: account,
      seen: theirs?.setAt,
      unsent: false,
      offElsewhere: stops || note.offElsewhere,
    ));
    return stops ? BackupAnswerCheck.turnedOff : BackupAnswerCheck.nothing;
  }

  /// Whether a row the server refused was refused because backup is off for
  /// the account. The phone's own answer is off by the time this says so.
  Future<bool> isOff() async {
    await check();
    return !(await read()).allowsBackup;
  }

  /// Whether to say that backup was turned off on another phone.
  Future<bool> turnedOffElsewhere() async {
    final account = _signedIn();
    if (account == null) return false;
    return (await _noteFor(account)).offElsewhere;
  }

  /// The runner has read it.
  Future<void> told() => _inTurn(() async {
    final note = await _notes.read();
    if (!note.offElsewhere) return;
    await _notes.write((
      account: note.account,
      seen: note.seen,
      unsent: note.unsent,
      offElsewhere: false,
    ));
  });
}
