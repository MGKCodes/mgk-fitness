-- Backup turned off is off for the account: `core.backup_answers`, and the
-- policies that refuse Run's backup rows while it says so (Run's ADR-0054).
--
-- Every write below is made as the signed-in account and not as the owner:
-- the owner is not held to row-level security, so the test would pass with no
-- policy at all.
--
-- Everything runs inside the outer transaction and is rolled back.
--
--     supabase test db

begin;
create extension if not exists pgtap with schema extensions;

select plan(34);

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
end;
$$;

-- What one phone sends: a run with its route and splits, a plan with a week
-- and a session, the profile, and what the coach remembers.
create or replace function pg_temp.back_up(p_user uuid, p_name text) returns void
language plpgsql as $$
begin
  insert into run.runs (id, user_id, started_at, duration_s, distance_m, source, type)
  values (p_name, p_user, now(), 1800, 5000, 'gps', 'outdoor');
  insert into run.run_points (run_id, user_id, seq, lat, lng, accuracy_m, recorded_at)
  select p_name, p_user, n, 51.5, -0.1, 5, now() from generate_series(0, 9) n;
  insert into run.run_splits (run_id, user_id, seq, distance_m, duration_s)
  values (p_name, p_user, 0, 1000, 360);
  insert into run.plans (id, user_id, start_date, weeks, current_weekly_m,
                         longest_recent_m, days_per_week, available_weekdays)
  values (p_name, p_user, current_date, 1, 20000, 8000, 3, '{1,3,6}');
  insert into run.plan_weeks (id, plan_id, user_id, week_number, phase, target_volume_m, long_run_m)
  values (p_name || '-w1', p_name, p_user, 1, 'base', 20000, 8000);
  insert into run.plan_sessions (id, plan_id, user_id, week_number, weekday, scheduled_date, kind)
  values (p_name || '-w1-d1', p_name, p_user, 1, 1, current_date, 'easy');
  insert into run.runner_profiles (user_id, current_weekly_m) values (p_user, 20000);
  insert into coach.conversations (id, user_id, app) values (p_name, p_user, 'run');
  insert into coach.turns (id, conversation_id, user_id, seq, role, body)
  values (p_name || '-t0', p_name, p_user, 0, 'user', 'knee is sore');
  insert into coach.summaries (user_id, app, summary) values (p_user, 'run', 'Runs on Tuesdays.');
end;
$$;

insert into auth.users (id, instance_id, aud, role, email) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'off@example.com'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'bystander@example.com');


-- ---------------------------------------------------------------------------
-- The catalog
-- ---------------------------------------------------------------------------

select set_eq(
  $$select schemaname || '.' || tablename || ' ' || cmd from pg_policies
     where permissive = 'RESTRICTIVE'$$,
  $$select t || ' ' || c
      from unnest(array['run.runs', 'run.run_points', 'run.run_splits',
                        'run.plans', 'run.plan_weeks', 'run.plan_sessions',
                        'run.runner_profiles', 'coach.conversations',
                        'coach.summaries']) t,
           unnest(array['INSERT', 'UPDATE']) c
     union all select 'coach.turns INSERT'$$,
  'the backup tables refuse inserts and updates, and nothing else has such a policy'
);

select is(
  (select count(*)::int from pg_policies
    where permissive = 'RESTRICTIVE'
      and with_check not ilike '%( SELECT core.backup_allowed(''run''::text)%'),
  0,
  'each asks through a subselect, so once for a statement and not for each row'
);

select is(
  (select array_agg(t.relname::text order by t.relname) from pg_class t
     join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'run' and t.relkind = 'r'
      and not exists (select 1 from pg_policies p
                       where p.schemaname = 'run' and p.tablename = t.relname
                         and p.permissive = 'RESTRICTIVE')),
  null,
  'no table in run is left out: a new one has to be decided on'
);

