-- Coach usage records are cleared after 31 days on a schedule, for everybody.
--
-- ## The fault
--
-- Both privacy policies say usage records are pruned after 31 days. The only
-- thing that deleted them was the last statement of `coach.record_usage`
-- (20260806130000), which removes the CALLING user's rows past 31 days after it
-- writes a new one. So the promise held for people who kept using the coach and
-- for nobody else: somebody who stopped kept every row they had, for ever.
-- Production held rows five months old on 2026-12-22. Recorded in Run's
-- `docs/after-1.0.0.md` (Data, deletion and retention) and as F2 in the Run
-- 2.0.0 plan.
--
-- ## The fix
--
-- `coach.prune_usage()` deletes every usage row older than 31 days, whoever it
-- belongs to, and a pg_cron job calls it once a day. No request is needed.
--
-- `coach.record_usage` is NOT changed, and still prunes the caller's rows as it
-- writes. That keeps a busy user's ledger short between the daily runs, and it
-- means this migration changes nothing about a function that two apps in the
-- stores call on every coach request.
--
-- ## The interval lives in two places now
--
-- 31 days here and 31 days in `coach.record_usage`. Both must outlive the
-- longest spend window, which is 30 days (`lookbackSeconds` in the coach
-- function's `limits.ts`; Run's ADR-0015). A row deleted before that window
-- closes is spend the cap can no longer see. Adding a longer window means
-- moving BOTH intervals first. `supabase/tests/coach_usage_retention.sql` holds
-- this one to "a row at the edge of the monthly window survives".
--
-- ## What it does not do
--
-- It writes nothing anywhere but the delete, and it raises no notice: nothing
-- from a usage row is logged. It returns a count of the rows it deleted, which
-- is the only thing to leave it. pg_cron records each run in
-- `cron.job_run_details` (the command text, a status, start and end times),
-- and none of that comes from a row either.
--
-- ## pg_cron
--
-- First use of it in this project. Supabase's install page
-- (https://supabase.com/docs/guides/cron/install, read 2026-12-22) gives the
-- SQL as:
--
--     create extension pg_cron with schema pg_catalog;
--     grant usage on schema cron to postgres;
--     grant all privileges on all tables in schema cron to postgres;
--
-- The first line is used here. **The two grants are left out on purpose.** The
-- platform already gives `postgres` the `cron` schema when the extension is
-- created (its own after-create script, and the `issue_pg_cron_access` event
-- trigger named in the baseline), which is why the dashboard's switch needs no
-- grants either. Run by `postgres`, the documented grants add a second copy of
-- each privilege that `postgres` has granted to itself, and the platform's
-- script then fails on its `revoke all on table cron.job from postgres` the
-- next time anything runs `create extension if not exists pg_cron`:
--
--     ERROR:  dependent privileges exist
--
-- Seen on the local stack (Postgres 17.12.0.006, pg_cron 1.6.4) on 2026-12-22,
-- by running this file twice with the grants in. Without them it runs twice
-- cleanly. So do not add them back, here or in a later migration.
--
-- The extension ships with the hosted platform and with the local stack's
-- Postgres image, so `supabase db reset` replays this with nothing switched on
-- by hand.
--
-- The job runs as the role that scheduled it. Migrations are applied as
-- `postgres`, which owns the function, so the job needs no grant of its own.
-- The schedule is in UTC.
--
-- ## Safe to run twice
--
-- `create extension if not exists`, `create or replace function`, a revoke and
-- a grant that are no-ops the second time, and `cron.schedule` with a job name,
-- which replaces a job of the same name instead of adding another
-- (https://supabase.com/docs/guides/cron/quickstart). The test file checks that
-- last one against the pg_cron actually installed.
--
-- ## Rollout
--
-- Additive. No app and no Edge Function calls `coach.prune_usage`, so nothing
-- has to be deployed with it or after it. The first run on the hosted project
-- deletes the backlog in one statement. Per `migration-history-drift`: once
-- applied, rename this file to the version the project stamped.
--
-- To take it out again:
--
--     select cron.unschedule('coach-prune-usage');
--     drop function coach.prune_usage();
--
-- and leave pg_cron installed unless nothing else has come to use it.

create extension if not exists pg_cron with schema pg_catalog;

create or replace function coach.prune_usage()
returns integer
language sql
security definer
set search_path to ''
as $$
  with gone as (
    delete from coach.usage
     where created_at < now() - interval '31 days'
    returning 1
  )
  select count(*)::integer from gone;
$$;

comment on function coach.prune_usage() is
  'Deletes every coach usage record older than 31 days, for all users, and returns how many. Called once a day by the pg_cron job coach-prune-usage. service_role and the job''s role only.';

revoke all on function coach.prune_usage() from public, anon, authenticated;
grant execute on function coach.prune_usage() to service_role;

-- 03:17 UTC, every day. The minute is off the hour on purpose: anything else
-- that is ever scheduled here will be tempted by 03:00.
select cron.schedule(
  'coach-prune-usage',
  '17 3 * * *',
  'select coach.prune_usage()'
);
