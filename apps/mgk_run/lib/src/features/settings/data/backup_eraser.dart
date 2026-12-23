import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/uploads.dart';
import '../../legal/domain/account_deleter.dart';

/// Removes everything the runner has stored in the shared project, without
/// touching their account.
///
/// This is what makes the backup switch honest. A control that stops *future*
/// uploads but leaves years of traces and transcripts sitting on a server is
/// not a withdrawal of consent, it is a pause — and under UK GDPR withdrawing
/// consent has to be as easy as giving it, with the data actually going.
///
/// Distinct from `public.runio_delete_account`, which also removes the login
/// and the shared profile. That is leaving; this is staying with the phone as
/// the only copy.
///
/// **Client-side on purpose.** Every `runio` table has
/// `for all using (user_id = auth.uid())`, and DELETE is granted to
/// `authenticated` — including on `coach_turns`, where UPDATE is revoked but
/// DELETE is deliberately kept for exactly this (see the coach_memory
/// migration). So the runner deletes their own rows with their own token,
/// which needs no privileged function and cannot reach anyone else's data.
/// The seam, so the switch can be tested without a Supabase project.
///
/// Withdrawal deleting nothing is not a bug a widget test can catch through
/// the concrete class: its constructor reaches `Supabase.instance`, so any test
/// touching it needs a live project and is therefore never written. That is how
/// this shipped unwired -- `legal_copy_test.dart` pinned the *words* of the
/// promise in four places while nothing asserted the behaviour at all.
abstract class BackupErasure {
  /// Deletes what the runner has stored. True when it all went.
  Future<bool> eraseAll();
}

class BackupEraser implements BackupErasure {
  BackupEraser({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  SupabaseQuerySchema get _run => _client.schema('run');
  SupabaseQuerySchema get _coach => _client.schema('coach');

  /// Deletes the runner's Run rows. Returns true when it all went.
  ///
  /// Only parents are deleted: `run_points`, `run_splits`, `plan_weeks`,
  /// `plan_sessions` and `turns` all cascade from them. Listing the children as
  /// well would be a second place to forget one.
  ///
  /// The coach is shared by every app in the suite, not owned by Run, but this
  /// switch is the runner asking for their cloud backup to go — and their
  /// conversations are part of that. What it must never do is take a sibling
  /// app's training data, which is why nothing here reaches into `lift`.
  ///
  /// **That rule was right and the code did not keep it.** Staying out of the
  /// `lift` schema is not enough, because `coach` is shared *within* itself:
  /// `coach.conversations` and `coach.summaries` are keyed per (person, app),
  /// so deleting on `user_id` alone erased the runner's LIFT conversations and
  /// their lifting memory as well — a sibling app's data, reached without ever
  /// touching a sibling app's schema.
  ///
  /// The columns have been there since `20260807130000_coach_memory_per_app`,
  /// whose own header says the to-do is for every client to "name the app
  /// explicitly — that is the whole to-do, and it is one line here". This is
  /// one of the places that never did.
  ///
  /// Nothing else goes up meanwhile ([Uploads.stoppedFor]): a backfill under way
  /// put back what this had just taken away.
  ///
  /// **It is for whoever asked.** What is on its way up is waited for, and
  /// somebody else can sign in meanwhile. Then it stops, and says it is not
  /// done: a delete sent in another session removes nothing and looks as if it
  /// had worked.
  @override
  Future<bool> eraseAll() async {
    final account = _client.auth.currentUser?.id;
    if (account == null) return false;
    return Uploads.of(_client).stoppedFor(() => _eraseAll(account));
  }

  Future<bool> _eraseAll(String userId) async {
    bool left() => _client.auth.currentUser?.id != userId;
    try {
      for (final table in const <String>['runs', 'plans', 'runner_profiles']) {
        if (left()) return false;
        await _run.from(table).delete().eq('user_id', userId);
      }
      for (final table in const <String>['conversations', 'summaries']) {
        if (left()) return false;
        await _coach
            .from(table)
            .delete()
            .eq('user_id', userId)
            .eq('app', 'run');
      }
      return !left();
    } on Object {
      // Reported rather than thrown: the caller has already turned the switch
      // off locally, so uploads have stopped either way. A failed erase must
      // be visible so the runner can try again, not silently successful.
      return false;
    }
  }
}

/// Deletes the account with nothing going up beside it.
///
/// The server deletes the rows and answers, and only then does the app sign
/// out. An upload in between would leave training on a server whose runner has
/// just been told it is gone.
class DeleterThatStopsUploads implements AccountDeleter {
  const DeleterThatStopsUploads(this._inner, {SupabaseClient? client})
    : _client = client;

  final AccountDeleter _inner;
  final SupabaseClient? _client;

  @override
  Future<AccountDeletionResult> deleteAccount({required DeletionScope scope}) {
    final client = _client ?? Supabase.instance.client;
    final account = client.auth.currentUser?.id;
    return Uploads.of(client).stoppedFor(() {
      // The server deletes whoever's session asks, and this one has waited.
      if (client.auth.currentUser?.id != account) {
        throw const AccountDeletionException(
          'Please sign in again, then retry the deletion.',
        );
      }
      return _inner.deleteAccount(scope: scope);
    }, leaving: true);
  }
}
