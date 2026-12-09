-- Administration, lecturer portal and the upload review committee.
--
-- Roles (table public.staff):
--   admin     full control panel: statistics, moderation, staff, settings, announcements, review.
--   reviewer  member of the review committee: reviews uploaded past exams and study material.
--   lecturer  lecturer portal: own profile, own ratings, official material in course libraries.
--
-- Upload review flow (column public.resources.review_status):
--   pending       just uploaded by a student; waiting for the automatic check.
--   needs_review  the automatic check was not sure; waiting for a committee member.
--   approved      visible to every member of the course library.
--   rejected      visible only to the uploader (with the reason) and to staff.
-- Staff uploads (admin, lecturer) are approved on insert and marked official.
-- Every decision is written to public.review_events and queues an email in public.email_outbox.
--
-- Staff belong to one university (migration 08): admins and reviewers only see and act on that university's
-- libraries, lecturers, posts and listings. Requires migration 10 (security hardening) to be applied first.

-- ---------------------------------------------------------------- staff

create type public.staff_role as enum ('admin', 'reviewer', 'lecturer');

create table public.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role public.staff_role not null,
  full_name text not null default '' check (char_length(full_name) <= 120),
  lecturer_id uuid references public.lecturers(id) on delete set null,
  university_id text not null default 'alasala' references public.universities(id),
  added_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index staff_university_idx on public.staff(university_id);
create index staff_lecturer_idx on public.staff(lecturer_id);
create index staff_added_by_idx on public.staff(added_by);

-- People are invited by email before they have an account; the invite is claimed on first sign-in.
create table public.staff_invites (
  email text primary key check (email = lower(email) and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  role public.staff_role not null,
  full_name text not null default '' check (char_length(full_name) <= 120),
  lecturer_id uuid references public.lecturers(id) on delete set null,
  university_id text not null default 'alasala' references public.universities(id),
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index staff_invites_lecturer_idx on public.staff_invites(lecturer_id);
create index staff_invites_university_idx on public.staff_invites(university_id);
create index staff_invites_invited_by_idx on public.staff_invites(invited_by);

create function private.staff_role() returns public.staff_role
language sql stable security definer set search_path = '' as $$
  select s.role from public.staff s where s.user_id = (select auth.uid());
$$;

create function private.staff_university() returns text
language sql stable security definer set search_path = '' as $$
  select s.university_id from public.staff s where s.user_id = (select auth.uid());
$$;

create function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.staff s where s.user_id = (select auth.uid()) and s.role = 'admin');
$$;

create function private.is_reviewer() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.staff s where s.user_id = (select auth.uid()) and s.role in ('admin', 'reviewer'));
$$;

-- True for trusted server code: the service role (edge functions) and direct database sessions (migrations,
-- SQL editor). API requests always carry JWT claims, so a signed-in user never passes this check.
create function private.is_trusted_caller() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role', '') in ('', 'service_role');
$$;

revoke execute on function private.staff_role() from public, anon;
revoke execute on function private.is_admin() from public, anon;
revoke execute on function private.staff_university() from public, anon;
grant execute on function private.staff_university() to authenticated;
revoke execute on function private.is_reviewer() from public, anon;
revoke execute on function private.is_trusted_caller() from public, anon;
grant execute on function private.staff_role() to authenticated;
grant execute on function private.is_admin() to authenticated;
grant execute on function private.is_reviewer() to authenticated;
grant execute on function private.is_trusted_caller() to authenticated;

-- ---------------------------------------------------------------- settings, audit, email

