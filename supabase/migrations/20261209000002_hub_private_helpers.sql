-- Keep RLS helpers out of the exposed API schema (security advisor 0028/0029).
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;
alter function public.is_member(uuid) set schema private;
alter function public.is_moderator(uuid) set schema private;
revoke execute on function private.is_member(uuid) from public, anon;
revoke execute on function private.is_moderator(uuid) from public, anon;
grant execute on function private.is_member(uuid) to authenticated;
grant execute on function private.is_moderator(uuid) to authenticated;
