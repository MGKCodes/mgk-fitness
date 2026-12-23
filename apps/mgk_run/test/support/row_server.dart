import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_postgrest.dart';

/// A PostgREST that keeps its rows, for asking what a backup left behind.
///
/// `FakePostgrest` writes down each request; this one answers it as the
/// project would. It holds the rules that decide whether a row lands: the
/// policies (`user_id = auth.uid()`), the primary keys, the foreign keys and
/// their cascades. It holds a runner's answer about backing up as
/// `20261223150000_run_backup_answer.sql` does: none means allowed, and while
/// it is off no row of a backup is added or changed. And what Postgres does to a value on the way through: a
/// `real` column rounds, and `jsonb` puts its keys in an order of its own.
///
/// Plain `test()` only, for the reason `FakePostgrest` gives.
class RowServer {
  RowServer._(this._server);

  final HttpServer _server;

  final Map<String, List<Map<String, dynamic>>> _tables =
      <String, List<Map<String, dynamic>>>{};

  /// Every request, in the order it arrived.
  final List<PostgrestCall> calls = <PostgrestCall>[];

  /// Each write a rule turned down, and why.
  final List<String> refused = <String>[];

  /// Whether the project has the migration that keeps the answer.
  bool keepsAnswers = true;

  int _stamps = 0;

  /// Called with each request before its rows are touched.
  Future<void> Function(PostgrestCall call)? onCall;

  /// Whether the connection goes before [PostgrestCall] is acted on.
  bool Function(PostgrestCall call)? lost;

  /// Whether it goes after the call is acted on, so nobody hears the answer.
  bool Function(PostgrestCall call)? unheard;

  static const Map<String, List<String>> _keys = <String, List<String>>{
    'runs': <String>['id'],
    'run_points': <String>['run_id', 'seq'],
    'run_splits': <String>['run_id', 'seq'],
    'plans': <String>['id'],
    'plan_weeks': <String>['id'],
    'plan_sessions': <String>['id'],
    'runner_profiles': <String>['user_id'],
    'conversations': <String>['id'],
    'turns': <String>['id'],
    'summaries': <String>['user_id', 'app'],
    'backup_answers': <String>['user_id', 'app'],
  };

  /// Whether [user] has turned backup off for Run.
  bool _isOff(String? user) =>
      keepsAnswers &&
      rows('backup_answers').any(
        (r) => r['user_id'] == user && r['app'] == 'run' && r['is_on'] == false,
      );

  /// Whether the answer decides about [row]. Lift's rows in the coach's tables
  /// are never its business.
  bool _isBackup(String table, Map<String, dynamic> row) => switch (table) {
    'backup_answers' => false,
    'conversations' || 'summaries' => (row['app'] ?? 'run') == 'run',
    'turns' => rows('conversations').any(
      (c) => c['id'] == row['conversation_id'] && (c['app'] ?? 'run') == 'run',
    ),
    _ => _keys.containsKey(table),
  };

  (int, Object?) _refuse(PostgrestCall call) {
    refused.add('$call: backup is off');
    return (
      403,
      <String, Object?>{
        'message': 'new row violates row-level security policy',
        'code': '42501',
      },
    );
  }

  /// Each child table, with its parent and the column that names it.
  static const Map<String, (String, String)> _parents =
      <String, (String, String)>{
        'run_points': ('runs', 'run_id'),
        'run_splits': ('runs', 'run_id'),
        'plan_weeks': ('plans', 'plan_id'),
        'plan_sessions': ('plans', 'plan_id'),
        'turns': ('conversations', 'conversation_id'),
      };

  static const Set<String> _real = <String>{
    'distance_m',
    'avg_pace_s_per_km',
    'elevation_gain_m',
    'elevation_max_m',
    'altitude_m',
    'accuracy_m',
    'goal_distance_m',
    'current_weekly_m',
    'longest_recent_m',
    'longest_run_m',
    'time_trial_distance_m',
    'target_volume_m',
    'long_run_m',
    'target_distance_m',
  };