create table public.app_settings (
  key text primary key,
  value jsonb not null,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
create index app_settings_updated_by_idx on public.app_settings(updated_by);

insert into public.app_settings(key, value) values
  ('auto_check_enabled', 'true'),
  ('auto_approve_min_confidence', '0.85'),
  ('auto_reject_min_confidence', '0.9'),
  ('notify_uploader', 'true'),
  ('notify_reviewers', 'true');

create function private.setting(p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select value from public.app_settings where key = p_key;
$$;
revoke execute on function private.setting(text) from public, anon, authenticated;

create table public.audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_type text not null,
  target_id text,
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index audit_log_created_idx on public.audit_log(created_at desc);
create index audit_log_actor_idx on public.audit_log(actor_id);

create function private.audit(p_action text, p_target_type text, p_target_id text, p_details jsonb default '{}')
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_log(actor_id, action, target_type, target_id, details)
  values ((select auth.uid()), p_action, p_target_type, p_target_id, coalesce(p_details, '{}'));
$$;
revoke execute on function private.audit(text, text, text, jsonb) from public, anon, authenticated;

create type public.email_status as enum ('queued', 'sent', 'failed');

-- Emails are rendered and sent by the edge function `review-worker` from a template name and data.
create table public.email_outbox (
  id bigint generated always as identity primary key,
  to_email text not null,
  template text not null check (template in ('upload_approved', 'upload_rejected', 'review_needed', 'staff_invited')),
  data jsonb not null default '{}',
  status public.email_status not null default 'queued',
  attempts int not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index email_outbox_queue_idx on public.email_outbox(created_at) where status = 'queued';

create function private.queue_email(p_to text, p_template text, p_data jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.email_outbox(to_email, template, data)
  select lower(p_to), p_template, coalesce(p_data, '{}')
  where p_to is not null and p_to like '%@%';
$$;
revoke execute on function private.queue_email(text, text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------- review columns on resources

create type public.review_status as enum ('pending', 'needs_review', 'approved', 'rejected');

alter table public.resources
  add column review_status public.review_status not null default 'approved',
  add column is_official boolean not null default false,
  add column check_verdict text check (check_verdict in ('accept', 'reject', 'unsure')),
  add column check_confidence numeric(3,2) check (check_confidence between 0 and 1),
  add column check_reason text check (char_length(check_reason) <= 1000),
  add column checked_at timestamptz,
  add column reviewed_by uuid references auth.users(id) on delete set null,
  add column reviewed_at timestamptz,
  add column review_note text check (char_length(review_note) <= 500);
-- Rows that existed before the committee stay approved; everything new starts as pending.
alter table public.resources alter column review_status set default 'pending';
create index resources_review_queue_idx on public.resources(created_at) where review_status in ('pending', 'needs_review');
create index resources_reviewed_by_idx on public.resources(reviewed_by);

create table public.review_events (
  id bigint generated always as identity primary key,
  resource_id uuid not null references public.resources(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null, -- null = automatic check
  action text not null check (action in ('auto_checked', 'approved', 'rejected', 'reopened')),
  note text not null default '',
  created_at timestamptz not null default now()
);
create index review_events_resource_idx on public.review_events(resource_id, created_at desc);
create index review_events_actor_idx on public.review_events(actor_id);

-- New uploads: staff material is official and approved; everything else waits for review.
create function private.prepare_new_resource() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_role public.staff_role := private.staff_role();
begin
  if private.is_trusted_caller() and (select auth.uid()) is null then
    return new; -- seeding and server code decide for themselves
  end if;
  new.check_verdict := null; new.check_confidence := null; new.check_reason := null; new.checked_at := null;
  new.reviewed_by := null; new.reviewed_at := null; new.review_note := null;
  if v_role in ('admin', 'lecturer') then
    new.review_status := 'approved';
    new.is_official := true;
  else
    new.review_status := 'pending';
    new.is_official := false;
  end if;
  return new;
end $$;
create trigger before_resource_insert before insert on public.resources
  for each row execute function private.prepare_new_resource();

-- Uploaders and library moderators may still edit and pin, but only the review RPCs change review columns.
-- Changing the file, link or title of a reviewed student upload sends it back to review.
create function private.guard_resource_review() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- unio.review_write is set (transaction-local) only by the review functions in this file.
  if private.is_trusted_caller() or current_setting('unio.review_write', true) = 'on' then return new; end if;
  new.review_status := old.review_status; new.is_official := old.is_official;
  new.check_verdict := old.check_verdict; new.check_confidence := old.check_confidence;
  new.check_reason := old.check_reason; new.checked_at := old.checked_at;
  new.reviewed_by := old.reviewed_by; new.reviewed_at := old.reviewed_at; new.review_note := old.review_note;
  if not old.is_official and (new.url is distinct from old.url or new.storage_path is distinct from old.storage_path
      or new.title is distinct from old.title or new.description is distinct from old.description) then
    new.review_status := 'pending';
  end if;
  return new;
end $$;
create trigger before_resource_update before update on public.resources
  for each row execute function private.guard_resource_review();

revoke execute on function private.prepare_new_resource() from public, anon, authenticated;
revoke execute on function private.guard_resource_review() from public, anon, authenticated;

-- Students see approved items, their own uploads and (as library moderators) everything in their library.
drop policy "resources: members read" on public.resources;
create policy "resources: members read" on public.resources for select to authenticated using (
  ((select private.is_reviewer())
   and exists (select 1 from public.spaces s where s.id = space_id and s.university_id = (select private.staff_university())))
  or uploaded_by = (select auth.uid())
  or ((select private.is_member(space_id))
      and ((select private.is_moderator(space_id)) or (review_status = 'approved' and not is_hidden))));

-- The committee opens files from any library.
create policy "hub: reviewers read" on storage.objects for select to authenticated using (
  bucket_id = 'hub' and (select private.is_reviewer())
  and exists (select 1 from public.spaces s where s.id::text = (storage.foldername(name))[1]
              and s.university_id = (select private.staff_university())));

-- ---------------------------------------------------------------- announcements

create type public.announcement_audience as enum ('everyone', 'students', 'lecturers');

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  body text not null check (char_length(trim(body)) between 1 and 4000),
  audience public.announcement_audience not null default 'everyone',
  course_code text check (course_code is null or course_code ~ '^[A-Z]{2,5}[0-9]{3}$'),
  is_pinned boolean not null default false,
  university_id text not null default 'alasala' references public.universities(id),
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz
);
create index announcements_university_idx on public.announcements(university_id, created_at desc);
create index announcements_created_idx on public.announcements(created_at desc);
create index announcements_created_by_idx on public.announcements(created_by);

-- ---------------------------------------------------------------- RLS for the new tables

alter table public.staff enable row level security;
alter table public.staff_invites enable row level security;
alter table public.app_settings enable row level security;
alter table public.audit_log enable row level security;
alter table public.email_outbox enable row level security;
alter table public.review_events enable row level security;
alter table public.announcements enable row level security;

create policy "staff: self or admin read" on public.staff for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "staff invites: admin read" on public.staff_invites for select to authenticated
  using ((select private.is_admin()));
create policy "settings: staff read" on public.app_settings for select to authenticated
  using ((select private.staff_role()) is not null);
create policy "audit: admin read" on public.audit_log for select to authenticated
  using ((select private.is_admin()));
create policy "emails: admin read" on public.email_outbox for select to authenticated
  using ((select private.is_admin()));
create policy "review events: reviewers or uploader read" on public.review_events for select to authenticated
  using ((select private.is_reviewer())
         or exists (select 1 from public.resources r where r.id = resource_id and r.uploaded_by = (select auth.uid())));

create policy "announcements: read current" on public.announcements for select to authenticated
  using (expires_at is null or expires_at > now() or created_by = (select auth.uid()) or (select private.is_admin()));
create policy "announcements: admin or lecturer posts" on public.announcements for insert to authenticated
  with check (created_by = (select auth.uid())
              and university_id = (select private.staff_university())
              and ((select private.is_admin())
                   or ((select private.staff_role()) = 'lecturer' and course_code is not null and audience = 'students')));
create policy "announcements: author or admin edits" on public.announcements for update to authenticated
  using (created_by = (select auth.uid()) or (select private.is_admin()))
  with check (created_by = (select auth.uid()) or (select private.is_admin()));
create policy "announcements: author or admin deletes" on public.announcements for delete to authenticated
  using (created_by = (select auth.uid()) or (select private.is_admin()));

-- ---------------------------------------------------------------- RPCs: identity

-- Returns the caller's staff record, claiming a pending invite for their email first.
create function public.whoami() returns table (
  role public.staff_role, full_name text, lecturer_id uuid, email text, university_id text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := (select auth.uid());
  v_email text := lower((select auth.jwt()) ->> 'email');
  v_invite public.staff_invites;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if not exists (select 1 from public.staff where user_id = v_uid) and v_email is not null then
    select * into v_invite from public.staff_invites where staff_invites.email = v_email;
    if found then
      insert into public.staff(user_id, role, full_name, lecturer_id, university_id, added_by)
      values (v_uid, v_invite.role, v_invite.full_name, v_invite.lecturer_id, v_invite.university_id, v_invite.invited_by);
      delete from public.staff_invites where staff_invites.email = v_email;
      perform private.audit('staff.joined', 'staff', v_uid::text, jsonb_build_object('role', v_invite.role));
    end if;
  end if;
  return query select s.role, s.full_name, s.lecturer_id, v_email, s.university_id
    from public.staff s where s.user_id = v_uid;
end $$;

-- ---------------------------------------------------------------- RPCs: review committee

-- Review queue with uploader email and library info, oldest first.
create function public.review_queue(p_status public.review_status default null, p_limit int default 100)
returns table (
  id uuid, space_id uuid, course_code text, library_title text, kind public.resource_kind, title text,
  description text, url text, storage_path text, mime_type text, size_bytes bigint,
  uploader_email text, review_status public.review_status, check_verdict text, check_confidence numeric,
  check_reason text, review_note text, reviewed_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not private.is_reviewer() then raise exception 'reviewers only'; end if;
  return query
    select r.id, r.space_id, s.course_code, s.title, r.kind, r.title, r.description, r.url, r.storage_path,
           r.mime_type, r.size_bytes, u.email::text, r.review_status, r.check_verdict, r.check_confidence,
           r.check_reason, r.review_note, r.reviewed_at, r.created_at
    from public.resources r
    join public.spaces s on s.id = r.space_id
    left join auth.users u on u.id = r.uploaded_by
    where s.university_id = private.staff_university()
      and ((p_status is null and r.review_status in ('pending', 'needs_review')) or r.review_status = p_status)
    order by case when p_status is null then r.created_at end asc,
             coalesce(r.reviewed_at, r.created_at) desc
    limit least(greatest(p_limit, 1), 500);
end $$;

-- Shared by human and automatic decisions: update, log, and email the uploader.
create function private.apply_review(p_resource uuid, p_status public.review_status, p_actor uuid, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.resources;
  v_email text;
  v_course text;
begin
  perform set_config('unio.review_write', 'on', true);
  update public.resources
     set review_status = p_status,
         reviewed_by = p_actor,
         reviewed_at = case when p_status in ('approved', 'rejected') then now() end,
         review_note = nullif(left(coalesce(p_note, ''), 500), '')
   where id = p_resource
  returning * into r;
  if r.id is null then raise exception 'resource not found'; end if;
  perform set_config('unio.review_write', 'off', true);

  insert into public.review_events(resource_id, actor_id, action, note)
  values (p_resource, p_actor,
          case p_status when 'approved' then 'approved' when 'rejected' then 'rejected' else 'reopened' end,
          coalesce(p_note, ''));

  if p_status in ('approved', 'rejected') and coalesce((private.setting('notify_uploader'))::boolean, true) then
    select u.email into v_email from auth.users u where u.id = r.uploaded_by;
    select s.course_code into v_course from public.spaces s where s.id = r.space_id;
    perform private.queue_email(v_email,
      case p_status when 'approved' then 'upload_approved' else 'upload_rejected' end,
      jsonb_build_object('title', r.title, 'course_code', v_course, 'note', coalesce(p_note, '')));
  end if;
end $$;
revoke execute on function private.apply_review(uuid, public.review_status, uuid, text) from public, anon, authenticated;

create function public.review_resource(p_resource uuid, p_decision text, p_note text default '')
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_reviewer() then raise exception 'reviewers only'; end if;
  if p_decision not in ('approve', 'reject', 'reopen') then raise exception 'invalid decision'; end if;
  if not exists (select 1 from public.resources r join public.spaces s on s.id = r.space_id
                 where r.id = p_resource and s.university_id = private.staff_university()) then
    raise exception 'resource not found';
  end if;
  if p_decision = 'reject' and char_length(trim(coalesce(p_note, ''))) < 3 then
    raise exception 'a reason is required to reject';
  end if;
  perform private.apply_review(p_resource,
    case p_decision when 'approve' then 'approved' when 'reject' then 'rejected' else 'needs_review' end::public.review_status,
    (select auth.uid()), p_note);
  perform private.audit('review.' || p_decision, 'resource', p_resource::text, jsonb_build_object('note', p_note));
end $$;

-- Called only by the review-worker edge function (service role) with the automatic check result.
create function public.record_auto_check(p_resource uuid, p_verdict text, p_confidence numeric, p_reason text)
returns public.review_status language plpgsql security definer set search_path = '' as $$
declare
  v_enabled boolean := coalesce((private.setting('auto_check_enabled'))::boolean, true);
  v_approve numeric := coalesce((private.setting('auto_approve_min_confidence'))::numeric, 0.85);
  v_reject numeric := coalesce((private.setting('auto_reject_min_confidence'))::numeric, 0.9);
  v_status public.review_status;
  v_title text;
  v_university text;
begin
  if not private.is_trusted_caller() then raise exception 'server only'; end if;
  if p_verdict not in ('accept', 'reject', 'unsure') then raise exception 'invalid verdict'; end if;
  perform set_config('unio.review_write', 'on', true);

  update public.resources
     set check_verdict = p_verdict, check_confidence = round(least(greatest(p_confidence, 0), 1), 2),
         check_reason = left(coalesce(p_reason, ''), 1000), checked_at = now()
   where id = p_resource and review_status = 'pending'
  returning title into v_title;
  if not found then -- already handled by a person
    perform set_config('unio.review_write', 'off', true);
    return null;
  end if;
  perform set_config('unio.review_write', 'off', true);

  insert into public.review_events(resource_id, actor_id, action, note)
  values (p_resource, null, 'auto_checked', p_verdict || ' ' || round(p_confidence, 2) || ': ' || left(coalesce(p_reason, ''), 300));

  v_status := case
    when v_enabled and p_verdict = 'accept' and p_confidence >= v_approve then 'approved'
    when v_enabled and p_verdict = 'reject' and p_confidence >= v_reject then 'rejected'
    else 'needs_review' end;

  if v_status = 'needs_review' then
    perform set_config('unio.review_write', 'on', true);
    update public.resources set review_status = 'needs_review' where id = p_resource;
    perform set_config('unio.review_write', 'off', true);
    if coalesce((private.setting('notify_reviewers'))::boolean, true) then
      select sp.university_id into v_university
        from public.resources r join public.spaces sp on sp.id = r.space_id where r.id = p_resource;
      perform private.queue_email(u.email, 'review_needed', jsonb_build_object('title', v_title))
      from public.staff s join auth.users u on u.id = s.user_id
      where s.role in ('admin', 'reviewer') and s.university_id = v_university;
    end if;
  else
    perform private.apply_review(p_resource, v_status, null,
      case when v_status = 'rejected' then coalesce(p_reason, '') else '' end);
  end if;
  return v_status;
end $$;

-- ---------------------------------------------------------------- RPCs: administration
-- Every admin function works on the caller's university only (private.staff_university()).

create function public.admin_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uni text := private.staff_university();
begin
  if v_uni is null then raise exception 'staff only'; end if;
  return (
    with lib as (select id from public.spaces where university_id = v_uni),
         res as (select r.* from public.resources r where r.space_id in (select id from lib)),
         members as (select distinct m.user_id from public.space_members m where m.space_id in (select id from lib))
    select jsonb_build_object(
      'users', (select count(*) from members),
      'users_7d', (select count(*) from members m join auth.users u on u.id = m.user_id
                   where u.created_at > now() - interval '7 days'),
      'libraries', (select count(*) from public.spaces where university_id = v_uni and is_library),
      'resources', (select count(*) from res),
      'resources_7d', (select count(*) from res where created_at > now() - interval '7 days'),
      'review_pending', (select count(*) from res where review_status = 'pending'),
      'review_needs_human', (select count(*) from res where review_status = 'needs_review'),
      'approved', (select count(*) from res where review_status = 'approved'),
      'rejected', (select count(*) from res where review_status = 'rejected'),
      'auto_decided', (select count(*) from public.review_events e join res on res.id = e.resource_id
                       where e.action in ('approved', 'rejected') and e.actor_id is null),
      'lecturers', (select count(*) from public.lecturers where university_id = v_uni),
      'ratings', (select count(*) from public.lecturer_ratings r join public.lecturers l on l.id = r.lecturer_id
                  where l.university_id = v_uni),
      'posts', (select count(*) from public.posts where university_id = v_uni),
      'posts_hidden', (select count(*) from public.posts where university_id = v_uni and is_hidden),
      'listings', (select count(*) from public.listings where university_id = v_uni),
      'listings_hidden', (select count(*) from public.listings where university_id = v_uni and is_hidden),
      'emails_queued', (select count(*) from public.email_outbox where status = 'queued'),
      'emails_failed', (select count(*) from public.email_outbox where status = 'failed'),
      'uploads_by_day', (
        select coalesce(jsonb_agg(jsonb_build_object('day', d::date, 'count', c) order by d), '[]')
        from (select date_trunc('day', g) d,
                     (select count(*) from res where date_trunc('day', res.created_at) = date_trunc('day', g)) c
              from generate_series(now() - interval '13 days', now(), interval '1 day') g) t)
    ));
end $$;

-- Staff list with emails (admins only).
create function public.admin_staff() returns table (
  user_id uuid, email text, role public.staff_role, full_name text, lecturer_id uuid, created_at timestamptz, pending boolean)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_uni text := private.staff_university();
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  return query
    select s.user_id, u.email::text, s.role, s.full_name, s.lecturer_id, s.created_at, false
    from public.staff s join auth.users u on u.id = s.user_id where s.university_id = v_uni
    union all
    select null, i.email, i.role, i.full_name, i.lecturer_id, i.created_at, true
    from public.staff_invites i where i.university_id = v_uni
    order by 7, 6 desc;
end $$;

-- Adds or updates a staff member of the caller's university (an invite if they have no account yet).
create function public.admin_set_staff(p_email text, p_role public.staff_role, p_full_name text default '',
                                       p_lecturer uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_email text := lower(trim(p_email));
  v_uni text := private.staff_university();
  v_uid uuid;
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  if p_lecturer is not null and not exists (select 1 from public.lecturers where id = p_lecturer and university_id = v_uni) then
    raise exception 'lecturer not found';
  end if;
  select id into v_uid from auth.users where lower(email) = v_email;
  if v_uid = (select auth.uid()) and p_role <> 'admin' then raise exception 'you cannot remove your own admin role'; end if;
  if v_uid is not null then
    if exists (select 1 from public.staff where user_id = v_uid and university_id <> v_uni) then
      raise exception 'this person is staff at another university';
    end if;
    insert into public.staff(user_id, role, full_name, lecturer_id, university_id, added_by)
    values (v_uid, p_role, coalesce(p_full_name, ''), p_lecturer, v_uni, (select auth.uid()))
    on conflict (user_id) do update set role = excluded.role, full_name = excluded.full_name,
                                        lecturer_id = excluded.lecturer_id;
  else
    if exists (select 1 from public.staff_invites where email = v_email and university_id <> v_uni) then
      raise exception 'this person is staff at another university';
    end if;
    insert into public.staff_invites(email, role, full_name, lecturer_id, university_id, invited_by)
    values (v_email, p_role, coalesce(p_full_name, ''), p_lecturer, v_uni, (select auth.uid()))
    on conflict (email) do update set role = excluded.role, full_name = excluded.full_name,
                                      lecturer_id = excluded.lecturer_id;
  end if;
  perform private.queue_email(v_email, 'staff_invited', jsonb_build_object('role', p_role, 'name', p_full_name));
  perform private.audit('staff.set', 'staff', v_email, jsonb_build_object('role', p_role));
end $$;

create function public.admin_remove_staff(p_email text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_email text := lower(trim(p_email));
  v_uni text := private.staff_university();
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  if v_email = lower((select auth.jwt()) ->> 'email') then raise exception 'you cannot remove yourself'; end if;
  delete from public.staff s using auth.users u
   where u.id = s.user_id and lower(u.email) = v_email and s.university_id = v_uni;
  delete from public.staff_invites where email = v_email and university_id = v_uni;
  perform private.audit('staff.remove', 'staff', v_email);
end $$;

-- Settings apply to the whole service; only admins change them.
create function public.admin_set_setting(p_key text, p_value jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  update public.app_settings set value = p_value, updated_by = (select auth.uid()), updated_at = now() where key = p_key;
  if not found then raise exception 'unknown setting'; end if;
  perform private.audit('settings.set', 'setting', p_key, jsonb_build_object('value', p_value));
end $$;

-- Moderation lists keep authors anonymous: no user ids leave the database.
create function public.admin_posts(p_only_flagged boolean default false) returns table (
  id uuid, course_code text, body text, is_hidden boolean, reports_count int, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  return query select p.id, p.course_code, p.body, p.is_hidden, p.reports_count, p.created_at
    from public.posts p
    where p.university_id = private.staff_university()
      and (not p_only_flagged or p.reports_count > 0 or p.is_hidden)
    order by p.created_at desc limit 300;
end $$;

create function public.admin_listings(p_only_flagged boolean default false) returns table (
  id uuid, title text, details text, price numeric, category text, contact text, is_sold boolean,
  is_hidden boolean, reports_count int, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  return query select l.id, l.title, l.details, l.price, l.category, l.contact, l.is_sold, l.is_hidden,
                      l.reports_count, l.created_at
    from public.listings l
    where l.university_id = private.staff_university()
      and (not p_only_flagged or l.reports_count > 0 or l.is_hidden)
    order by l.created_at desc limit 300;
end $$;

create function public.admin_ratings() returns table (
  lecturer_id uuid, user_key text, lecturer_name text, explanation smallint, grading smallint, manner smallint,
  course_code text, comment text, is_hidden boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  -- user_key is an opaque hash so a rating can be hidden without revealing who wrote it.
  return query select r.lecturer_id, md5(r.user_id::text || r.lecturer_id::text), l.name, r.explanation, r.grading,
                      r.manner, r.course_code, r.comment, r.is_hidden, r.created_at
    from public.lecturer_ratings r join public.lecturers l on l.id = r.lecturer_id
    where l.university_id = private.staff_university() and (r.comment <> '' or r.is_hidden)
    order by r.created_at desc limit 300;
end $$;

-- One entry point for hide / show / delete across community content of the caller's university.
create function public.admin_moderate(p_target text, p_id text, p_action text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_hide boolean := p_action = 'hide';
  v_uni text := private.staff_university();
  v_lecturer uuid;
  v_key text;
begin
  if not private.is_admin() then raise exception 'admins only'; end if;
  if p_action not in ('hide', 'show', 'delete') then raise exception 'invalid action'; end if;
  case p_target
    when 'post' then
      if not exists (select 1 from public.posts where id = p_id::uuid and university_id = v_uni) then
        raise exception 'not found';
      end if;
      if p_action = 'delete' then delete from public.posts where id = p_id::uuid;
      else update public.posts set is_hidden = v_hide, reports_count = case when v_hide then reports_count else 0 end
           where id = p_id::uuid; end if;
    when 'listing' then
      if not exists (select 1 from public.listings where id = p_id::uuid and university_id = v_uni) then
        raise exception 'not found';
      end if;
      if p_action = 'delete' then delete from public.listings where id = p_id::uuid;
      else update public.listings set is_hidden = v_hide, reports_count = case when v_hide then reports_count else 0 end
           where id = p_id::uuid; end if;
    when 'resource' then
      if not exists (select 1 from public.resources r join public.spaces s on s.id = r.space_id
                     where r.id = p_id::uuid and s.university_id = v_uni) then
        raise exception 'not found';
      end if;
      if p_action = 'delete' then delete from public.resources where id = p_id::uuid;
      else update public.resources set is_hidden = v_hide, reports_count = case when v_hide then reports_count else 0 end
           where id = p_id::uuid; end if;
    when 'rating' then -- p_id is '<lecturer_id>:<user_key>' from admin_ratings
      v_lecturer := split_part(p_id, ':', 1)::uuid;
      v_key := split_part(p_id, ':', 2);
      if not exists (select 1 from public.lecturers where id = v_lecturer and university_id = v_uni) then
        raise exception 'not found';
      end if;
      if p_action = 'delete' then
        delete from public.lecturer_ratings r
         where r.lecturer_id = v_lecturer and md5(r.user_id::text || r.lecturer_id::text) = v_key;
      else
        update public.lecturer_ratings r set is_hidden = v_hide
         where r.lecturer_id = v_lecturer and md5(r.user_id::text || r.lecturer_id::text) = v_key;
      end if;
    else raise exception 'invalid target';
  end case;
  perform private.audit('moderate.' || p_action, p_target, p_id);
end $$;

-- Libraries with resource counts for the admin "libraries" page.
create function public.admin_libraries() returns table (
  id uuid, course_code text, title text, members int, resources int, waiting int, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if private.staff_role() is null then raise exception 'staff only'; end if;
  return query
    select s.id, s.course_code, s.title,
           (select count(*)::int from public.space_members m where m.space_id = s.id),
           (select count(*)::int from public.resources r where r.space_id = s.id),
           (select count(*)::int from public.resources r where r.space_id = s.id and r.review_status in ('pending', 'needs_review')),
           s.created_at
    from public.spaces s
    where s.is_library and s.university_id = private.staff_university()
    order by s.course_code;
end $$;

-- ---------------------------------------------------------------- RPCs: lecturer portal

-- Opens (or creates) a course library and makes the calling lecturer or admin a library moderator.
create function public.staff_open_course(p_code text, p_title text default '') returns public.spaces
language plpgsql security definer set search_path = '' as $$
declare s public.spaces;
begin
  if coalesce(private.staff_role()::text, '') not in ('admin', 'lecturer') then raise exception 'lecturers only'; end if;
  s := public.open_university_course_space(private.staff_university(), p_code, p_title);
  update public.space_members set role = 'lecturer'
   where space_id = s.id and user_id = (select auth.uid()) and role = 'student';
  return s;
end $$;

-- Migration 10 lets only the student who added a lecturer change the name, e-mail or phone.
-- Admins of that university and the lecturer's own linked account may change them too.
create or replace function private.guard_lecturer_update() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_staff public.staff;
begin
  if v_uid is null then return new; end if;  -- service role / SQL editor
  select * into v_staff from public.staff where user_id = v_uid;
  new.id := old.id;
  new.created_by := old.created_by;
  new.university_id := old.university_id;
  new.updated_by := v_uid;
  new.updated_at := now();
  if (new.name <> old.name or new.email is distinct from old.email or new.phone is distinct from old.phone)
     and old.created_by is distinct from v_uid
     and not coalesce(v_staff.role = 'admin' and v_staff.university_id = old.university_id, false)
     and not coalesce(v_staff.role = 'lecturer' and v_staff.lecturer_id = old.id, false) then
    raise exception 'only the student who added this lecturer can change the name, e-mail or phone' using errcode = '42501';
  end if;
  insert into private.lecturer_changes(lecturer_id, changed_by, old_row) values (old.id, v_uid, to_jsonb(old));
  return new;
end $$;
revoke execute on function private.guard_lecturer_update() from public, anon, authenticated;

-- ---------------------------------------------------------------- grants

do $$
declare f text;
begin
  foreach f in array array[
    'public.whoami()',
    'public.review_queue(public.review_status, int)',
    'public.review_resource(uuid, text, text)',
    'public.admin_overview()',
    'public.admin_staff()',
    'public.admin_set_staff(text, public.staff_role, text, uuid)',
    'public.admin_remove_staff(text)',
    'public.admin_set_setting(text, jsonb)',
    'public.admin_posts(boolean)',
    'public.admin_listings(boolean)',
    'public.admin_ratings()',
    'public.admin_moderate(text, text, text)',
    'public.admin_libraries()',
    'public.staff_open_course(text, text)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke execute on function public.record_auto_check(uuid, text, numeric, text) from public, anon, authenticated;
grant execute on function public.record_auto_check(uuid, text, numeric, text) to service_role;