select ok(
  has_table_privilege('authenticated', 'core.backup_answers', 'INSERT')
  and has_table_privilege('authenticated', 'core.backup_answers', 'UPDATE')
  and not has_table_privilege('authenticated', 'core.backup_answers', 'DELETE')
  and not has_table_privilege('anon', 'core.backup_answers', 'SELECT'),
  'an account can give and change its answer, and cannot take the row away'
);

select ok(
  has_function_privilege('authenticated', 'core.backup_allowed(text)', 'EXECUTE')
  and not has_function_privilege('anon', 'core.backup_allowed(text)', 'EXECUTE'),
  'only a signed-in account can ask'
);


-- ---------------------------------------------------------------------------
-- No row: everything as it was
-- ---------------------------------------------------------------------------

set local role authenticated;
select pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');

select ok(core.backup_allowed('run'), 'no row means allowed');
select lives_ok(
  $$select pg_temp.back_up('aaaaaaaa-0000-0000-0000-00000000000a', 'a')$$,
  'and an app that knows nothing of this backs up as before'
);
select lives_ok(
  $$insert into run.runs (id, user_id, started_at, duration_s, distance_m, source, type)
    values ('a', 'aaaaaaaa-0000-0000-0000-00000000000a', now(), 1800, 5100, 'gps', 'outdoor')
    on conflict (id) do update set distance_m = excluded.distance_m$$,
  'an upsert over a row it sent before too'
);

select pg_temp.act_as('bbbbbbbb-0000-0000-0000-00000000000b');
select pg_temp.back_up('bbbbbbbb-0000-0000-0000-00000000000b', 'b');


-- ---------------------------------------------------------------------------
-- Off
-- ---------------------------------------------------------------------------

select pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
insert into core.backup_answers (user_id, app, is_on, set_at)
values ('aaaaaaaa-0000-0000-0000-00000000000a', 'run', false, '2099-01-01');

select ok(not core.backup_allowed('run'), 'off is off');
select ok(core.backup_allowed('lift'), 'for Run alone');
select is(
  (select set_at from core.backup_answers), now(),
  'when it was said is by the server''s clock, whatever the phone sent'
);
select throws_ok(
  $$insert into core.backup_answers (user_id, app, is_on)
    values ('bbbbbbbb-0000-0000-0000-00000000000b', 'run', false)$$,
  '42501', null, 'nobody can answer for another account'
);

select throws_ok($$insert into run.runs (id, user_id, started_at, duration_s, distance_m, source, type)
  values ('a2', 'aaaaaaaa-0000-0000-0000-00000000000a', now(), 1, 1, 'gps', 'outdoor')$$,
  '42501', null, 'a run is refused');
select throws_ok($$insert into run.runs (id, user_id, started_at, duration_s, distance_m, source, type)
  values ('a', 'aaaaaaaa-0000-0000-0000-00000000000a', now(), 1, 1, 'gps', 'outdoor')
  on conflict (id) do nothing$$,
  '42501', null, 'one that would have been ignored is refused too');
select throws_ok($$insert into run.run_points (run_id, user_id, seq, lat, lng, accuracy_m, recorded_at)
  values ('a', 'aaaaaaaa-0000-0000-0000-00000000000a', 10, 51, 0, 5, now())$$,
  '42501', null, 'so is a route');
select throws_ok($$insert into run.run_splits (run_id, user_id, seq, distance_m, duration_s)
  values ('a', 'aaaaaaaa-0000-0000-0000-00000000000a', 1, 1000, 360)$$,
  '42501', null, 'a split');
select throws_ok($$insert into run.plan_weeks (id, plan_id, user_id, week_number, phase, target_volume_m, long_run_m)
  values ('a-w2', 'a', 'aaaaaaaa-0000-0000-0000-00000000000a', 2, 'base', 1, 1)$$,
  '42501', null, 'a week');
select throws_ok($$insert into run.plan_sessions (id, plan_id, user_id, week_number, weekday, scheduled_date, kind)
  values ('a-w1-d2', 'a', 'aaaaaaaa-0000-0000-0000-00000000000a', 1, 2, current_date, 'easy')$$,
  '42501', null, 'a session');
