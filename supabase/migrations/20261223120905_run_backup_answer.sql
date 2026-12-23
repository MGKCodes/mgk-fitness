-- Backup turned off on one phone is off for the account (Run's ADR-0054).
--
-- Until now the answer was only on each phone. Turning backup off deleted the
-- copy here, and another phone with its own yes sent it all up again at its
-- next launch. The account's answer is now kept here, and rows are refused
-- while it is off.
--
-- **No row means allowed.** Every account today has none, so applying this
-- changes nothing for anybody until a phone running Run 2.0.0 writes one.
--
-- Not swept by `core.delete_account`, on purpose:
--   * Deleting the account removes the login, and the row goes with it (the
--     foreign key below).
--   * Deleting Run's data alone keeps the login and the answer. Removing an
--     "off" there would let another phone put back what was just deleted.
--
-- Reads and deletes are not touched: turning backup off has to be able to
-- delete, and a restore reads.

create table core.backup_answers (
  user_id uuid not null default auth.uid()
          references auth.users (id) on delete cascade,
  app     text not null check (app in ('lift', 'run')),
  is_on   boolean not null,
  -- When, by this server's clock. Phones compare it, and theirs disagree.
  set_at  timestamptz not null default now(),
  primary key (user_id, app)
);

comment on table core.backup_answers is
  'Whether an account wants its training backed up, one row per app. No row means yes was never withdrawn. Written by the app when the switch is used. Only Run writes and enforces it today.';

create function core.stamp_backup_answer()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.set_at := now();
  return new;
end;
$$;

create trigger backup_answers_stamp
  before insert or update on core.backup_answers
  for each row execute function core.stamp_backup_answer();

alter table core.backup_answers enable row level security;

create policy own_backup_answers_select on core.backup_answers
  for select to authenticated using ((select auth.uid()) = user_id);
create policy own_backup_answers_insert on core.backup_answers
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy own_backup_answers_update on core.backup_answers
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- `core` grants new tables full CRUD by default. No DELETE: with no row, off
-- would turn into allowed.
revoke all on core.backup_answers from anon, authenticated;
grant select, insert, update on core.backup_answers to authenticated;
grant all on core.backup_answers to service_role;


-- The one question the policies below ask, about the caller and nobody else.
create function core.backup_allowed(p_app text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.is_on from core.backup_answers a
      where a.user_id = (select auth.uid()) and a.app = p_app),
    true
  );
$$;

comment on function core.backup_allowed(text) is
  'False only while the signed-in account has turned this app''s backup off. Used by the backup_is_on policies.';

revoke all on function core.backup_allowed(text) from public, anon;
grant execute on function core.backup_allowed(text) to authenticated, service_role;


-- Restrictive, so each is an extra condition on the policies already there.
-- Called as `(select ...)` so it runs once for a statement and not once for a
-- row: a route is thousands of rows. The updates have `using (true)` so that
-- one is refused with an error and not passed over in silence.
do $$
declare
  t text;
begin
  foreach t in array array[
    'runs', 'run_points', 'run_splits',
    'plans', 'plan_weeks', 'plan_sessions', 'runner_profiles'
  ] loop
    execute format(
      'create policy backup_is_on_insert on run.%I as restrictive
         for insert to authenticated
         with check ((select core.backup_allowed(''run'')))', t);
    execute format(
      'create policy backup_is_on_update on run.%I as restrictive
         for update to authenticated using (true)
         with check ((select core.backup_allowed(''run'')))', t);
  end loop;

  -- The coach's memory is shared with Lift, whose rows are never refused.
  foreach t in array array['conversations', 'summaries'] loop
    execute format(
      'create policy backup_is_on_insert on coach.%I as restrictive
         for insert to authenticated
         with check (app <> ''run'' or (select core.backup_allowed(''run'')))', t);
    execute format(
      'create policy backup_is_on_update on coach.%I as restrictive
         for update to authenticated using (true)
         with check (app <> ''run'' or (select core.backup_allowed(''run'')))', t);
  end loop;
end;
$$;

-- A turn has no app of its own, only its conversation's, which is looked up
-- only while Run's backup is off. No update policy: `authenticated` cannot
-- update a turn at all.
create policy backup_is_on_insert on coach.turns as restrictive
  for insert to authenticated
  with check (
    case when (select core.backup_allowed('run')) then true
    else exists (
      select 1 from coach.conversations c
      where c.id = conversation_id and c.app <> 'run'
    ) end
  );

-- No `notify pgrst` here: the API picked the table up by itself when this was
-- applied to production on 2026-12-23 (checked), and the tooling refuses the
-- statement on this project.
