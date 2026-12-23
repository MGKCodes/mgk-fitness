import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/account_backup.dart';

/// The account's answer, in `core.backup_answers`.
///
/// Not an upload (`Uploads`): it holds no training, and turning backup off has
/// to reach the server while uploads are stopped.
class SupabaseAccountBackup implements AccountBackupStore {
  const SupabaseAccountBackup({SupabaseClient? client}) : _given = client;

  final SupabaseClient? _given;

  SupabaseQueryBuilder get _answers => (_given ?? Supabase.instance.client)
      .schema('core')
      .from('backup_answers');

  static const String _app = 'run';

  /// The table is not there: a server this app is ahead of. Backup is allowed,
  /// as it is with no answer.
  static bool _absent(PostgrestException e) =>
      e.code == 'PGRST205' || e.code == '42P01';

  static AccountBackupAnswer? _answer(Map<String, dynamic>? row) => row == null
      ? null
      : (on: row['is_on'] as bool, setAt: row['set_at'] as String);

  @override
  Future<AccountBackupAnswer?> read(String account) async {
    try {
      return _answer(
        await _answers
            .select('is_on, set_at')
            .eq('user_id', account)
            .eq('app', _app)
            .maybeSingle(),
      );
    } on PostgrestException catch (e) {
      if (_absent(e)) return null;
      rethrow;
    }
  }

  @override
  Future<AccountBackupAnswer?> write(String account, {required bool on}) async {
    try {
      return _answer(
        await _answers
            .upsert(<String, dynamic>{
              'user_id': account,
              'app': _app,
              'is_on': on,
            })
            .select('is_on, set_at')
            .single(),
      );
    } on PostgrestException catch (e) {
      if (_absent(e)) return null;
      rethrow;
    }
  }
}
