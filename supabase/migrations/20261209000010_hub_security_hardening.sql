-- Security hardening after the OWASP review; findings F1–F6 are described in docs/SECURITY_AUDIT.md.
-- Runs on top of migrations 01–08 (09 is independent). Every statement is idempotent.
-- Applied live 2026-12-09 in this drop-free form (ALTER POLICY / CREATE OR REPLACE TRIGGER): the Supabase
-- connector cancels migrations containing DROP statements before the user can confirm them.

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
alter policy "spaces: owner updates" on public.spaces to authenticated
  using (created_by = (select auth.uid()) and not is_library)
  with check (created_by = (select auth.uid()) and not is_library);
alter policy "spaces: owner deletes" on public.spaces to authenticated
  using (created_by = (select auth.uid()) and not is_library);
revoke update on public.spaces from anon, authenticated;
grant update (title, term) on public.spaces to authenticated;
alter policy "members: leave or moderator removes" on public.space_members to authenticated using (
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
create or replace trigger guard_resource_update before update on public.resources
  for each row execute function private.guard_resource_update();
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
create or replace trigger guard_lecturer_update before update on public.lecturers
  for each row execute function private.guard_lecturer_update();
revoke update on public.lecturers from anon, authenticated;
grant update (name, department, email, phone, office, office_hours, updated_by, updated_at) on public.lecturers to authenticated;
revoke select, insert, update on public.posts from anon, authenticated;
grant select (id, course_code, body, created_at, university_id) on public.posts to authenticated;
grant insert (body, course_code, university_id) on public.posts to authenticated;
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
create or replace function private.enforce_rate_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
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
create or replace trigger rate_limit before insert on public.posts
  for each row execute function private.enforce_rate_limit('author_id', 'created_at', '10', '1 hour');
create or replace trigger rate_limit before insert on public.listings
  for each row execute function private.enforce_rate_limit('seller_id', 'created_at', '10', '1 day');
create or replace trigger rate_limit before insert on public.lecturers
  for each row execute function private.enforce_rate_limit('created_by', 'updated_at', '20', '1 day');
create or replace trigger rate_limit before insert on public.resources
  for each row execute function private.enforce_rate_limit('uploaded_by', 'created_at', '30', '1 hour');
create or replace trigger rate_limit before insert on public.spaces
  for each row execute function private.enforce_rate_limit('created_by', 'created_at', '20', '1 day');
create or replace trigger rate_limit before insert on public.reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');
create or replace trigger rate_limit before insert on public.post_reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');
create or replace trigger rate_limit before insert on public.listing_reports
  for each row execute function private.enforce_rate_limit('reporter_id', 'created_at', '30', '1 hour');
revoke all on all tables in schema public from anon;
revoke truncate, trigger, references on all tables in schema public from authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke truncate, trigger, references on tables from authenticated;
