-- One open library per course code: every signed-in student or lecturer who opens the course page
-- becomes a member, so they can read and add (past exams, books, references, recordings, group links).
alter table public.spaces add column if not exists is_library boolean not null default false;
create unique index if not exists spaces_course_library_idx on public.spaces(course_code) where is_library;
alter type public.resource_kind add value if not exists 'group';

create or replace function public.open_course_space(p_code text, p_title text) returns public.spaces
language plpgsql security definer set search_path = '' as $$
declare
  s public.spaces;
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if v_code !~ '^[A-Z]{2,5}[0-9]{3}$' then raise exception 'invalid course code'; end if;
  select * into s from public.spaces where course_code = v_code and is_library;
  if not found then
    insert into public.spaces(course_code, title, created_by, is_library)
    values (v_code, left(coalesce(nullif(trim(p_title), ''), v_code), 120), v_uid, true)
    on conflict do nothing
    returning * into s;
    if s.id is null then
      select * into s from public.spaces where course_code = v_code and is_library;
    end if;
  end if;
  insert into public.space_members(space_id, user_id) values (s.id, v_uid) on conflict do nothing;
  return s;
end $$;
revoke execute on function public.open_course_space(text, text) from anon, public;
grant execute on function public.open_course_space(text, text) to authenticated;
