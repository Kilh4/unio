-- Security hardening after the OWASP review (docs/SECURITY_AUDIT.md). Each block names the finding it closes.
-- Safe to run once on top of migrations 01–09. Every statement is idempotent or guarded.

-- ─────────────────────────────────────────────────────────────────────────────
-- F1 (High): the first student to open a course library became its owner and could delete
-- the whole library (cascade-deleting everyone's files), rename it, or kick other students.
-- Libraries now have no owner; only private spaces keep owner rights.
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function public.handle_new_space() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.space_members(space_id, user_id, role)
  values (new.id, new.created_by, case when new.is_library then 'student' else 'owner' end::public.member_role);
  return new;
end $$;
revoke execute on function public.handle_new_space() from anon, authenticated, public;

update public.space_members m set role = 'student'
  from public.spaces s where s.id = m.space_id and s.is_library and m.role = 'owner';

drop policy if exists "spaces: owner updates" on public.spaces;
drop policy if exists "spaces: owner deletes" on public.spaces;
create policy "spaces: owner updates" on public.spaces for update to authenticated
  using (created_by = (select auth.uid()) and not is_library)
  with check (created_by = (select auth.uid()) and not is_library);
create policy "spaces: owner deletes" on public.spaces for delete to authenticated
  using (created_by = (select auth.uid()) and not is_library);
-- Owners may rename a private space, never turn it into (or out of) a library or swap its join code / creator.
revoke update on public.spaces from anon, authenticated;
grant update (title, term) on public.spaces to authenticated;

-- In a library a member can only leave; in a private space moderators may remove members but never the owner.
drop policy if exists "members: leave or moderator removes" on public.space_members;
create policy "members: leave or moderator removes" on public.space_members for delete to authenticated using (
  user_id = (select auth.uid())
  or (role <> 'owner'
      and (select private.is_moderator(space_id))
      and not exists (select 1 from public.spaces s where s.id = space_id and s.is_library)));

create or replace function public.set_member_role(p_space uuid, p_user uuid, p_role public.member_role) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.space_members where space_id = p_space and user_id = (select auth.uid()) and role = 'owner') then
    raise exception 'only the owner can change roles';
  end if;
  if p_role = 'owner' then raise exception 'ownership transfer is not supported'; end if;
  if p_user = (select auth.uid()) then raise exception 'the owner cannot change their own role'; end if;
  update public.space_members set role = p_role where space_id = p_space and user_id = p_user;
end $$;
revoke execute on function public.set_member_role(uuid, uuid, public.member_role) from anon, public;
grant execute on function public.set_member_role(uuid, uuid, public.member_role) to authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- F2 (High): an uploader could un-hide their own item after 3 reports, reset the report count,
-- pin it, or move it into another space. Moderation columns now change only through moderators
-- (or the report trigger), and an item can never change space, uploader or file.
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function private.guard_resource_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  -- Triggers owned by postgres (report counter) and the service role skip the checks.
  if current_user not in ('authenticated', 'anon') then return new; end if;
  if new.space_id <> old.space_id or new.uploaded_by <> old.uploaded_by
     or new.storage_path is distinct from old.storage_path or new.created_at <> old.created_at
     or new.reports_count <> old.reports_count then
    raise exception 'this field cannot be changed' using errcode = '42501';
  end if;
  if (new.is_hidden <> old.is_hidden or new.is_pinned <> old.is_pinned)
     and not (select private.is_moderator(old.space_id)) then
    raise exception 'only moderators can pin or hide items' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists guard_resource_update on public.resources;
create trigger guard_resource_update before update on public.resources
  for each row execute function private.guard_resource_update();

-- ─────────────────────────────────────────────────────────────────────────────
-- F3 (High): any signed-in user could rewrite any lecturer's e-mail or phone (a phishing vector)
-- and fake the editor. Contact fields and the name now change only by the person who added the
-- lecturer; office and hours stay crowd-editable; every edit is stamped and kept in a private history.
-- ─────────────────────────────────────────────────────────────────────────────
create table if not exists private.lecturer_changes (
  id bigint generated always as identity primary key,
  lecturer_id uuid not null,
  changed_by uuid,
  changed_at timestamptz not null default now(),
  old_row jsonb not null
);
revoke all on private.lecturer_changes from public, anon, authenticated;

create or replace function private.guard_lecturer_update() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := (select auth.uid());
begin
  if v_uid is null then return new; end if;  -- service role / dashboard
  new.id := old.id;
  new.created_by := old.created_by;
  new.updated_by := v_uid;
  new.updated_at := now();
  if (new.name <> old.name or new.email is distinct from old.email or new.phone is distinct from old.phone)
     and old.created_by is distinct from v_uid then
    raise exception 'only the student who added this lecturer can change the name, e-mail or phone' using errcode = '42501';
  end if;
  insert into private.lecturer_changes(lecturer_id, changed_by, old_row) values (old.id, v_uid, to_jsonb(old));
  return new;
