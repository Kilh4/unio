-- Run after every installed app uses the university-aware RPCs (app build with migration 08 support).
-- Removes the single-campus unique indexes, which would stop a second university from having the same
-- course code or lecturer name, and the superseded functions.
drop index if exists public.spaces_course_library_idx;
drop index if exists public.lecturers_name_key_idx;
drop function if exists public.open_course_space(text, text);
drop function if exists public.lecturer_summaries();
