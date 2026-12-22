-- Coach usage records are gone after 31 days, whether or not their owner ever
-- comes back.
--
-- Both privacy policies say usage records are pruned after 31 days. Until
-- 20261222205522 the only thing that deleted them was `coach.record_usage`,
-- which clears the calling user's old rows after it writes a new one. So the
-- promise held for people who kept using the coach and for nobody else: a
-- person who stopped kept every row they had. Production held rows five months
-- old on 2026-12-22.
--
-- This asserts BEHAVIOUR against real rows first (old rows of somebody who makes
-- no further call are deleted, rows the spend cap still needs are not), and
-- then the two things that make the behaviour happen without anybody asking:
-- the job is scheduled, once, and nobody signed in can run it.
--
-- Everything runs inside the outer transaction and is rolled back, including
-- the second `cron.schedule` call near the end.
--
--     supabase test db

begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

-- ---------------------------------------------------------------------------
-- Two accounts. `quiet` used the coach and stopped: every assertion that
-- matters is about them. `active` still uses it, and is here to show that
-- somebody else's request does nothing for `quiet`.
-- ---------------------------------------------------------------------------

insert into auth.users (id, instance_id, aud, role, email)
values ('aaaaaaaa-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'quiet@example.com'),
       ('bbbbbbbb-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'active@example.com');

-- The surface says which row is which, so an assertion can name the row it is
-- about. Nothing reads a surface here except these tests.
insert into coach.usage (user_id, surface, created_at)
values
  -- Five months: the age of the oldest row found in production.
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'five_months', now() - interval '5 months'),
  -- Just past the line.
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'just_past',   now() - interval '31 days 1 hour'),
  -- Just inside it.
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'just_inside', now() - interval '30 days 23 hours'),
  -- The far edge of the monthly spend window (30 days, `limits.ts`). The cap
  -- still counts this row, so deleting it would be handing out allowance.
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'monthly_edge', now() - interval '29 days 23 hours'),
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'today',       now()),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'forty_days',  now() - interval '40 days');


-- 1, 2 ---------------------------------------------------------------------
-- The fault, stated as what the per-call prune does and does not reach. These
-- two pass with or without the scheduled job: they are why it is needed.
select coach.record_usage(
  'bbbbbbbb-0000-0000-0000-00000000000b', 'run_chat', 10, 10, 20, 0.001, false, 'ok');

select is(
  (select count(*)::int from coach.usage
    where user_id = 'bbbbbbbb-0000-0000-0000-00000000000b'
      and created_at < now() - interval '31 days'),
  0,
  'a call to the coach still clears the caller''s own old usage records'
);

select is(
  (select count(*)::int from coach.usage
    where user_id = 'aaaaaaaa-0000-0000-0000-00000000000a'
      and created_at < now() - interval '31 days'),
  2,
  'and clears nobody else''s: a person who has stopped keeps theirs until something else deletes them'
);


-- 3, 4 ---------------------------------------------------------------------
-- The clean-up takes no user and needs no request.
select has_function(
  'coach', 'prune_usage', array[]::text[],
  'coach.prune_usage() exists and takes no arguments: it is not about one user'
);

select lives_ok(
  $$select coach.prune_usage()$$,
  'the clean-up runs with nobody calling the coach'
);


-- 5 to 9 -------------------------------------------------------------------
select is(
  (select count(*)::int from coach.usage
    where user_id = 'aaaaaaaa-0000-0000-0000-00000000000a'
      and created_at < now() - interval '31 days'),
  0,
  'usage records older than 31 days are deleted for somebody who made no further call'
);

select is(
  (select coalesce(string_agg(surface, ', ' order by created_at), '') from coach.usage
    where user_id = 'aaaaaaaa-0000-0000-0000-00000000000a'),
  'just_inside, monthly_edge, today',
  'records newer than 31 days survive, the one at the edge of the monthly spend window among them'
);

select is(
  (select count(*)::int from coach.usage
    where user_id = 'bbbbbbbb-0000-0000-0000-00000000000b'),
  1,
  'somebody else''s current record is untouched'
);

-- What it hands back is a count. Nothing from a row leaves the function.
insert into coach.usage (user_id, surface, created_at)
values ('aaaaaaaa-0000-0000-0000-00000000000a', 'another_old_one', now() - interval '90 days');

select is(
  coach.prune_usage(), 1,
  'it returns how many records it deleted'
);

select is(
  coach.prune_usage(), 0,
  'and deletes nothing when nothing is old enough'
);


-- 10 to 12 -----------------------------------------------------------------
-- A SECURITY DEFINER function that deletes from the limiter's ledger is not
-- something a client gets to call, even though this one could only ever remove
-- rows the caps have stopped counting.
select ok(
  not has_function_privilege('anon', 'coach.prune_usage()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'coach.prune_usage()', 'EXECUTE'),
  'coach.prune_usage is not callable by anon or authenticated'
);

select ok(
  has_function_privilege('service_role', 'coach.prune_usage()', 'EXECUTE'),
  'service_role may run it'
);

select is(
  (select p.prosecdef and p.proconfig @> array['search_path=""']
     from pg_proc p
    where p.oid = 'coach.prune_usage()'::regprocedure),
  true,
  'it is SECURITY DEFINER with an empty search_path, like coach.record_usage'
);


-- 13 to 17 -----------------------------------------------------------------
-- The schedule. Without it the function above is one more thing that works
-- when somebody remembers to call it, which is the fault this file is about.
select is(
  (select count(*)::int from cron.job where jobname = 'coach-prune-usage' and active),
  1,
  'one active pg_cron job is scheduled for the clean-up'
);

select matches(
  (select schedule from cron.job where jobname = 'coach-prune-usage'),
  '^[0-9]+ [0-9]+ \* \* \*$',
  'it runs once a day, every day'
);

select is(
  (select command from cron.job where jobname = 'coach-prune-usage'),
  'select coach.prune_usage()',
  'and what it runs is coach.prune_usage()'
);

select is(
  (select database from cron.job where jobname = 'coach-prune-usage'),
  current_database()::text,
  'in this database'
);

select ok(
  has_function_privilege(
    (select username from cron.job where jobname = 'coach-prune-usage')::name,
    'coach.prune_usage()', 'EXECUTE'),
  'the role the job runs as may execute the function'
);


-- 18 -----------------------------------------------------------------------
-- The migration has to be safe to run twice. It relies on `cron.schedule`
-- replacing a job of the same name instead of adding a second one, so that is
-- checked here against the pg_cron actually installed.
select cron.schedule('coach-prune-usage', '17 3 * * *', 'select coach.prune_usage()');

select is(
  (select count(*)::int from cron.job where jobname = 'coach-prune-usage'),
  1,
  'scheduling it again replaces the job: there is still exactly one'
);


-- 19 -----------------------------------------------------------------------
-- pg_cron arrived with this job, and with it a `cron` schema. A client that
-- could reach it could read what is scheduled or schedule something of its own.
select ok(
  not has_schema_privilege('anon', 'cron', 'USAGE')
  and not has_schema_privilege('authenticated', 'cron', 'USAGE'),
  'anon and authenticated cannot reach the cron schema'
);


select * from finish();
rollback;
