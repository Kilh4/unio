-- Multi-university support and indexes for large read volumes.
-- Every shared row now belongs to a university; clients always filter by it, so each campus sees
-- only its own libraries, lecturers, posts and listings. Existing rows belong to Al-Asala.

create table public.universities (
  id text primary key check (id ~ '^[a-z0-9-]{2,40}$'),
  name_ar text not null,
  name_en text not null,
  -- true when the app has a student-portal adapter (schedule, grades...) for this university.
  has_portal_sync boolean not null default false,
  is_active boolean not null default true
);
alter table public.universities enable row level security;
create policy "universities: public read" on public.universities for select to anon, authenticated using (is_active);

insert into public.universities (id, name_ar, name_en, has_portal_sync) values
  ('alasala', 'كليات الأصالة', 'Al-Asala Colleges', true),
  ('ksu', 'جامعة الملك سعود', 'King Saud University', false),
  ('kau', 'جامعة الملك عبدالعزيز', 'King Abdulaziz University', false),
  ('kfupm', 'جامعة الملك فهد للبترول والمعادن', 'King Fahd University of Petroleum and Minerals', false),
  ('iau', 'جامعة الإمام عبدالرحمن بن فيصل', 'Imam Abdulrahman Bin Faisal University', false),
  ('imamu', 'جامعة الإمام محمد بن سعود الإسلامية', 'Imam Mohammad Ibn Saud Islamic University', false),
  ('pnu', 'جامعة الأميرة نورة بنت عبدالرحمن', 'Princess Nourah bint Abdulrahman University', false),
  ('uqu', 'جامعة أم القرى', 'Umm Al-Qura University', false),
  ('qu', 'جامعة القصيم', 'Qassim University', false),
  ('kku', 'جامعة الملك خالد', 'King Khalid University', false),
  ('taibahu', 'جامعة طيبة', 'Taibah University', false),
  ('kfu', 'جامعة الملك فيصل', 'King Faisal University', false),
  ('tu', 'جامعة الطائف', 'Taif University', false)
on conflict (id) do nothing;

alter table public.spaces    add column university_id text not null default 'alasala' references public.universities(id);
alter table public.lecturers add column university_id text not null default 'alasala' references public.universities(id);
alter table public.posts     add column university_id text not null default 'alasala' references public.universities(id);
alter table public.listings  add column university_id text not null default 'alasala' references public.universities(id);

-- Uniqueness is now per university (two campuses can both have MATH101 or a "Dr. Ahmed Ali").
drop index public.spaces_course_library_idx;
create unique index spaces_course_library_idx on public.spaces(university_id, course_code) where is_library;
drop index public.lecturers_name_key_idx;
create unique index lecturers_name_key_idx on public.lecturers(university_id, name_key);

-- Indexes matching the app's list queries (filter + order + keyset cursor).
create index lecturers_university_name_idx on public.lecturers(university_id, name);
create index posts_university_created_idx on public.posts(university_id, created_at desc) where not is_hidden;
create index posts_university_course_created_idx on public.posts(university_id, course_code, created_at desc) where not is_hidden;
create index listings_university_created_idx on public.listings(university_id, is_sold, created_at desc) where not is_hidden;
create index spaces_university_idx on public.spaces(university_id);

-- Sellers may move nothing but their own content: university_id stays fixed after insert.
revoke update on public.listings from anon, authenticated;
grant update (title, details, price, category, condition, course_code, contact, photo_paths, is_sold, updated_at)
  on public.listings to authenticated;

-- Course library per (university, course). Old two-argument calls keep working through the default.
drop function public.open_course_space(text, text);
create function public.open_course_space(p_code text, p_title text, p_university text default 'alasala')
returns public.spaces
language plpgsql security definer set search_path = '' as $$
declare
  s public.spaces;
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
  v_uni text := coalesce(nullif(trim(p_university), ''), 'alasala');
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if v_code !~ '^[A-Z]{2,5}[0-9]{3}$' then raise exception 'invalid course code'; end if;
  if not exists (select 1 from public.universities u where u.id = v_uni and u.is_active) then
    raise exception 'unknown university';
  end if;
  select * into s from public.spaces where university_id = v_uni and course_code = v_code and is_library;
  if not found then
    insert into public.spaces(course_code, title, created_by, is_library, university_id)
    values (v_code, left(coalesce(nullif(trim(p_title), ''), v_code), 120), v_uid, true, v_uni)
    on conflict do nothing
    returning * into s;
    if s.id is null then
      select * into s from public.spaces where university_id = v_uni and course_code = v_code and is_library;
    end if;
  end if;
  insert into public.space_members(space_id, user_id) values (s.id, v_uid) on conflict do nothing;
  return s;
end $$;
revoke execute on function public.open_course_space(text, text, text) from anon, public;
grant execute on function public.open_course_space(text, text, text) to authenticated;

-- Rating summaries for one university only (the old version aggregated every row on every call).
drop function public.lecturer_summaries();
create function public.lecturer_summaries(p_university text default null) returns table (
  lecturer_id uuid, ratings int, explanation numeric, grading numeric, manner numeric)
language sql stable security definer set search_path = '' as $$
  select r.lecturer_id, count(*)::int, round(avg(r.explanation), 1), round(avg(r.grading), 1), round(avg(r.manner), 1)
  from public.lecturer_ratings r
  join public.lecturers l on l.id = r.lecturer_id
  where not r.is_hidden and (p_university is null or l.university_id = p_university)
  group by r.lecturer_id;
$$;
revoke execute on function public.lecturer_summaries(text) from public, anon;
grant execute on function public.lecturer_summaries(text) to authenticated;
