-- «حراج الجامعة»: students list used items (books, notes, tools, electronics, uniforms...) for sale or free.
-- No payments in the app: buyers contact the seller through the contact the seller chose to show.
create table public.listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 3 and 80),
  details text not null default '' check (char_length(details) <= 1000),
  price numeric(8,2) not null default 0 check (price >= 0 and price <= 100000), -- 0 = free
  category text not null default 'other'
    check (category in ('book','notes','tools','electronics','uniform','furniture','other')),
  condition text not null default 'good' check (condition in ('new','like_new','good','fair')),
  course_code text check (course_code is null or course_code ~ '^[A-Z]{2,5}[0-9]{3}$'),
  contact text not null check (char_length(trim(contact)) between 3 and 80),
  photo_paths text[] not null default '{}' check (cardinality(photo_paths) <= 4),
  is_sold boolean not null default false,
  is_hidden boolean not null default false,
  reports_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index listings_created_idx on public.listings(created_at desc);
create index listings_seller_idx on public.listings(seller_id);

create table public.listing_reports (
  listing_id uuid not null references public.listings(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (listing_id, reporter_id)
);
create index listing_reports_reporter_idx on public.listing_reports(reporter_id);

create function private.handle_listing_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.listings set reports_count = reports_count + 1, is_hidden = is_hidden or reports_count + 1 >= 3
   where id = new.listing_id;
  return new;
end $$;
create trigger on_listing_report after insert on public.listing_reports
  for each row execute function private.handle_listing_report();
revoke execute on function private.handle_listing_report() from public, anon, authenticated;

alter table public.listings enable row level security;
alter table public.listing_reports enable row level security;

create policy "listings: read" on public.listings for select to authenticated
  using (not is_hidden or seller_id = (select auth.uid()));
create policy "listings: add own" on public.listings for insert to authenticated
  with check (seller_id = (select auth.uid()) and not is_hidden and reports_count = 0);
create policy "listings: edit own" on public.listings for update to authenticated
  using (seller_id = (select auth.uid())) with check (seller_id = (select auth.uid()));
create policy "listings: delete own" on public.listings for delete to authenticated
  using (seller_id = (select auth.uid()));
-- Sellers may edit their listing but never the moderation columns.
revoke update on public.listings from anon, authenticated;
grant update (title, details, price, category, condition, course_code, contact, photo_paths, is_sold, updated_at)
  on public.listings to authenticated;

create policy "listing reports: add" on public.listing_reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));
create policy "listing reports: own" on public.listing_reports for select to authenticated
  using (reporter_id = (select auth.uid()));

-- Photos: private bucket, images only, 5 MB each, stored under <seller uid>/<listing id>/<n>.jpg.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('market', 'market', false, 5242880, array['image/jpeg','image/png','image/heic','image/webp'])
on conflict (id) do nothing;
create policy "market: signed-in read" on storage.objects for select to authenticated using (bucket_id = 'market');
create policy "market: upload own folder" on storage.objects for insert to authenticated with check (
  bucket_id = 'market' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "market: delete own" on storage.objects for delete to authenticated using (
  bucket_id = 'market' and owner_id = (select auth.uid())::text);
