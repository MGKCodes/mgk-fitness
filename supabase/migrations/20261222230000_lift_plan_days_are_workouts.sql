-- A plan's day is a saved workout
--
-- A plan was a thing of its own beside the workouts a lifter saves: its
-- movements lived in `lift.plan_slots`, the lifter's in `lift.workouts`, and
-- nothing joined them. The plan could only be replaced whole, and the lifter
-- who used the app most trained from three saved workouts while his plan
-- showed a week he had never started.
--
-- `day_workouts` joins them: one entry per entry of `day_order`, the id of
-- the saved workout that day is, or null for a day with none (a plan a coach
-- built before this, whose slots are its own).
--
-- **Not a foreign key.** An array cannot be one, and it should not behave as
-- one either: a workout the lifter deletes must not take the plan with it.
-- The app reads a day whose workout is gone from the slots below.
--
-- **`plan_slots` is still written.** Lift 2.0.1 is on the stores and reads a
-- plan from its slots, and so does the coach function. `replace_plan` keeps
-- writing them, as the day stood when the week was saved, so an older build
-- shows the same week and never an empty one.
--
-- NOT APPLIED when written (2026-12-22). When it is, this file takes the
-- version production stamps, as the ones before it did.

alter table lift.plans
  add column if not exists day_workouts text[] not null default '{}';

comment on column lift.plans.day_workouts is
  'The saved workout (lift.workouts.id) behind each entry of day_order, null for a day with none. Not a foreign key: deleting a workout leaves the plan.';

-- The same function, with two changes.
--
-- 1. It writes `day_workouts`.
-- 2. What the lifter told the coach carries forward. A week the lifter
--    arranges has no intake of its own, and `goal`, `equipment`,
--    `injury_notes` and `intake` are what the coach reads to know them: moving
--    Legs to Thursday must not make the coach forget a bad shoulder. Before
--    this an absent intake was written as null into a not-null column, so a
--    plan could not be saved without one at all.
create or replace function lift.replace_plan(plan jsonb, slots jsonb)
returns void
language plpgsql
security invoker
set search_path to ''
as $$
declare
  caller uuid := auth.uid();
  new_plan text := plan ->> 'id';
  was lift.plans%rowtype;
begin
  if caller is null then
    raise exception 'replace_plan needs a signed-in caller'
      using errcode = '42501';
  end if;
  if new_plan is null or new_plan = '' then
    raise exception 'replace_plan needs a plan id'
      using errcode = '22023';
  end if;

  -- The plan being replaced, for what carries forward. None is fine.
  select * into was
    from lift.plans
   where user_id = caller and status = 'active'
   limit 1;

  -- Supersede first: the partial unique index allows one active plan.
  update lift.plans
     set status = 'superseded'
   where user_id = caller and status = 'active';

  insert into lift.plans
    (id, user_id, status, split, day_order, day_workouts, rationale,
     days_per_week, available_weekdays, started_at, goal, equipment,
     injury_notes, intake)
  values
    (new_plan,
     caller,
     'active',
     coalesce(plan ->> 'split', 'Full body'),
     coalesce(array(select jsonb_array_elements_text(plan -> 'day_order')),
              '{}'),
     case when jsonb_typeof(plan -> 'day_workouts') = 'array'
          then array(select nullif(w #>> '{}', '')
                       from jsonb_array_elements(plan -> 'day_workouts')
                              with ordinality as d(w, n)
                      order by n)
          else '{}'::text[]
     end,
     plan ->> 'rationale',
     (plan ->> 'days_per_week')::smallint,
     array(select (jsonb_array_elements_text(plan -> 'available_weekdays'))
                    ::smallint),
     coalesce((plan ->> 'started_at')::date, current_date),
     coalesce(plan ->> 'goal', was.goal),
     coalesce(plan ->> 'equipment', was.equipment),
     coalesce(plan ->> 'injury_notes', was.injury_notes),
     coalesce(nullif(plan -> 'intake', 'null'::jsonb), was.intake,
              '{}'::jsonb));

  insert into lift.plan_slots
    (id, plan_id, user_id, day, sort_order, role, movement, is_main, sets,
     reps, sessions_at_same_top, last_top_kg, last_top_reps)
  select s ->> 'id',
         new_plan,
         caller,
         s ->> 'day',
         (s ->> 'sort_order')::smallint,
         s ->> 'role',
         s ->> 'movement',
         coalesce((s ->> 'is_main')::boolean, false),
         coalesce((s ->> 'sets')::smallint, 3),
         coalesce((s ->> 'reps')::smallint, 10),
         coalesce((s ->> 'sessions_at_same_top')::smallint, 0),
         (s ->> 'last_top_kg')::numeric,
         (s ->> 'last_top_reps')::smallint
    from jsonb_array_elements(coalesce(slots, '[]'::jsonb)) as s;
end;
$$;

comment on function lift.replace_plan(jsonb, jsonb) is
  'Supersedes the caller''s active plan and writes a new one with its slots and the saved workout behind each day, in one transaction. What the lifter told the coach carries forward when the new plan brings none. Security invoker: RLS applies.';

revoke all on function lift.replace_plan(jsonb, jsonb) from public, anon;
grant execute on function lift.replace_plan(jsonb, jsonb) to authenticated;
