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

/// What a runner is told while what was stored has still to be deleted.
const String kStoredDataNotRemovedYet =
    'Backup is off, but your stored data could not be removed yet. The app '
    'tries again each time you open it.';

/// What this phone last knew of an account's answer, and what it still owes it.
typedef BackupAnswerNote = ({
  /// The stamp of the answer this phone last saw or gave.
  String? seen,

  /// What was last said here, on or off, while it has still to reach the
  /// server.
  bool? unsent,

  /// Whether what is stored has still to be deleted because backup was turned
  /// off here. It stays until the delete is known to have worked.
  bool deleteOwed,

  /// Whether an off said here may have reached the server without this phone
  /// hearing that it did, before the runner turned backup on again. An off found
  /// there is then not another phone's doing.
  bool offUnheard,

  /// Whether backup went off here because it was turned off on another phone,
  /// and the runner has not been told yet.
  bool offElsewhere,
});

const BackupAnswerNote kNoBackupAnswerNote = (
  seen: null,
  unsent: null,
  deleteOwed: false,
  offUnheard: false,
  offElsewhere: false,
);

/// Where the notes are kept, by account. Neither throws.
///
/// By account, because what one of them is owed can only be done in its own
/// session. If somebody else signs in first it waits here.
abstract interface class BackupAnswerNotes {
  Future<Map<String, BackupAnswerNote>> read();
  Future<void> write(Map<String, BackupAnswerNote> notes);
}

class InMemoryBackupAnswerNotes implements BackupAnswerNotes {
  Map<String, BackupAnswerNote> _notes = const <String, BackupAnswerNote>{};

  @override
  Future<Map<String, BackupAnswerNote>> read() async =>
      <String, BackupAnswerNote>{..._notes};

  @override
  Future<void> write(Map<String, BackupAnswerNote> notes) async =>
      _notes = <String, BackupAnswerNote>{...notes};
}

/// What a look at the account's answer came to.
enum BackupAnswerCheck {
  /// Nothing changed here, or it could not be read.
  nothing,

  /// The account has backup off, and it is now off on this phone too.
  turnedOff,

  /// Backup is off and this phone has still to delete what was stored:
  /// [AccountBackupConsent.deleteStored].
  deleteOwed,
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

  /// One at a time with the server, so two answers cannot cross on the way.
  Future<void> _last = Future<void>.value();

  /// One at a time with the notes, which never wait on the server.
  Future<void> _lastEdit = Future<void>.value();

  /// Counts what has been said here. Work that began before the switch was
  /// used must not undo it with what it knew.
  int _said = 0;