end $$;
revoke execute on function private.guard_lecturer_update() from public, anon, authenticated;
drop trigger if exists guard_lecturer_update on public.lecturers;
create trigger guard_lecturer_update before update on public.lecturers
  for each row execute function private.guard_lecturer_update();
revoke update on public.lecturers from anon, authenticated;
grant update (name, department, email, phone, office, office_hours, updated_by, updated_at) on public.lecturers to authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- F4 (High): "anonymous" community posts exposed author_id to every signed-in user, so a post
-- could be linked to its author. The author column is no longer readable; the app reads the
-- feed through community_feed(), which only says whether a post is mine.
-- ─────────────────────────────────────────────────────────────────────────────
revoke select, insert, update on public.posts from anon, authenticated;
grant select (id, course_code, body, created_at, university_id) on public.posts to authenticated;
grant insert (body, course_code, university_id) on public.posts to authenticated;

-- Same scoping and keyset paging the app used on the table: one university, optional course, 40 per page.
create or replace function public.community_feed(p_university text, p_course_code text default null,
                                                 p_before timestamptz default null, p_limit int default 40)
returns table (id uuid, course_code text, body text, created_at timestamptz, is_mine boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.course_code, p.body, p.created_at, p.author_id = (select auth.uid())
  from public.posts p
  where p.university_id = p_university
    and (not p.is_hidden or p.author_id = (select auth.uid()))
    and (p_course_code is null or p.course_code = p_course_code)
    and (p_before is null or p.created_at < p_before)
  order by p.created_at desc
  limit least(greatest(coalesce(p_limit, 40), 1), 100);
$$;
revoke execute on function public.community_feed(text, text, timestamptz, int) from public, anon;
grant execute on function public.community_feed(text, text, timestamptz, int) to authenticated;

-- ─────────────────────────────────────────────────────────────────────────────
-- F5 (Medium, OWASP API4 — unrestricted resource consumption): no limit on how fast one account
-- can post, list, add lecturers, upload or report. Per-user rolling limits, checked in the database.
-- ─────────────────────────────────────────────────────────────────────────────
create or replace function private.enforce_rate_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
-- TG_ARGV: 0 = user column, 1 = timestamp column, 2 = max rows, 3 = window (interval text)
declare v_uid uuid := (select auth.uid()); v_count int;
begin
  if v_uid is null then return new; end if;
  execute format('select count(*) from %I.%I where %I = $1 and %I > now() - $2::interval',
                 tg_table_schema, tg_table_name, tg_argv[0], tg_argv[1])
    into v_count using v_uid, tg_argv[3];
  if v_count >= tg_argv[2]::int then
    raise exception 'rate limit: try again later' using errcode = '54000', hint = tg_table_name;
  end if;
  return new;
end $$;
revoke execute on function private.enforce_rate_limit() from public, anon, authenticated;

drop trigger if exists rate_limit on public.posts;
create trigger rate_limit before insert on public.posts
  for each row execute function private.enforce_rate_limit('author_id', 'created_at', '10', '1 hour');
drop trigger if exists rate_limit on public.listings;
create trigger rate_limit before insert on public.listings
  for each row execute function private.enforce_rate_limit('seller_id', 'created_at', '10', '1 day');
drop trigger if exists rate_limit on public.lecturers;
create trigger rate_limit before insert on public.lecturers
  for each row execute function private.enforce_rate_limit('created_by', 'updated_at', '20', '1 day');
drop trigger if exists rate_limit on public.resources;
create trigger rate_limit before insert on public.resources
  for each row execute function private.enforce_rate_limit('uploaded_by', 'created_at', '30', '1 hour');
drop trigger if exists rate_limit on public.spaces;
create trigger rate_limit before insert on public.spaces
  for each row execute function private.enforce_rate_limit('created_by', 'created_at', '20', '1 day');
drop trigger if exists rate_limit on public.reports;
create trigger rate_limit before insert on public.reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');
drop trigger if exists rate_limit on public.post_reports;
create trigger rate_limit before insert on public.post_reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');
drop trigger if exists rate_limit on public.listing_reports;
create trigger rate_limit before insert on public.listing_reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');

-- ─────────────────────────────────────────────────────────────────────────────
-- F6 (Low, defence in depth): Supabase's default grants give anon full table privileges (even
-- TRUNCATE). RLS blocks them today, but one policy mistake would expose data. The app never
-- calls the REST API signed out, so anon gets nothing; signed-in users lose TRUNCATE/TRIGGER/REFERENCES.
-- ─────────────────────────────────────────────────────────────────────────────
revoke all on all tables in schema public from anon;
revoke truncate, trigger, references on all tables in schema public from authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke truncate, trigger, references on tables from authenticated;
