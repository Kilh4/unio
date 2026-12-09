-- Crowd-sourced lecturer directory (office, hours, official contact), anonymous ratings, and a community feed.
create table public.lecturers (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 3 and 120),
  name_key text generated always as (lower(regexp_replace(name, '\s+', ' ', 'g'))) stored,
  department text not null default '' check (char_length(department) <= 120),
  email text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  phone text check (phone is null or phone ~ '^[0-9+\-\s()]{3,25}$'),
  office text not null default '' check (char_length(office) <= 120),
  office_hours text not null default '' check (char_length(office_hours) <= 300),
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  updated_by uuid default auth.uid() references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
create unique index lecturers_name_key_idx on public.lecturers(name_key);
create index lecturers_created_by_idx on public.lecturers(created_by);
create index lecturers_updated_by_idx on public.lecturers(updated_by);

create table public.lecturer_ratings (
  lecturer_id uuid not null references public.lecturers(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  -- Three axes the students asked for: الشرح (explanation), الدرجات (grading), الأسلوب (manner).
  explanation smallint not null check (explanation between 1 and 5),
  grading smallint not null check (grading between 1 and 5),
  manner smallint not null check (manner between 1 and 5),
  course_code text check (course_code is null or course_code ~ '^[A-Z]{2,5}[0-9]{3}$'),
  comment text not null default '' check (char_length(comment) <= 500),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (lecturer_id, user_id)
);
create index lecturer_ratings_user_idx on public.lecturer_ratings(user_id);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course_code text check (course_code is null or course_code ~ '^[A-Z]{2,5}[0-9]{3}$'),
  body text not null check (char_length(trim(body)) between 1 and 1000),
  is_hidden boolean not null default false,
  reports_count int not null default 0,
  created_at timestamptz not null default now()
);
create index posts_created_idx on public.posts(created_at desc);
create index posts_author_idx on public.posts(author_id);
create table public.post_reports (
  post_id uuid not null references public.posts(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, reporter_id)
);
create index post_reports_reporter_idx on public.post_reports(reporter_id);

create function private.handle_post_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.posts set reports_count = reports_count + 1, is_hidden = is_hidden or reports_count + 1 >= 3
   where id = new.post_id;
  return new;
end $$;
create trigger on_post_report after insert on public.post_reports for each row execute function private.handle_post_report();
revoke execute on function private.handle_post_report() from public, anon, authenticated;

alter table public.lecturers enable row level security;
alter table public.lecturer_ratings enable row level security;
alter table public.posts enable row level security;
alter table public.post_reports enable row level security;

create policy "lecturers: read" on public.lecturers for select to authenticated using (true);
create policy "lecturers: add" on public.lecturers for insert to authenticated with check (created_by = (select auth.uid()));
create policy "lecturers: edit" on public.lecturers for update to authenticated using (true) with check (updated_by = (select auth.uid()));
create policy "ratings: own" on public.lecturer_ratings for select to authenticated using (user_id = (select auth.uid()));
create policy "ratings: add own" on public.lecturer_ratings for insert to authenticated with check (user_id = (select auth.uid()) and not is_hidden);
create policy "ratings: edit own" on public.lecturer_ratings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and not is_hidden);
create policy "ratings: delete own" on public.lecturer_ratings for delete to authenticated using (user_id = (select auth.uid()));
create policy "posts: read" on public.posts for select to authenticated using (not is_hidden or author_id = (select auth.uid()));
create policy "posts: add own" on public.posts for insert to authenticated
  with check (author_id = (select auth.uid()) and not is_hidden and reports_count = 0);
create policy "posts: delete own" on public.posts for delete to authenticated using (author_id = (select auth.uid()));
create policy "post reports: add" on public.post_reports for insert to authenticated with check (reporter_id = (select auth.uid()));
create policy "post reports: own" on public.post_reports for select to authenticated using (reporter_id = (select auth.uid()));

-- Anonymous aggregates and reviews (no user ids leave the database).
create function public.lecturer_summaries() returns table (
  lecturer_id uuid, ratings int, explanation numeric, grading numeric, manner numeric)
language sql stable security definer set search_path = '' as $$
  select r.lecturer_id, count(*)::int, round(avg(r.explanation), 1), round(avg(r.grading), 1), round(avg(r.manner), 1)
  from public.lecturer_ratings r where not r.is_hidden group by r.lecturer_id;
$$;
create function public.lecturer_reviews(p_lecturer uuid) returns table (
  explanation smallint, grading smallint, manner smallint, course_code text, comment text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.explanation, r.grading, r.manner, r.course_code, r.comment, r.created_at
  from public.lecturer_ratings r where r.lecturer_id = p_lecturer and not r.is_hidden
  order by r.created_at desc limit 100;
$$;
revoke execute on function public.lecturer_summaries() from public, anon;
revoke execute on function public.lecturer_reviews(uuid) from public, anon;
grant execute on function public.lecturer_summaries() to authenticated;
grant execute on function public.lecturer_reviews(uuid) to authenticated;
