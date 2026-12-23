import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/coached_phone.dart';
import '../support/row_server.dart';

/// **Opening an old phone takes nothing off a newer one's backup.**
///
/// A phone sends what it has changed, and what the server has no row for. What
/// only differs was changed somewhere else, and an old phone that sent its own
/// copy of that wiped the marks and the weeks a runner had made since.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late RowServer server;
  final phones = <CoachedPhone>[];
  final monday = DateTime(2026, 12, 7, 9);
  // In the second week of the plan made on [monday].
  final tuesday = DateTime(2026, 12, 15, 9);
  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2027, 3, 7),
    currentWeeklyMeters: 30123.4,
    longestRecentMeters: 12000.7,
    daysPerWeek: 4,
    strengthDaysPerWeek: 1,
    availableWeekdays: const <int>{2, 4, 6, 7},
    injuryNotes: 'left knee',
  );

  setUp(() async => server = await RowServer.start());
  tearDown(() async {
    for (final phone in phones) {
      await phone.plans.pushesSettled;
      await phone.client.dispose();
      await phone.db.close();
    }
    phones.clear();
    await server.close();
  });

  Future<CoachedPhone> phone(DateTime now, {String made = 'plan-2000'}) async {
    final SupabaseClient client = await server.client(userId: 'sam');
    final phone = CoachedPhone(client, now, made: made);
    phones.add(phone);
    return phone;
  }

  Future<void> say(CoachedPhone phone, String text) => phone.memory.appendTurn(
    conversationId: 'c1',
    role: CoachRole.user,
    text: text,
  );

  Future<void> mark(CoachedPhone phone, SessionStatus status) async {
    expect(
      await phone.plans.markToday((await phone.plans.load())!, status),
      isTrue,
    );
    await phone.plans.pushesSettled;
  }

  /// Has the coach change the first run of week [number].
  Future<void> revise(CoachedPhone phone, int number, double meters) async {
    final plan = (await phone.plans.load())!;
    final week = await phone.plans.weekFor(
      plan,
      plan.skeleton.weeks[number - 1],
    );
    await phone.plans.saveRevisedWeek(
      plan,
      TrainingWeek(
        skeletonIndex: number,
        sessions: <PlannedSession>[
          PlannedSession(
            weekday: week.runs.first.weekday,
            kind: SessionKind.easy,
            distanceMeters: meters,
          ),
          ...week.sessions.skip(1),
        ],
      ),
    );
    await phone.plans.pushesSettled;
  }

  /// A makes the plan; B is a new phone that has restored it. Both in week 2.
  Future<(CoachedPhone, CoachedPhone)> two({
    Future<void> Function(CoachedPhone a)? first,
  }) async {
    final a = await phone(monday, made: 'plan-1000');
    await a.plans.create(profile);
    await say(a, 'From A.');
    await a.memory.replaceSummary('Written by A.');
    await a.plans.pushesSettled;
    a.now = tuesday;
    await first?.call(a);
    final b = await phone(tuesday);
    await b.restore();
    return (a, b);
  }

  String copy() => <String>[
    for (final table in server.held.keys.toList()..sort())
      for (final row in server.rows(table)) '$table $row',
  ].join('\n');

  Map<String, dynamic> session(int week) => server
      .rows('plan_sessions')
      .singleWhere((r) => r['id'] == 'plan-1000-w$week-d2');

  /// What B did is on the server, and opening A changes not a letter of it.
  Future<void> survives(CoachedPhone a) async {
    final before = copy();
    server.calls.clear();
    await a.launch();
    expect(copy(), before);
    expect(server.writes, isEmpty);
    expect(server.refused, isEmpty);
  }

  group('opening A keeps what B did:', () {
    test('a new plan', () async {
      final (a, b) = await two();
      await b.plans.create(profile);
      await b.plans.pushesSettled;
      await survives(a);
    });

    test('a changed week that A has too', () async {
      final (a, b) = await two();
      await revise(b, 2, 3210);
      expect(session(2)['target_distance_m'], 3210);
      await survives(a);
    });

    test('a mark in a week A has too', () async {
      final (a, b) = await two();
      await mark(b, SessionStatus.completed);
      expect(session(2)['status'], 'completed');
      await survives(a);
    });

    test('a mark and a change in a week A works out as it opens', () async {
      final (a, b) = await two();
      a.now = b.now = tuesday.add(const Duration(days: 14));
      await revise(b, 4, 3210);
      await mark(b, SessionStatus.completed);
      expect(session(4)['status'], 'completed');
      await survives(a);
    });

    test('a mark on a session A had marked before', () async {
      final (a, b) = await two(first: (a) => mark(a, SessionStatus.skipped));
      await mark(b, SessionStatus.completed);
      expect(session(2)['status'], 'completed');
      await survives(a);
    });

    test('taking back a mark A had made', () async {
      final (a, b) = await two(first: (a) => mark(a, SessionStatus.completed));
      await mark(b, SessionStatus.planned);
      expect(session(2)['status'], 'planned');
      await survives(a);
    });

    test('a later summary', () async {
      final (a, b) = await two();
      b.now = tuesday.add(const Duration(hours: 1));
      await b.memory.replaceSummary('Written by B.');
      await survives(a);
    });

    test('more turns', () async {
      final (a, b) = await two();
      await say(b, 'From B.');
      expect(server.rows('turns'), hasLength(2));
      await survives(a);
    });

    test('a month of it, with A in a drawer', () async {
      final (a, b) = await two();
      for (final week in <int>[2, 3, 4, 5]) {
        b.now = tuesday.add(Duration(days: 7 * (week - 2)));
        await revise(b, week, 3000.0 + week);
        await mark(b, SessionStatus.completed);
      }
      a.now = b.now;
      await survives(a);
      for (final week in <int>[2, 3, 4, 5]) {
        expect(session(week)['status'], 'completed');
        expect(session(week)['target_distance_m'], 3000.0 + week);
      }
    });
  });

  test(
    'a mark B restored does not go back over the one A made since',
    () async {
      final (a, b) = await two(first: (a) => mark(a, SessionStatus.completed));
      expect(
        (await b.db.sessionAt('plan-1000', 2, 2))!.statusAt,
        (await a.db.sessionAt('plan-1000', 2, 2))!.statusAt,
        reason: 'the restore keeps when it was made',
      );
      await mark(a, SessionStatus.skipped);
      await survives(b);
      expect(session(2)['status'], 'skipped');
    },
  );

  test('a mark A could not send does not go over a later one', () async {
    final (a, b) = await two();
    server.lost = (_) => true;
    await mark(a, SessionStatus.skipped);
    server.lost = null;
    await mark(b, SessionStatus.completed);
    session(2)['status_at'] = DateTime.now()
        .add(const Duration(hours: 1))
        .toUtc()
        .toIso8601String();
    await survives(a);
    // And that is the end of it.
    expect(await a.db.unsentForPlan('plan-1000'), isEmpty);
  });

  test('a mark on a day the other phone took out is kept', () async {
    final (a, b) = await two();
    server.rows('plan_sessions').remove(session(2));
    await mark(a, SessionStatus.completed);
    await a.catchUp();
    expect(session(2)['status'], 'completed');
    server.calls.clear();
    await a.catchUp();
    await b.catchUp();
    expect(server.writes, isEmpty);
  });

  test('the new phone lost, the old one opened, a third restored', () async {
    final (a, b) = await two();
    await revise(b, 2, 3210);
    await mark(b, SessionStatus.completed);
    await b.memory.replaceSummary('Written by B.');
    a.now = tuesday.add(const Duration(days: 1));
    await a.launch();

    final c = await phone(tuesday);
    await c.restore();
    final restored = (await c.db.sessionAt('plan-1000', 2, 2))!;
    expect((restored.targetDistanceM, restored.status), (3210, 'completed'));
    expect(restored.statusAt, isNotNull);
    expect((await c.memory.summary())!.text, 'Written by B.');
  });

  test('two phones in use leave each other alone once settled', () async {
    final (a, b) = await two();
    await revise(b, 2, 3210);
    await mark(b, SessionStatus.completed);
    await revise(a, 1, 4321);
    await say(a, 'More from A.');
    await a.launch();
    await b.launch();
    final settled = copy();
    for (var i = 0; i < 6; i++) {
      for (final phone in <CoachedPhone>[a, b]) {
        server.calls.clear();
        await phone.launch();
        expect(server.writes, isEmpty, reason: 'launch $i');
        expect(server.calls, hasLength(6));
      }
    }
    expect(copy(), settled);
  });

  test('a summary replaced while an older one is going up', () async {
    final a = await phone(monday, made: 'plan-1000');
    server.lost = (_) => true;
    await a.memory.replaceSummary('Old.');
    server.lost = null;
    a.now = monday.add(const Duration(minutes: 5));
    var writes = 0;
    server.onCall = (call) async {
      if (call.table != 'summaries' || call.method != 'POST') return;
      // The old one lands after the new one has.
      if (++writes == 1) await a.memory.replaceSummary('New.');
    };
    await a.memory.catchUp();
    expect(server.rows('summaries').single['summary'], 'New.');
    server.calls.clear();
    await a.memory.catchUp();
    expect(server.writes, isEmpty);
  });

  test('a mark changed while it was going up is still owed', () async {
    final (a, _) = await two();
    final held = Completer<void>();
    server.onCall = (call) async {
      if (call.method == 'PATCH') await held.future;
    };
    final plan = (await a.plans.load())!;
    await a.plans.markToday(plan, SessionStatus.completed);
    while (!server.writes.contains('PATCH plan_sessions')) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // The app is closed on the second: its upload never leaves.
    await a.db.setSessionStatus(
      planId: 'plan-1000',
      weekNumber: 2,
      weekday: 2,
      status: 'skipped',
      statusAt: DateTime.now(),
    );
    held.complete();
    await a.plans.pushesSettled;
    expect(session(2)['status'], 'completed');
    await a.catchUp();
    expect(session(2)['status'], 'skipped');
  });

  test('what is changed with backup off goes up when it is on', () async {
    final (a, b) = await two();
    await b.consent.write(BackupConsent.declined);
    server.calls.clear();
    await mark(b, SessionStatus.completed);
    await b.catchUp();
    expect(server.calls, isEmpty);
    await b.consent.write(BackupConsent.granted);
    await b.catchUp();
    expect(session(2)['status'], 'completed');
    await survives(a);
  });

  test('a restore and a catch-up together send nothing', () async {
    await two();
    final before = copy();
    final c = await phone(tuesday);
    server.calls.clear();
    await Future.wait(<Future<void>>[c.restore(), c.catchUp()]);
    await c.catchUp();
    expect(server.writes, isEmpty);
    expect(copy(), before);
  });

  test('a week changed before its marks were back takes them up', () async {
    final a = await phone(monday, made: 'plan-1000');
    await a.plans.create(profile);
    a.now = tuesday;
    await a.plans.today((await a.plans.load())!);
    await mark(a, SessionStatus.completed);
    await a.consent.write(BackupConsent.declined);
    await BackupEraser(client: a.client).eraseAll();
    await a.consent.write(BackupConsent.granted);
    // Cut off between the plan's weeks and its sessions.
    server.lost = (call) =>
        call.method == 'POST' && call.table == 'plan_sessions';
    await a.catchUp();
    server.lost = null;
    expect(server.rows('plan_sessions'), isEmpty);

    await revise(a, 2, 3210);
    expect(session(2)['target_distance_m'], 3210);
    expect(session(2)['status'], 'completed');
    expect(session(2)['status_at'], isNotNull);
    // The week that was not touched follows, and then all is there.
    await a.catchUp();
    expect(session(2)['status'], 'completed');
    await survives(a);
  });

  group('the current plan on the server,', () {
    List<Object?> plans() => <Object?>[
      for (final row in server.rows('plans')) (row['id'], row['status']),
    ];

    test('retired by a phone that died there, is current again', () async {
      final (a, b) = await two();
      server.lost = (call) => call.method == 'POST';
      await b.plans.create(profile);
      await b.plans.pushesSettled;
      server.lost = null;
      expect(plans(), <Object?>[('plan-1000', 'superseded')]);

      await a.launch();
      expect(plans(), <Object?>[('plan-1000', 'active')]);
      final c = await phone(tuesday);
      await c.restore();
      expect((await c.plans.load())?.id, 'plan-1000');
      await survives(a);

      // It had not died after all.
      await b.launch();
      expect(plans(), <Object?>[
        ('plan-1000', 'superseded'),
        ('plan-2000', 'active'),
      ]);
    });

    test('retired for a newer one, stays retired', () async {
      final (a, b) = await two();
      await b.plans.create(profile);
      await b.plans.pushesSettled;
      await survives(a);
      expect(plans(), <Object?>[
        ('plan-1000', 'superseded'),
        ('plan-2000', 'active'),
      ]);
    });
  });
}
