-- Tests for migration 11 (staff roles, upload review, moderation). Run by scripts/test-rls.sh inside one transaction that is rolled back.
begin;

create function pg_temp.act_as(p_user uuid, p_email text) returns void language sql as $$
  select set_config('request.jwt.claims',
                    json_build_object('sub', p_user, 'role', 'authenticated', 'email', p_email)::text, true),
         set_config('role', 'authenticated', true);
$$;
create function pg_temp.act_as_server() returns void language sql as $$
  select set_config('role', 'service_role', true),
         set_config('request.jwt.claims', '{"role":"service_role"}', true);
$$;
create function pg_temp.reset() returns void language sql as $$
  select set_config('role', 'postgres', true), set_config('request.jwt.claims', '{}', true);
$$;
create function pg_temp.check(p_ok boolean, p_what text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception 'FAILED: %', p_what; end if;
  raise notice 'ok - %', p_what;
end $$;
grant execute on all functions in schema pg_temp to authenticated, service_role;

insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@uni.test'),
  ('00000000-0000-0000-0000-00000000000b', 'student@uni.test'),
  ('00000000-0000-0000-0000-00000000000c', 'other@uni.test'),
  ('00000000-0000-0000-0000-00000000000d', 'reviewer@uni.test'),
  ('00000000-0000-0000-0000-00000000000e', 'doctor@uni.test');
insert into public.staff(user_id, role, full_name) values ('00000000-0000-0000-0000-00000000000a', 'admin', 'Admin');

-- Admin invites a reviewer and a lecturer who have accounts, plus one person without an account.
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a', 'admin@uni.test');
select public.admin_set_staff('reviewer@uni.test', 'reviewer', 'Reviewer One');
select public.admin_set_staff('doctor@uni.test', 'lecturer', 'Dr. E');
select public.admin_set_staff('Later@Uni.test', 'reviewer', 'Later');
select pg_temp.check((select count(*) from public.admin_staff()) = 4, 'admin sees 3 staff and 1 pending invite');
select pg_temp.check((select pending from public.admin_staff() where email = 'later@uni.test'), 'unknown email becomes an invite');
select pg_temp.reset();

-- A student opens a library and uploads: the upload starts as pending and is hidden from other students.
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b', 'student@uni.test');
select pg_temp.check((select count(*) from public.whoami()) = 0, 'student has no staff role');
create temp table lib as select * from public.open_university_course_space('alasala', 'CS101', 'Intro');
grant select on lib to authenticated, service_role;
insert into public.resources(id, space_id, kind, title, storage_path, review_status, check_verdict)
values ('10000000-0000-0000-0000-000000000001', (select id from lib), 'past_work', 'Midterm 2025', 'x/y.pdf', 'approved', 'accept');
select pg_temp.check((select review_status from public.resources where id = '10000000-0000-0000-0000-000000000001') = 'pending',
                     'student cannot self-approve: insert forced to pending');
select pg_temp.check((select check_verdict from public.resources where id = '10000000-0000-0000-0000-000000000001') is null,
                     'student cannot fake the automatic check');
update public.resources set review_status = 'approved' where id = '10000000-0000-0000-0000-000000000001';
select pg_temp.check((select review_status from public.resources where id = '10000000-0000-0000-0000-000000000001') = 'pending',
                     'student cannot approve by update');
do $$ begin
  perform public.review_resource('10000000-0000-0000-0000-000000000001', 'approve');
  raise exception 'FAILED: student called review_resource';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - student cannot call review_resource';
end $$;
do $$ begin
  perform public.admin_overview();
  raise exception 'FAILED: student read admin_overview';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - student cannot read admin overview';
end $$;
select pg_temp.reset();

select pg_temp.act_as('00000000-0000-0000-0000-00000000000c', 'other@uni.test');
select public.open_university_course_space('alasala', 'CS101', 'Intro');
select pg_temp.check((select count(*) from public.resources) = 0, 'another student does not see the pending upload');
do $$ begin
  perform public.record_auto_check('10000000-0000-0000-0000-000000000001', 'accept', 0.99, 'looks fine');
  raise exception 'FAILED: student called record_auto_check';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - student cannot record an automatic check';
end $$;
select pg_temp.reset();

-- The automatic check is unsure: the item moves to the committee and reviewers get an email.
select pg_temp.act_as_server();
select pg_temp.check(public.record_auto_check('10000000-0000-0000-0000-000000000001', 'unsure', 0.5, 'blurry scan') = 'needs_review',
                     'unsure check goes to human review');
select pg_temp.reset();
select pg_temp.check((select count(*) from public.email_outbox where template = 'review_needed') = 2,
                     'admin and reviewer are emailed (lecturer is not)');

-- The reviewer claims the role on first sign-in and approves; the uploader is emailed.
select pg_temp.act_as('00000000-0000-0000-0000-00000000000d', 'reviewer@uni.test');
select pg_temp.check((select role from public.whoami()) = 'reviewer', 'whoami returns the reviewer role');
select pg_temp.check((select count(*) from public.review_queue()) = 1, 'reviewer sees the queue');
select pg_temp.check((select uploader_email from public.review_queue()) = 'student@uni.test', 'queue shows uploader email');
do $$ begin
  perform public.review_resource('10000000-0000-0000-0000-000000000001', 'reject', '');
  raise exception 'FAILED: rejected without reason';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - rejecting needs a reason';
end $$;
select public.review_resource('10000000-0000-0000-0000-000000000001', 'approve', 'clear copy');
do $$ begin
  perform public.admin_set_staff('x@uni.test', 'admin');
  raise exception 'FAILED: reviewer managed staff';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - reviewer cannot manage staff';
end $$;
select pg_temp.reset();
select pg_temp.check((select review_status from public.resources where id = '10000000-0000-0000-0000-000000000001') = 'approved',
                     'reviewer approval is saved');
select pg_temp.check((select count(*) from public.email_outbox where template = 'upload_approved' and to_email = 'student@uni.test') = 1,
                     'uploader is emailed on approval');
select pg_temp.check((select count(*) from public.review_events where resource_id = '10000000-0000-0000-0000-000000000001') = 2,
                     'history has the automatic check and the approval');

select pg_temp.act_as('00000000-0000-0000-0000-00000000000c', 'other@uni.test');
select pg_temp.check((select count(*) from public.resources) = 1, 'approved upload is visible to other students');
select pg_temp.reset();

-- Editing the title or description of an approved upload sends it back to review.
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b', 'student@uni.test');
update public.resources set title = 'Midterm 2025 (all pages)' where id = '10000000-0000-0000-0000-000000000001';
select pg_temp.reset();
select pg_temp.check((select review_status from public.resources where id = '10000000-0000-0000-0000-000000000001') = 'pending',
                     'edited upload is re-reviewed');

-- Confident automatic decisions are applied directly.
insert into public.resources(id, space_id, kind, title, url, uploaded_by) values
  ('10000000-0000-0000-0000-000000000002', (select id from lib), 'link', 'Spam', 'https://spam.test', '00000000-0000-0000-0000-00000000000b'),
  ('10000000-0000-0000-0000-000000000003', (select id from lib), 'link', 'Notes', 'https://notes.test', '00000000-0000-0000-0000-00000000000b');
update public.resources set review_status = 'pending' where id in ('10000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000003');
select pg_temp.act_as_server();
select pg_temp.check(public.record_auto_check('10000000-0000-0000-0000-000000000002', 'reject', 0.97, 'advertising') = 'rejected',
                     'confident reject is applied');
select pg_temp.check(public.record_auto_check('10000000-0000-0000-0000-000000000003', 'accept', 0.95, 'course notes') = 'approved',
                     'confident accept is applied');
select pg_temp.check(public.record_auto_check('10000000-0000-0000-0000-000000000003', 'reject', 0.99, 'again') is null,
                     'a decided item is not checked twice');
select pg_temp.reset();
select pg_temp.check((select review_note from public.resources where id = '10000000-0000-0000-0000-000000000002') = 'advertising',
                     'rejection reason is kept for the uploader');

-- Lecturer uploads are official and approved straight away.
select pg_temp.act_as('00000000-0000-0000-0000-00000000000e', 'doctor@uni.test');
select pg_temp.check((select role from public.whoami()) = 'lecturer', 'lecturer role claimed');
select public.staff_open_course('CS101');
insert into public.resources(id, space_id, kind, title, url)
values ('10000000-0000-0000-0000-000000000004', (select id from lib), 'reference', 'Syllabus', 'https://uni.test/s.pdf');
select pg_temp.check((select review_status = 'approved' and is_official from public.resources where id = '10000000-0000-0000-0000-000000000004'),
                     'lecturer upload is official and approved');
select pg_temp.check((select role from public.space_members where space_id = (select id from lib)
                      and user_id = '00000000-0000-0000-0000-00000000000e') = 'lecturer', 'lecturer moderates the library');
insert into public.announcements(title, body, audience, course_code) values ('Quiz moved', 'Quiz is on Sunday', 'students', 'CS101');
do $$ begin
  insert into public.announcements(title, body) values ('Everyone', 'Not allowed for lecturers');
  raise exception 'FAILED: lecturer posted university-wide';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - lecturer cannot post university-wide announcements';
end $$;
select pg_temp.reset();

-- Moderation keeps authors anonymous and works across content types.
insert into public.posts(id, author_id, body) values ('20000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'hello');
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a', 'admin@uni.test');
select public.admin_moderate('post', '20000000-0000-0000-0000-000000000001', 'hide');
select pg_temp.check((select is_hidden from public.admin_posts() where id = '20000000-0000-0000-0000-000000000001'), 'admin hides a post');
select public.admin_set_setting('auto_approve_min_confidence', '0.9');
select pg_temp.check((select (admin_overview() ->> 'review_pending')::int) = 1, 'overview counts pending uploads');
do $$ begin
  perform public.admin_remove_staff('admin@uni.test');
  raise exception 'FAILED: admin removed self';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - admin cannot remove themselves';
end $$;
select pg_temp.reset();
select pg_temp.check((select count(*) from public.audit_log) >= 6, 'admin actions are audited');

-- Admins only see their own university.
insert into auth.users(id, email) values ('00000000-0000-0000-0000-0000000000f1', 'admin@ksu.test');
insert into public.staff(user_id, role, university_id) values ('00000000-0000-0000-0000-0000000000f1', 'admin', 'ksu');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f1', 'admin@ksu.test');
select pg_temp.check((select count(*) from public.admin_libraries()) = 0, 'another university sees no Al-Asala libraries');
select pg_temp.check((select count(*) from public.admin_posts()) = 0, 'another university sees no Al-Asala posts');
select pg_temp.check((select count(*) from public.resources) = 0, 'another university admin cannot read Al-Asala uploads');
do $$ begin
  perform public.admin_moderate('post', '20000000-0000-0000-0000-000000000001', 'delete');
  raise exception 'FAILED: moderated another university';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok - admin cannot moderate another university';
end $$;
select pg_temp.reset();

-- Admins may correct a lecturer's contact details even though a student added the lecturer.
insert into public.lecturers(id, name, email, created_by, updated_by)
values ('30000000-0000-0000-0000-000000000001', 'Dr Contact Test', 'old@uni.test',
        '00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b');
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a', 'admin@uni.test');
update public.lecturers set email = 'new@uni.test' where id = '30000000-0000-0000-0000-000000000001';
select pg_temp.reset();
select pg_temp.check((select email from public.lecturers where id = '30000000-0000-0000-0000-000000000001') = 'new@uni.test',
                     'admin can correct lecturer contact details');

rollback;
