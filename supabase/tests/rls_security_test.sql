-- Abuse-case tests for the hub's row-level security (OWASP API1/API3/API5 — broken object, property and
-- function level authorization; API4 — resource consumption). Each check acts as a real signed-in user
-- (role `authenticated` + JWT `sub`) and fails loudly. Run with scripts/test-rls.sh; everything is rolled back.
begin;

create function pg_temp.as_user(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;

create function pg_temp.as_admin() returns void language plpgsql as $$
begin
  execute 'reset role';
end $$;

do $test$
declare
  a uuid := gen_random_uuid();   -- first student to open the course library
  b uuid := gen_random_uuid();   -- another student
  c uuid := gen_random_uuid();   -- moderator of A's private space
  lib uuid; priv uuid; res uuid; lec uuid; post uuid; n int; t text;
  failures text[] := '{}';
begin
  insert into auth.users(id, aud, role, email) values
    (a, 'authenticated', 'authenticated', 'a@example.invalid'),
    (b, 'authenticated', 'authenticated', 'b@example.invalid'),
    (c, 'authenticated', 'authenticated', 'c@example.invalid');

  perform pg_temp.as_user(a);
  select id into lib from public.open_university_course_space('alasala', 'ZZZ999', 'Test course');
  insert into public.spaces(course_code, title) values ('ZZZ998', 'Private group') returning id into priv;
  perform pg_temp.as_admin();

  perform pg_temp.as_user(b);
  perform public.open_university_course_space('alasala', 'ZZZ999', 'Test course');
  insert into public.resources(space_id, kind, title, url) values (lib, 'link', 'Old exams', 'https://example.com') returning id into res;
  insert into public.lecturers(name, email, created_by, updated_by) values ('Dr Test Person', 'real@uni.example', b, b) returning id into lec;
  insert into public.posts(body) values ('anonymous question') returning id into post;
  update public.lecturers set office = 'B12', email = 'new@uni.example' where id = lec;
  get diagnostics n = row_count;
  if n <> 1 then failures := array_append(failures, 'the student who added a lecturer cannot edit the contact details'::text); end if;
  perform pg_temp.as_admin();

  -- F1: the first opener of a course library must not own it.
  select role::text into t from public.space_members where space_id = lib and user_id = a;
  if t <> 'student' then failures := array_append(failures, ('library opener has role ' || t)::text); end if;
  perform pg_temp.as_user(a);
  delete from public.spaces where id = lib;
  delete from public.space_members where space_id = lib and user_id = b;
  begin
    update public.spaces set is_library = true where id = priv;
    failures := array_append(failures, 'owner can turn a private space into the course library'::text);
  exception when insufficient_privilege then null; end;
  update public.spaces set title = 'Renamed group' where id = priv;
  get diagnostics n = row_count;
  if n <> 1 then failures := array_append(failures, 'owner cannot rename their private space'::text); end if;
  perform pg_temp.as_admin();
  if not exists (select 1 from public.spaces where id = lib) then failures := array_append(failures, 'library opener deleted the whole library'::text); end if;
  if not exists (select 1 from public.space_members where space_id = lib and user_id = b) then
    failures := array_append(failures, 'library opener removed another student'::text); end if;

  -- F2: an uploader must not un-hide, pin or move their own reported item.
  update public.resources set is_hidden = true, reports_count = 3 where id = res;
  perform pg_temp.as_user(b);
  begin
    update public.resources set is_hidden = false, reports_count = 0 where id = res;
    failures := array_append(failures, 'uploader un-hid a reported item'::text);
  exception when insufficient_privilege then null; end;
  begin
    update public.resources set is_pinned = true where id = res;
    failures := array_append(failures, 'uploader pinned their own item'::text);
  exception when insufficient_privilege then null; end;
  begin
    update public.resources set space_id = priv where id = res;
    failures := array_append(failures, 'uploader moved an item into a space they are not in'::text);
  exception when insufficient_privilege then null; end;
  update public.resources set title = 'Old exams 2025' where id = res;
  get diagnostics n = row_count;
  if n <> 1 then failures := array_append(failures, 'uploader cannot rename their own item'::text); end if;
  perform pg_temp.as_admin();

  -- Reports still count and auto-hide through the trigger. Only approved uploads are visible to other
  -- students (migration 11), so the review committee approves this one first.
  perform set_config('request.jwt.claims', '{}', true);
  update public.resources set is_hidden = false, reports_count = 0, review_status = 'approved' where id = res;
  perform pg_temp.as_user(a);
  begin
    insert into public.reports(resource_id) values (res);
  exception when others then failures := array_append(failures, ('a member cannot report an item: ' || sqlerrm)::text); end;
  perform pg_temp.as_admin();
  select reports_count into n from public.resources where id = res;
  if n <> 1 then failures := array_append(failures, 'report trigger did not count the report'::text); end if;

  -- F3: other students must not rewrite a lecturer's contact details; office hours stay editable and stamped.
  perform pg_temp.as_user(a);
  begin
    update public.lecturers set email = 'attacker@evil.example', updated_by = a where id = lec;
    failures := array_append(failures, 'any student can rewrite a lecturer e-mail'::text);
  exception when insufficient_privilege then null; end;
  begin
    -- The client may send any updated_by; the database must record the real editor.
    update public.lecturers set office_hours = 'Sun 10-12', updated_by = b where id = lec;
  exception when others then failures := array_append(failures, ('a student cannot edit office hours: ' || sqlerrm)::text); end;
  perform pg_temp.as_admin();
  if (select updated_by from public.lecturers where id = lec) is distinct from a then
    failures := array_append(failures, 'lecturer edits are not stamped with the real editor'::text); end if;
  if to_regclass('private.lecturer_changes') is null then
    failures := array_append(failures, 'no lecturer edit history table'::text);
  elsif not exists (select 1 from private.lecturer_changes where lecturer_id = lec) then
    failures := array_append(failures, 'lecturer edit history is empty'::text); end if;

  -- F4: anonymous posts must not reveal their author.
  perform pg_temp.as_user(a);
  begin
    select count(*) into n from public.posts where author_id = b;
    failures := array_append(failures, 'author_id of anonymous posts is readable'::text);
  exception when insufficient_privilege then null; end;
  if to_regproc('public.community_feed') is null then
    raise exception E'RLS security test FAILED (% issue(s) before the feed checks):\n - %\n - community_feed() missing',
      cardinality(failures), array_to_string(failures, E'\n - ');
  end if;
  select count(*) into n from public.community_feed('alasala') f where f.is_mine;
  if n <> 0 then failures := array_append(failures, 'feed marks another student''s post as mine'::text); end if;
  insert into public.posts(body) values ('my post') returning id into post;
  select count(*) into n from public.community_feed('alasala') f where f.is_mine;
  if n <> 1 then failures := array_append(failures, 'feed does not mark my own post'::text); end if;
  delete from public.posts where id = post;
  get diagnostics n = row_count;
  if n <> 1 then failures := array_append(failures, 'author cannot delete their own post'::text); end if;
  perform pg_temp.as_admin();

  -- F5: per-user rate limit on posts (10 per hour; B already posted once).
  perform pg_temp.as_user(b);
  begin
    for i in 1..10 loop insert into public.posts(body) values ('spam ' || i); end loop;
    failures := array_append(failures, 'no rate limit on community posts'::text);
  exception when program_limit_exceeded then null; end;
  perform pg_temp.as_admin();

  -- Private spaces: a moderator must not remove the owner.
  select join_code into t from public.spaces where id = priv;
  perform pg_temp.as_user(c);
  perform public.join_space(t);
  perform pg_temp.as_admin();
  perform pg_temp.as_user(a);
  perform public.set_member_role(priv, c, 'moderator');
  perform pg_temp.as_admin();
  perform pg_temp.as_user(c);
  delete from public.space_members where space_id = priv and user_id = a;
  perform pg_temp.as_admin();
  if not exists (select 1 from public.space_members where space_id = priv and user_id = a) then
    failures := array_append(failures, 'a moderator removed the space owner'::text); end if;

  -- F6: signed-out requests get nothing.
  execute 'set local role anon';
  begin
    select count(*) into n from public.lecturers;
    failures := array_append(failures, 'anon can read tables'::text);
  exception when insufficient_privilege then null; end;
  perform pg_temp.as_admin();

  if cardinality(failures) > 0 then
    raise exception E'RLS security test FAILED (% issue(s)):\n - %', cardinality(failures), array_to_string(failures, E'\n - ');
  end if;
  raise notice 'RLS security test passed';
end $test$;

rollback;