select throws_ok($$insert into coach.turns (id, conversation_id, user_id, seq, role, body)
  values ('a-t1', 'a', 'aaaaaaaa-0000-0000-0000-00000000000a', 1, 'user', 'x')$$,
  '42501', null, 'and a turn with the coach');

select throws_ok($$update run.plans set status = 'superseded' where id = 'a'$$,
  '42501', null, 'an update is refused, and not passed over');
select throws_ok($$update run.plan_sessions set status = 'completed' where id = 'a-w1-d1'$$,
  '42501', null, 'a mark too');
select throws_ok($$update run.runner_profiles set injury_notes = 'x'$$,
  '42501', null, 'the profile');
select throws_ok($$update coach.conversations set last_turn_at = now() where app = 'run'$$,
  '42501', null, 'a conversation');
select throws_ok($$update coach.summaries set summary = 'x' where app = 'run'$$,
  '42501', null, 'and what the coach remembers');

-- Lift's memory, in the same tables.
select lives_ok($$
  with c as (
    insert into coach.conversations (id, user_id, app)
    values ('a-lift', 'aaaaaaaa-0000-0000-0000-00000000000a', 'lift') returning 1
  ) select * from c$$, 'Lift starts a conversation');
select lives_ok($$insert into coach.turns (id, conversation_id, user_id, seq, role, body)
  values ('a-lift-1', 'a-lift', 'aaaaaaaa-0000-0000-0000-00000000000a', 1, 'user', 'x')$$,
  'says something in it');
select lives_ok($$insert into coach.summaries (user_id, app, summary)
  values ('aaaaaaaa-0000-0000-0000-00000000000a', 'lift', 'Trains four days.')
  on conflict (user_id, app) do update set summary = excluded.summary$$,
  'and remembers it');

-- What is there can be read, and taken away.
select is((select count(*)::int from run.run_points), 10, 'a restore still reads');
delete from run.runs;
delete from run.plans;
delete from run.runner_profiles;
delete from coach.conversations where app = 'run';
delete from coach.summaries where app = 'run';
select is(
  (select (select count(*) from run.runs) + (select count(*) from run.run_points)
        + (select count(*) from run.plans) + (select count(*) from run.plan_sessions)
        + (select count(*) from run.runner_profiles)
        + (select count(*) from coach.turns where conversation_id = 'a'))::int,
  0, 'turning it off can delete what was stored');

-- Another account.
select pg_temp.act_as('bbbbbbbb-0000-0000-0000-00000000000b');
select is((select count(*)::int from core.backup_answers), 0, 'one account cannot see another''s answer');
select lives_ok($$update run.runs set distance_m = 6000$$, 'nor is it held to it');

-- On again.
select pg_temp.act_as('aaaaaaaa-0000-0000-0000-00000000000a');
insert into core.backup_answers (user_id, app, is_on)
values ('aaaaaaaa-0000-0000-0000-00000000000a', 'run', true)
on conflict (user_id, app) do update set is_on = excluded.is_on;
select lives_ok($$select pg_temp.back_up('aaaaaaaa-0000-0000-0000-00000000000a', 'a')$$,
  'turned on again, all of it goes up');


-- ---------------------------------------------------------------------------
-- Leaving
-- ---------------------------------------------------------------------------

reset role;
update core.backup_answers set is_on = false;
select core.delete_account('aaaaaaaa-0000-0000-0000-00000000000a', 'run');
select isnt_empty(
  $$select 1 from core.backup_answers where not is_on$$,
  'deleting Run''s data alone keeps an off, so another phone cannot put it back'
);
delete from auth.users where id = 'aaaaaaaa-0000-0000-0000-00000000000a';
select is_empty(
  $$select 1 from core.backup_answers$$,
  'and the answer goes with the account'
);

select * from finish();
rollback;
