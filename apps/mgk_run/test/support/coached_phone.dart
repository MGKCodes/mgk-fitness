import 'package:drift/native.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_mirror.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_repository.dart';
import 'package:mgk_run/src/features/coaching/data/consented_backups.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/supabase_plan_backup.dart';
import 'package:mgk_run/src/features/history/data/supabase_restore.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One phone: a database, and the coaching half of the app over it.
class CoachedPhone {
  CoachedPhone(
    this.client,
    this.now, {
    String made = 'plan-1000',
    BackupConsentStore? consent,
  }) : consent = consent ?? InMemoryBackupConsent(BackupConsent.granted) {
    plans = PlanRepository(
      store: DriftPlanStore(db),
      backup: ConsentedPlanBackup(
        inner: SupabasePlanBackup(client: client),
        consent: this.consent,
      ),
      now: () => now,
      newId: () => made,
    );
    memory = CoachMemoryRepository(
      store: DriftCoachMemoryStore(db),
      mirror: ConsentedMemoryMirror(
        inner: SupabaseCoachMemoryMirror(client: client),
        consent: this.consent,
      ),
      now: () => now,
    );
  }

  final SupabaseClient client;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final BackupConsentStore consent;
  DateTime now;
  late final PlanRepository plans;
  late final CoachMemoryRepository memory;

  /// What the next launch does.
  Future<void> catchUp() async {
    plans.catchUp();
    await memory.catchUp();
    await plans.pushesSettled;
  }

  /// A launch, as far as the plan and the memory go: Home reads today, which
  /// works out this week if it is not there yet, and then the catch-up.
  Future<void> launch() async {
    final plan = await plans.load();
    if (plan != null) await plans.today(plan);
    await catchUp();
  }

  Future<void> restore() async {
    await SupabaseRestore(
      db: db,
      consent: consent,
      client: client,
    ).restoreAll();
  }

  /// Everything a runner would see of the plan and the coach's memory.
  Future<Object> seen() async {
    final plan = (await plans.load())!;
    final conversations = await memory.conversations();
    return <Object?>[
      plan.id,
      plan.startDate,
      plan.profile.injuryNotes,
      <Object>[
        for (final w in plan.skeleton.weeks)
          (w.index, w.phase, w.volumeMeters.round(), w.isDeload),
      ],
      <Object>[
        for (final s in await db.sessionsForPlan(plan.id))
          (
            s.weekNumber,
            s.weekday,
            s.kind,
            s.targetDistanceM.round(),
            s.status,
          ),
      ],
      (await memory.summary())?.text,
      <Object>[for (final c in conversations) (c.id, c.kind)],
      <Object>[
        for (final c in conversations)
          for (final t in await memory.transcript(c.id))
            (t.conversationId, t.seq, t.role, t.text, t.at),
      ],
    ].toString();
  }
}
