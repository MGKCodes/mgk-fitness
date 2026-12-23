import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// An upload that stopped because the runner it was for has gone, asked for
/// their data to be removed, or turned backup off on another phone. Nothing
/// failed, so nothing reports it as failing.
class UploadNotWanted implements Exception {
  const UploadNotWanted();

  @override
  String toString() => 'UploadNotWanted';
}

/// Everything going up to Supabase through one client.
///
/// **An upload is for the account it was started for** (ADR-0035). Most are
/// several requests with a wait after each, and each request goes out in the
/// session of whoever is signed in by then. The server cannot tell: a row that
/// says it belongs to the account sending it is a good row. So an [Upload] is
/// begun once, names its account once, and sends nothing more after that
/// account has signed out, whoever is here next.
///
/// An erased phone needs no rule of its own. Both ways of erasing one come
/// after its account has signed out.
class Uploads {
  Uploads._(this._client) {
    _client.auth.onAuthStateChange.listen((state) {
      if (state.event != AuthChangeEvent.signedOut) return;
      _signOuts++;
      _stopped = false;
    }, onError: (_) {});
  }

  /// One for each client, so that every uploader shares it.
  factory Uploads.of(SupabaseClient client) =>
      _all[client] ??= Uploads._(client);

  static final Expando<Uploads> _all = Expando<Uploads>();

  final SupabaseClient _client;

  /// Tells two sessions of the same account apart: the phone may have been
  /// erased between them.
  int _signOuts = 0;

  /// Moved on when the runner asks for what is stored to be removed.
  int _removals = 0;
  bool _stopped = false;

  final Set<Future<void>> _onTheWay = <Future<void>>{};

  /// Asked when the server refuses a row: whether that is because backup is off
  /// for the account (ADR-0054). Then nothing failed.
  Future<bool> Function()? whenRefused;

  /// An upload for whoever is signed in, or null when nobody is.
  ///
  /// Throws [UploadNotWanted] while their data is being removed.
  Upload? begin() {
    final account = _client.auth.currentUser?.id;
    if (account == null) return null;
    if (_stopped) throw const UploadNotWanted();
    return Upload._(this, account, _signOuts, _removals);
  }

  /// Runs [remove], which takes the runner's rows off the server, with nothing
  /// going up beside it.
  ///
  /// What is under way stops, and a request already sent is waited for, for a
  /// while: landing after the deletion it would put back what was removed.
  /// When [leaving], nothing starts again until the account has signed out.
  Future<T> stoppedFor<T>(
    Future<T> Function() remove, {
    bool leaving = false,
  }) async {
    _removals++;
    _stopped = true;
    try {
      await Future.wait(
        _onTheWay,
      ).timeout(const Duration(seconds: 10), onTimeout: () => const <void>[]);
      final T done = await remove();
      if (!leaving) _stopped = false;
      return done;
    } catch (_) {
      _stopped = false;
      rethrow;
    }
  }
}

/// One upload, however many requests it takes.
class Upload {
  Upload._(this._uploads, this.account, this._signOuts, this._removals);

  final Uploads _uploads;

  /// Whose it is. Every row and every filter names it, so the server refuses
  /// one that a change of session in the last moment sent as somebody else.
  final String account;

  final int _signOuts;
  final int _removals;

  void _mustBeWanted() {
    if (_uploads._client.auth.currentUser?.id != account ||
        _uploads._signOuts != _signOuts ||
        _uploads._removals != _removals) {
      throw const UploadNotWanted();
    }
  }

  /// Sends [request], unless the upload is no longer wanted. Throws
  /// [UploadNotWanted] then, and when it stopped being wanted on the way.
  Future<T> send<T>(Future<T> Function() request) async {
    _mustBeWanted();
    // Wrapped once: a query is sent again each time it is awaited.
    final Future<T> sent = () async {
      return await request();
    }();
    final Future<void> settled = sent.then<void>((_) {}, onError: (_) {});
    _uploads._onTheWay.add(settled);
    try {
      final T answer = await sent;
      _mustBeWanted();
      return answer;
    } catch (e) {
      // Its account has gone, so the failure is nobody's here to be told of.
      _mustBeWanted();
      if (e is PostgrestException && e.code == '42501') {
        final off = await _uploads.whenRefused?.call() ?? false;
        if (off) throw const UploadNotWanted();
      }
      rethrow;
    } finally {
      _uploads._onTheWay.remove(settled);
    }
  }
}
