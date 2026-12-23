import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_mappers.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_backup_rows.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_history.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';

/// A plan's Monday is a Monday wherever the phone is.
///
/// The phone keeps a date as the moment it was midnight where the plan was
/// made. A test cannot move the process to another time zone, so the rule that
/// reads the date back is tested with the offsets given to it, and the store
/// with rows written as a phone somewhere else would have written them.
void main() {
  final start = DateTime(2026, 12, 7); // a Monday
  final race = DateTime(2027, 2, 28); // the Sunday of its twelfth week

  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: race,
    currentWeeklyMeters: 30000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
  );

  /// The moment it is midnight on [day], [hours] ahead of UTC.
  DateTime midnight(DateTime day, double hours) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).subtract(Duration(minutes: (hours * 60).round()));

  group('a day read back', () {
    // How far ahead of UTC each place is, in hours, at a moment: its winter
    // offset, or one more while its clocks are forward.
    double Function(DateTime) between(
      double winter,
      DateTime forward,
      DateTime back,
    ) =>
        (at) =>
            at.isBefore(forward) || !at.isBefore(back) ? winter : winter + 1;

    final london = between(
      0,
      DateTime.utc(2027, 3, 28, 1),
      DateTime.utc(2027, 10, 31, 1),
    );
    final newYork = between(
      -5,
      DateTime.utc(2027, 3, 14, 7),
      DateTime.utc(2027, 11, 7, 6),
    );
    final losAngeles = between(
      -8,
      DateTime.utc(2027, 3, 14, 10),
      DateTime.utc(2027, 11, 7, 9),
    );
    double auckland(DateTime at) =>
        at.isBefore(DateTime.utc(2027, 4, 3, 14)) ||
            !at.isBefore(DateTime.utc(2027, 9, 25, 14))
        ? 13
        : 12;
    final zones = <String, double Function(DateTime)>{
      'London': london,
      'New York': newYork,
      'Los Angeles': losAngeles,
      'Auckland': auckland,
      'Tokyo': (_) => 9,
      'Kolkata': (_) => 5.5,
      'Honolulu': (_) => -10,
      'UTC': (_) => 0,
    };
    Duration ahead(double hours) => Duration(minutes: (hours * 60).round());

    /// Midnight on [day] in a zone, by the offset it has at that midnight.
    DateTime midnightIn(double Function(DateTime) zone, DateTime day) {
      final guess = midnight(day, zone(midnight(day, 0)));
      return midnight(day, zone(guess));
    }

    for (final MapEntry(key: made, value: from) in zones.entries) {
      for (final MapEntry(key: read, value: to) in zones.entries) {
        test('made in $made, read in $read, is the same day all year', () {
          for (var i = 0; i < 400; i++) {
            final day = addDays(start, i);
            final moment = midnightIn(from, day);
            expect(
              storedDay(moment, offset: ahead(to(moment))),
              day,
              reason: '$moment',
            );
          }
        });
      }
    }

    // A race day saved with the time of day it was set, before 2.0.0.
    for (final (String zone, double hours, int hour) in <(String, double, int)>[
      ('London in winter', 0, 11),
      ('UTC-5', -5, 6),
      ('UTC-8', -8, 3),
    ]) {
      DateTime at(int minute, [int second = 0]) => midnight(
        start,
        hours,
      ).add(Duration(hours: hour, minutes: minute, seconds: second));

      test('a time no midnight has is the day here, at $hour in $zone', () {
        for (final moment in <DateTime>[at(7), at(0, 20), at(15, 1), at(59)]) {
          expect(storedDay(moment, offset: ahead(hours)), start);
        }
      });

      test('one on the quarter hour needs the plan to tell, at $hour in '
          '$zone', () {
        for (final minute in <int>[0, 15, 30, 45]) {
          // By itself it is midnight in a zone ahead, and nothing says not.
          expect(
            storedDay(at(minute), offset: ahead(hours)),
            addDays(start, 1),
          );
          expect(
            storedRaceDay(
              at(minute),
              start: midnight(start, hours),
              offset: ahead(hours),
            ),
            start,
          );
        }
      });
    }

    for (final first in <DateTime>[start, DateTime(2027, 7, 5)]) {
      for (final MapEntry(key: made, value: from) in zones.entries) {
        test('a race set in $made is its day in every zone, in a plan from '
            '${first.month}/${first.year}', () {
          final began = midnightIn(from, first);
          for (final MapEntry(key: read, value: to) in zones.entries) {
            for (var i = 0; i < 400; i++) {
              final day = addDays(first, i);
              final moment = midnightIn(from, day);
              for (final into in <Duration>[
                Duration.zero,
                const Duration(hours: 4),
                const Duration(hours: 11),
                const Duration(hours: 18, minutes: 30),
                const Duration(hours: 20, minutes: 7),
              ]) {
                final race = moment.add(into);
                expect(
                  storedRaceDay(race, start: began, offset: ahead(to(race))),
                  day,
                  reason: '$race read in $read',
                );
              }
            }
          }
        });
      }
    }

    test('made where it is read is that day, however far round it is', () {
      for (final hours in <double>[-11, -9.5, 5.75, 13.75, 14]) {
        expect(
          storedDay(midnight(start, hours), offset: ahead(hours)),
          start,
          reason: '$hours',
        );
      }
    });

    test('a midnight the clocks skipped is still its day', () {
      // Santiago goes from 24:00 to 01:00, so the day starts at one.
      expect(
        storedDay(
          DateTime.utc(2027, 9, 5, 4),
          offset: const Duration(hours: -3),
        ),
        DateTime(2027, 9, 5),
      );
    });
  });

  group('a plan on the phone', () {
    late AppDatabase db;
    late DriftPlanStore store;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      store = DriftPlanStore(db);
    });
    tearDown(() => db.close());

    /// Saved here, then its dates put as a phone at [hours] has them.
    Future<StoredPlan> madeAt(double hours) async {
      final made = StoredPlan(
        id: 'p',
        profile: profile,
        skeleton: buildSkeleton(profile, now: start),
        startDate: start,
      );
      await store.savePlan(made);
      await db
          .update(db.plans)
          .write(
            PlansCompanion(
              startDate: Value(midnight(start, hours)),
              eventDate: Value(midnight(race, hours)),
            ),
          );
      return (await store.loadActivePlan())!;
    }

    for (final (String place, double hours) in <(String, double)>[
      ('Auckland', 13),
      ('Tokyo', 9),
      ('Kolkata', 5.5),
      ('Paris', 1),
      ('London', 0),
      ('New York', -5),
      ('Los Angeles', -8),
      ('Honolulu', -10),
    ]) {
      test('made in $place has the same days here', () async {
        final plan = await madeAt(hours);
        expect(plan.startDate, start);
        expect(plan.profile.eventDate, race);
        // Every day of it is in its own week, first and last above all.
        for (var day = 0; day < 84; day++) {
          final on = addDays(start, day);
          expect(plan.weekIndexOn(on), day ~/ 7 + 1, reason: '$on');
          expect(
            plan.dateFor(weekIndex: day ~/ 7 + 1, weekday: on.weekday),
            on,
          );
        }
        expect(plan.hasStartedBy(addDays(start, -1)), isFalse);
        expect(plan.hasEndedBy(race), isFalse);
        expect(plan.hasEndedBy(addDays(race, 1)), isTrue);
        expect(raceWeekdayIn(plan, plan.skeleton.weeks.last), DateTime.sunday);

        final row = planRow(plan, 'runner');
        expect(row['start_date'], '2026-12-07');
        expect(row['event_date'], '2027-02-28');

        final record = (await store.loadHistory()).single;
        expect(record.startDate, start);
        expect(record.eventDate, race);
      });
    }

    test('a race day given with a time is kept as its day', () async {
      await store.savePlan(
        StoredPlan(
          id: 'p',
          profile: profile.copyWith(eventDate: DateTime(2027, 2, 28, 18, 30)),
          skeleton: buildSkeleton(profile, now: start),
          startDate: start,
        ),
      );
      expect((await store.loadActivePlan())!.profile.eventDate, race);
    });

    test('and one already stored with a time is read as its day', () async {
      await madeAt(0);
      for (final (int hour, int minute) in <(int, int)>[
        (3, 0),
        (11, 0),
        (11, 7),
        (18, 30),
      ]) {
        await db
            .update(db.plans)
            .write(
              PlansCompanion(
                startDate: Value(start),
                eventDate: Value(DateTime(2027, 2, 28, hour, minute)),
              ),
            );
        expect((await store.loadActivePlan())!.profile.eventDate, race);
        expect((await store.loadHistory()).single.eventDate, race);
      }
    });
  });

  test('a race day the coach heard is the day as written', () {
    for (final said in <String>[
      '2027-02-28',
      '2027-02-28T00:00:00Z',
      '2027-02-28T00:00:00+09:00',
      '2027-02-28T23:30:00-08:00',
    ]) {
      expect(
        goalChangeFromResponse(<String, dynamic>{'event_date': said}).eventDate,
        race,
        reason: said,
      );
      expect(
        intakeSlotsFromExtracted(<String, dynamic>{
          'event_date': said,
        }).eventDate,
        race,
        reason: said,
      );
    }
  });

  test('a plan left the Monday after the clocks go forward was left in '
      'week two', () {
    // Only an hour short of a week in London, and so week one, before.
    final record = PlanRecord(
      id: 'p',
      startDate: DateTime(2026, 3, 23),
      weeks: 12,
      isActive: false,
      endedAt: DateTime(2026, 3, 30, 0, 30),
    );
    expect(record.weekReached, 2);
  });
}
