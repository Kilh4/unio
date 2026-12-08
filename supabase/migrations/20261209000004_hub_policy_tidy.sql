-- PENDING (needs confirmation in the Supabase connector): merge the two SELECT policies and index created_by.
drop policy "spaces: creator reads" on public.spaces;
drop policy "spaces: members read" on public.spaces;
create policy "spaces: members or creator read" on public.spaces for select to authenticated
  using (created_by = (select auth.uid()) or (select private.is_member(id)));
create index if not exists spaces_created_by_idx on public.spaces(created_by);