  static Future<RowServer> start() async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final server = RowServer._(http);
    http.listen((request) => unawaited(server._answer(request)));
    return server;
  }

  Future<void> close() => _server.close(force: true);

  Future<SupabaseClient> client({required String userId}) async {
    final client = SupabaseClient(
      'http://${_server.address.host}:${_server.port}',
      'publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await FakePostgrest.signIn(client, userId);
    return client;
  }

  /// What [table] holds, whoever's it is.
  List<Map<String, dynamic>> rows(String table) =>
      _tables[table] ??= <Map<String, dynamic>>[];

  /// How many rows each table that has any holds.
  Map<String, int> get held => <String, int>{
    for (final MapEntry(:key, :value) in _tables.entries)
      if (value.isNotEmpty) key: value.length,
  };

  /// Every request since [calls] was last cleared that was not a read.
  List<String> get writes => <String>[
    for (final call in calls)
      if (call.method != 'GET') '${call.method} ${call.table}',
  ];

  Future<void> _answer(HttpRequest request) async {
    final text = await utf8.decoder.bind(request).join();
    final call = PostgrestCall(
      method: request.method,
      uri: request.uri,
      schema: null,
      body: text.isEmpty ? null : jsonDecode(text),
      sentBy: RegExp(
        r'^Bearer token of (.+)$',
      ).firstMatch(request.headers.value('authorization') ?? '')?.group(1),
    );
    calls.add(call);
    await onCall?.call(call);
    if (lost?.call(call) ?? false) {
      (await request.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    final (int status, Object? body) = request.uri.path.startsWith('/auth/')
        ? (204, null)
        : _act(
            call,
            request.headers['prefer']?.join(',') ?? '',
            one:
                request.headers.value('accept')?.contains('vnd.pgrst.object') ??
                false,
          );
    if (unheard?.call(call) ?? false) {
      (await request.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json;
    if (body != null) request.response.write(jsonEncode(body));
    try {
      await request.response.close();
    } on Object {
      // Whoever asked has gone.
    }
  }

  (int, Object?) _act(PostgrestCall call, String prefer, {bool one = false}) {
    if (call.table == 'backup_answers' && !keepsAnswers) {
      return (
        404,
        <String, Object?>{'message': 'no such table', 'code': 'PGRST205'},
      );
    }
    final table = rows(call.table);
    final mine = <Map<String, dynamic>>[
      for (final row in table)
        if (row['user_id'] == call.sentBy && _matches(row, call.uri)) row,
    ];
    switch (call.method) {
      case 'GET':
        return (200, _read(call, mine));
      case 'POST':
        final sent = switch (call.body) {
          final List<dynamic> all => all.cast<Map<String, dynamic>>(),
          final Object? one => <Map<String, dynamic>>[
            one! as Map<String, dynamic>,
          ],
        };
        // One statement: every row of it lands, or none does.
        for (final row in sent) {
          if (_isOff(call.sentBy) && _isBackup(call.table, row)) {
            return _refuse(call);
          }
          if (_fault(call, row) case final String why) {
            refused.add('$call: $why');
            return (403, <String, Object?>{'message': why, 'code': why});
          }
        }
        for (final row in sent) {
          _put(call.table, row, ignore: prefer.contains('ignore-duplicates'));
        }
        if (!prefer.contains('representation')) return (201, null);
        final landed = <Map<String, dynamic>>[
          for (final row in sent) _existing(call.table, row)!,
        ];
        return (201, one ? landed.single : landed);
      case 'PATCH':
        if (_isOff(call.sentBy) &&
            mine.any((row) => _isBackup(call.table, row))) {
          return _refuse(call);
        }
        for (final row in mine) {
          row.addAll(_stored(call.body! as Map<String, dynamic>));
        }
        return prefer.contains('representation') ? (200, mine) : (204, null);
      case 'DELETE':
        for (final row in mine) {
          table.remove(row);
          for (final MapEntry(key: child, value: (parent, column))
              in _parents.entries) {
            if (parent != call.table) continue;
            rows(child).removeWhere((r) => r[column] == row['id']);
          }
        }
        return (204, null);
    }
    return (405, null);
  }

  Map<String, dynamic>? _existing(String table, Map<String, dynamic> row) {
    for (final had in rows(table)) {
      if (_keys[table]!.every((key) => had[key] == row[key])) return had;
    }
    return null;
  }

  String? _fault(PostgrestCall call, Map<String, dynamic> row) {
    final had = _existing(call.table, row);
    if (row['user_id'] != call.sentBy ||
        (had != null && had['user_id'] != call.sentBy)) {
      return 'policy';
    }
    if (_parents[call.table] case (final String parent, final String column)) {
      if (!rows(parent).any((r) => r['id'] == row[column])) return 'no parent';
    }
    if (call.table == 'plans' &&
        row['status'] == 'active' &&
        rows('plans').any(
          (r) =>
              r['user_id'] == row['user_id'] &&
              r['status'] == 'active' &&
              r['id'] != row['id'],
        )) {
      return 'a second active plan';
    }
    return null;
  }

  void _put(String table, Map<String, dynamic> row, {required bool ignore}) {
    final had = _existing(table, row);
    if (table == 'backup_answers') {
      // The server's stamp, whatever was sent.
      row = <String, dynamic>{...row, 'set_at': 'stamp ${++_stamps}'};
    }
    if (had == null) {
      final now = DateTime.now().toUtc().toIso8601String();
      rows(table).add(<String, dynamic>{
        if (table == 'plans') 'created_at': now,
        if (table == 'conversations') 'started_at': now,
        if (table == 'plan_sessions') ...<String, dynamic>{
          'status': 'planned',
          'status_at': null,
        },
        ..._stored(row),
      });
    } else if (!ignore) {
      had.addAll(_stored(row));
    }
  }

  static Map<String, dynamic> _stored(Map<String, dynamic> row) =>
      <String, dynamic>{
        for (final MapEntry(:key, :value) in row.entries)
          key: value is num && _real.contains(key)
              ? double.parse(
                  Float32List.fromList(<double>[
                    value.toDouble(),
                  ]).first.toStringAsPrecision(9),
                )
              : _jsonb(value),
      };

  static Object? _jsonb(Object? value) => switch (value) {
    final Map<String, dynamic> map => SplayTreeMap<String, dynamic>.of(
      <String, dynamic>{
        for (final MapEntry(:key, :value) in map.entries) key: _jsonb(value),
      },
    ),
    final List<dynamic> list => <Object?>[for (final v in list) _jsonb(v)],
    _ => value,
  };

  static final RegExp _embedded = RegExp(r'(\w+)\(');

  List<Map<String, dynamic>> _read(
    PostgrestCall call,
    List<Map<String, dynamic>> mine,
  ) {
    final asked = call.uri.queryParameters;
    final children = <String>[
      for (final match in _embedded.allMatches(asked['select'] ?? ''))
        match.group(1)!,
    ];
    return <Map<String, dynamic>>[
      for (final row in _page(mine, asked['order'], asked))
        <String, dynamic>{
          ...row,
          for (final child in children)
            child: _page(
              <Map<String, dynamic>>[
                for (final r in rows(child))
                  if (r['user_id'] == call.sentBy &&
                      r[_parents[child]!.$2] == row['id'])
                    r,
              ],
              asked['$child.order'],
              <String, String>{'limit': ?asked['$child.limit']},
            ),
        },
    ];
  }

  static List<Map<String, dynamic>> _page(
    List<Map<String, dynamic>> rows,
    String? order,
    Map<String, String> asked,
  ) {
    final sorted = rows.toList();
    if (order != null) {
      final parts = order.split('.');
      sorted.sort((a, b) {
        final way = (a[parts.first] as Comparable<Object?>).compareTo(
          b[parts.first],
        );
        return parts[1] == 'desc' ? -way : way;
      });
    }
    // No more than a thousand, and nothing said about it.
    final limit = int.parse(asked['limit'] ?? '1000');
    return sorted
        .skip(int.parse(asked['offset'] ?? '0'))
        .take(limit > 1000 ? 1000 : limit)
        .toList();
  }

  static const Set<String> _notFilters = <String>{
    'select',
    'order',
    'limit',
    'offset',
    'on_conflict',
    'columns',
  };

  static bool _matches(Map<String, dynamic> row, Uri uri) {
    for (final MapEntry(key: column, value: filters)
        in uri.queryParametersAll.entries) {
      if (_notFilters.contains(column) || column.contains('.')) continue;
      for (final filter in filters) {
        final dot = filter.indexOf('.');
        final wanted = filter.substring(dot + 1);
        final value = '${row[column]}';
        final ok = switch (filter.substring(0, dot)) {
          'eq' => value == wanted,
          'neq' => value != wanted,
          'lt' => DateTime.parse(value).isBefore(DateTime.parse(wanted)),
          'gte' => !DateTime.parse(value).isBefore(DateTime.parse(wanted)),
          'in' =>
            wanted
                .substring(1, wanted.length - 1)
                .replaceAll('"', '')
                .split(',')
                .contains(value),
          final String other => throw UnsupportedError(other),
        };
        if (!ok) return false;
      }
    }
    return true;
  }
}
