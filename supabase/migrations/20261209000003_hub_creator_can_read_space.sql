-- INSERT ... RETURNING needs the creator to see the row before the owner-membership trigger runs.
create policy "spaces: creator reads" on public.spaces for select to authenticated using (created_by = (select auth.uid()));