  /// How many answers given here are on their way.
  int _answering = 0;

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final Future<T> mine = _last.then((_) => work());
    _last = mine.then<void>((_) {}, onError: (_) {});
    return mine;
  }

  Future<BackupAnswerNote> _noteFor(String account) async =>
      (await _notes.read())[account] ?? kNoBackupAnswerNote;

  /// Accounts that no longer exist, which nothing late may note again.
  final Set<String> _gone = <String>{};

  Future<void> _edit(
    String account,
    BackupAnswerNote Function(BackupAnswerNote note) change,
  ) => _lastEdit = _lastEdit.then((_) async {
    if (_gone.contains(account)) return;
    final notes = await _notes.read();
    notes[account] = change(notes[account] ?? kNoBackupAnswerNote);
    await _notes.write(notes);
  });

  /// An off that is owed counts from the moment it was noted, which is before
  /// the phone's own answer is written.
  @override
  Future<BackupConsent> read() async {
    final here = await _phone.read();
    final account = _signedIn();
    if (!here.allowsBackup || account == null) return here;
    return (await _noteFor(account)).unsent == false
        ? BackupConsent.declined
        : here;
  }

  /// Records the answer here and, when backup is being turned on or off, on
  /// the account.
  ///
  /// Off is noted as owed and written here first, so nothing waits on the
  /// server to stop and an app closed at any point still tells the account. It
  /// is on the account before this completes, so what another phone sends while
  /// the stored copy is being deleted is refused. On is the other way about.
  ///
  /// **A no from a phone that was not backing up is that phone's alone.** It is
  /// the answer to "keep a copy?" on a new phone, and must not end the backup
  /// of the one it replaces.
  @override
  Future<void> write(BackupConsent consent) async {
    _answering++;
    try {
      await _write(consent, ++_said);
    } finally {
      _answering--;
    }
  }

  Future<void> _write(BackupConsent consent, int said) async {
    final account = _signedIn();
    if (consent == BackupConsent.unknown) {
      await _phone.write(consent);
      await _forgetWhatIsSettled();
      return;
    }
    if (account == null) return _phone.write(consent);
    final on = consent.allowsBackup;
    if (!on) {
      final was = await read();
      if (was.allowsBackup) {
        await _edit(
          account,
          (note) => (
            seen: note.seen,
            unsent: false,
            deleteOwed: true,
            offUnheard: note.offUnheard,
            offElsewhere: false,
          ),
        );
      }
      await _phone.write(consent);
      if (!was.allowsBackup) return;
    }
    await _inTurn(() async {
      if (_signedIn() != account || said != _said) return;
      if (on) {
        await _edit(
          account,
          (note) => (
            seen: note.seen,
            unsent: true,
            deleteOwed: note.deleteOwed,
            offUnheard: note.offUnheard || note.unsent == false,
            offElsewhere: false,
          ),
        );
      }
      await _give(account, on: on, said: said);
      if (!on || _signedIn() != account || said != _said) return;
      await _phone.write(consent);
    });
  }

  static BackupAnswerNote _with(BackupAnswerNote note, {bool? deleteOwed}) => (
    seen: note.seen,
    unsent: note.unsent,
    deleteOwed: deleteOwed ?? note.deleteOwed,
    offUnheard: note.offUnheard,
    offElsewhere: note.offElsewhere,
  );

  /// The phone has been erased or its account deleted. An off, and a delete,
  /// that an account is still owed outlive that.
  Future<void> _forgetWhatIsSettled() => _lastEdit = _lastEdit.then((_) async {
    final notes = await _notes.read();
    await _notes.write(<String, BackupAnswerNote>{
      for (final MapEntry(key: account, value: note) in notes.entries)
        if (note.unsent == false || note.deleteOwed)
          account: (
            seen: note.seen,
            unsent: note.unsent == false ? false : null,
            deleteOwed: note.deleteOwed,
            offUnheard: false,
            offElsewhere: false,
          ),
    });
  });

  /// Forgets [account], whose login has been deleted: nothing can be owed to it,
  /// and its id does not stay on the phone.
  Future<void> forgetAccount(String account) {
    _gone.add(account);
    return _lastEdit = _lastEdit.then((_) async {
      final notes = await _notes.read();
      if (notes.remove(account) != null) await _notes.write(notes);
    });
  }

  /// Tells the account. Kept as unsent when it could not be told.
  ///
  /// A delete is owed no longer once the account has heard an on, and not
  /// before: if the on never arrives, what is stored has still to go.
  Future<bool> _give(
    String account, {
    required bool on,
    required int said,
  }) async {
    try {
      final given = await _account.write(account, on: on).timeout(timeout);
      await _edit(
        account,
        (note) => (
          seen: given?.setAt,
          unsent: said == _said ? null : note.unsent,
          deleteOwed: note.deleteOwed && !(on && said == _said),
          offUnheard: false,
          offElsewhere: note.offElsewhere,
        ),
      );
      return true;
    } on Object {
      return false;
    }
  }

  /// Learns what the account says now, and acts on it.
  ///
  /// An off given here with no signal is passed on whatever the account says
  /// by then: an off made on any phone counts. An on is passed on only while the
  /// account's answer is still the one this phone last saw. If it has moved,
  /// somebody answered on another phone and nothing says which came later.
  ///
  /// Asks nothing for a phone with no yes that owes its account nothing. Never
  /// throws.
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
    final said = _said;
    final note = await _noteFor(account);
    final off = note.unsent == false;
    var here = await _phone.read();
    if (_signedIn() != account) return BackupAnswerCheck.nothing;
    if (off && here.allowsBackup) {
      // Closed between noting the off and writing it.
      await _phone.write(here = BackupConsent.declined);
    }
    final on = here.allowsBackup;
    if (!on && !off && !note.deleteOwed) return BackupAnswerCheck.nothing;

    if (off) {
      if (!await _give(account, on: false, said: said) || said != _said) {
        return BackupAnswerCheck.nothing;
      }
      // Another phone may have sent more since a delete that worked.
      await _edit(account, (note) => _with(note, deleteOwed: true));
      return BackupAnswerCheck.deleteOwed;
    }

    final theirs = await _account.read(account).timeout(timeout);
    // The switch was used while this waited, and what it says is on its way.
    if (_signedIn() != account || said != _said) {
      return BackupAnswerCheck.nothing;
    }
    if (on && note.unsent == true && theirs?.setAt == note.seen) {
      await _give(account, on: true, said: said);
      return BackupAnswerCheck.nothing;
    }
    final stops = on && theirs != null && !theirs.on;
    if (stops) await _phone.write(BackupConsent.declined);
    // Not once the account says on again, from here or from another phone.
    final deletes = note.deleteOwed && (!on || stops) && !(theirs?.on ?? false);
    await _edit(
      account,
      (now) => said != _said
          ? now
          : (
              seen: theirs?.setAt,
              unsent: null,
              deleteOwed: deletes,
              offUnheard: false,
              offElsewhere: (stops && !note.offUnheard) || now.offElsewhere,
            ),
    );
    if (deletes) return BackupAnswerCheck.deleteOwed;
    return stops ? BackupAnswerCheck.turnedOff : BackupAnswerCheck.nothing;
  }

  /// Deletes what is stored with [delete], which answers whether it all went.
  /// Until it does, the delete stays owed and each look asks for it again.
  Future<bool> deleteStored(Future<bool> Function() delete) async {
    final account = _signedIn();
    if (account == null) return false;
    final said = _said;
    final gone = await delete();
    if (gone && _signedIn() == account && said == _said) {
      await _edit(account, (note) => _with(note, deleteOwed: false));
    }
    return gone;
  }

  /// Whether a row the server refused was refused because backup is off for
  /// the account. The phone's own answer is off by the time this says so,
  /// unless the runner is using the switch, and then the row was refused under
  /// the answer before.
  Future<bool> isOff() async {
    final said = _said;
    final answering = _answering > 0;
    await check();
    return answering || said != _said || !(await read()).allowsBackup;
  }

  /// Whether to say that backup was turned off on another phone.
  Future<bool> turnedOffElsewhere() async {
    final account = _signedIn();
    return account != null && (await _noteFor(account)).offElsewhere;
  }

  /// Whether to say that what was stored has still to be deleted.
  Future<bool> deleteIsOwed() async {
    final account = _signedIn();
    return account != null && (await _noteFor(account)).deleteOwed;
  }

  /// The runner has read it.
  Future<void> told() async {
    final account = _signedIn();
    if (account == null) return;
    await _edit(
      account,
      (note) => (
        seen: note.seen,
        unsent: note.unsent,
        deleteOwed: note.deleteOwed,
        offUnheard: note.offUnheard,
        offElsewhere: false,
      ),
    );
  }
}
