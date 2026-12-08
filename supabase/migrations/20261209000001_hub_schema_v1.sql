-- See supabase/README.md. Applied 2026-12-09.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 60),
  created_at timestamptz not null default now()
);
create table public.spaces (
  id uuid primary key default gen_random_uuid(),
  course_code text not null check (course_code ~ '^[A-Z]{2,5}[0-9]{3}$'),
  title text not null check (char_length(title) between 1 and 120),
  term text not null default '' check (char_length(term) <= 40),
  join_code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create type public.member_role as enum ('owner', 'moderator', 'lecturer', 'student');
create table public.space_members (
  space_id uuid not null references public.spaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.member_role not null default 'student',
  joined_at timestamptz not null default now(),
  primary key (space_id, user_id)
);
create index space_members_user_idx on public.space_members(user_id);
create type public.resource_kind as enum ('file', 'recording', 'link', 'book', 'past_work', 'reference', 'note');
create table public.resources (
  id uuid primary key default gen_random_uuid(),
  space_id uuid not null references public.spaces(id) on delete cascade,
  kind public.resource_kind not null,
  title text not null check (char_length(title) between 1 and 160),
  description text not null default '' check (char_length(description) <= 2000),
  url text check (url is null or url ~* '^https://'),
  storage_path text,
  mime_type text,
  size_bytes bigint check (size_bytes is null or size_bytes between 0 and 52428800),
  uploaded_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  is_pinned boolean not null default false,
  is_hidden boolean not null default false,
  reports_count int not null default 0,
  created_at timestamptz not null default now(),
  check (url is not null or storage_path is not null or kind = 'note')
);
create index resources_space_idx on public.resources(space_id, created_at desc);
create index resources_uploader_idx on public.resources(uploaded_by);
create table public.reports (
  resource_id uuid not null references public.resources(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reason text not null default '' check (char_length(reason) <= 300),
  created_at timestamptz not null default now(),
  primary key (resource_id, reporter_id)
);
create index reports_reporter_idx on public.reports(reporter_id);

create function public.is_member(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.space_members m where m.space_id = p_space and m.user_id = (select auth.uid()));
$$;
create function public.is_moderator(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.space_members m where m.space_id = p_space and m.user_id = (select auth.uid())
                 and m.role in ('owner', 'moderator', 'lecturer'));
$$;
create function public.handle_new_space() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.space_members(space_id, user_id, role) values (new.id, new.created_by, 'owner');
  return new;
end $$;
create trigger on_space_created after insert on public.spaces for each row execute function public.handle_new_space();
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id) values (new.id) on conflict do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
create function public.handle_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.resources set reports_count = reports_count + 1, is_hidden = is_hidden or reports_count + 1 >= 3
   where id = new.resource_id;
  return new;
end $$;
create trigger on_report_created after insert on public.reports for each row execute function public.handle_report();
create function public.join_space(p_code text) returns public.spaces
language plpgsql security definer set search_path = '' as $$
declare s public.spaces;
begin
  if (select auth.uid()) is null then raise exception 'not authenticated'; end if;
  select * into s from public.spaces where join_code = upper(trim(p_code));
  if not found then raise exception 'invalid code'; end if;
  insert into public.space_members(space_id, user_id) values (s.id, (select auth.uid())) on conflict do nothing;
  return s;
end $$;
create function public.set_member_role(p_space uuid, p_user uuid, p_role public.member_role) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.space_members where space_id = p_space and user_id = (select auth.uid()) and role = 'owner') then
    raise exception 'only the owner can change roles';
  end if;
  if p_role = 'owner' then raise exception 'ownership transfer is not supported'; end if;
  update public.space_members set role = p_role where space_id = p_space and user_id = p_user;
end $$;
revoke execute on function public.join_space(text) from anon, public;
revoke execute on function public.set_member_role(uuid, uuid, public.member_role) from anon, public;
grant execute on function public.join_space(text) to authenticated;
grant execute on function public.set_member_role(uuid, uuid, public.member_role) to authenticated;
revoke execute on function public.handle_new_space() from anon, authenticated, public;
revoke execute on function public.handle_new_user() from anon, authenticated, public;
revoke execute on function public.handle_report() from anon, authenticated, public;

alter table public.profiles enable row level security;
alter table public.spaces enable row level security;
alter table public.space_members enable row level security;
alter table public.resources enable row level security;
alter table public.reports enable row level security;

create policy "profiles: read co-members" on public.profiles for select to authenticated using (
  id = (select auth.uid()) or exists (
    select 1 from public.space_members a join public.space_members b on a.space_id = b.space_id
    where a.user_id = (select auth.uid()) and b.user_id = profiles.id));
create policy "profiles: update self" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy "spaces: members read" on public.spaces for select to authenticated using ((select public.is_member(id)));
create policy "spaces: create" on public.spaces for insert to authenticated with check (created_by = (select auth.uid()));
create policy "spaces: owner updates" on public.spaces for update to authenticated
  using (created_by = (select auth.uid())) with check (created_by = (select auth.uid()));
create policy "spaces: owner deletes" on public.spaces for delete to authenticated using (created_by = (select auth.uid()));
create policy "members: read same space" on public.space_members for select to authenticated using ((select public.is_member(space_id)));
create policy "members: leave or moderator removes" on public.space_members for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator(space_id)));
create policy "resources: members read" on public.resources for select to authenticated using (
  (select public.is_member(space_id)) and (not is_hidden or uploaded_by = (select auth.uid()) or (select public.is_moderator(space_id))));
create policy "resources: members add" on public.resources for insert to authenticated
  with check ((select public.is_member(space_id)) and uploaded_by = (select auth.uid()) and not is_pinned and not is_hidden and reports_count = 0);
create policy "resources: uploader or moderator edits" on public.resources for update to authenticated
  using (uploaded_by = (select auth.uid()) or (select public.is_moderator(space_id)))
  with check (uploaded_by = (select auth.uid()) or (select public.is_moderator(space_id)));
create policy "resources: uploader or moderator deletes" on public.resources for delete to authenticated
  using (uploaded_by = (select auth.uid()) or (select public.is_moderator(space_id)));
create policy "reports: members report" on public.reports for insert to authenticated with check (
  reporter_id = (select auth.uid()) and exists (select 1 from public.resources r where r.id = resource_id and (select public.is_member(r.space_id))));
create policy "reports: moderators read" on public.reports for select to authenticated using (
  reporter_id = (select auth.uid()) or exists (select 1 from public.resources r where r.id = resource_id and (select public.is_moderator(r.space_id))));

insert into storage.buckets (id, name, public, file_size_limit) values ('hub', 'hub', false, 52428800) on conflict (id) do nothing;
create policy "hub: members read" on storage.objects for select to authenticated using (
  bucket_id = 'hub' and (select public.is_member(((storage.foldername(name))[1])::uuid)));
create policy "hub: members upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'hub' and (select public.is_member(((storage.foldername(name))[1])::uuid)) and owner_id = (select auth.uid())::text);
create policy "hub: owner or moderator deletes" on storage.objects for delete to authenticated using (
  bucket_id = 'hub' and (owner_id = (select auth.uid())::text or (select public.is_moderator(((storage.foldername(name))[1])::uuid))));
