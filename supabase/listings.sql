-- Ghar360: let owners publish listings with photos for everyone to see.
-- Run once in Supabase > SQL Editor (safe to run again). Only adds things; nothing is deleted.

-- Small extra settings per listing (drawing colours, 360 tour link).
alter table public.properties add column if not exists extra jsonb not null default '{}'::jsonb;

-- A public folder for listing photos.
insert into storage.buckets (id, name, public)
values ('property-photos', 'property-photos', true)
on conflict (id) do nothing;

-- Anyone can look at photos; a signed-in owner can only add or remove photos in their own folder.
drop policy if exists "ghar360 photos public read" on storage.objects;
create policy "ghar360 photos public read" on storage.objects
  for select using (bucket_id = 'property-photos');

drop policy if exists "ghar360 owners upload photos" on storage.objects;
create policy "ghar360 owners upload photos" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'property-photos' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "ghar360 owners update photos" on storage.objects;
create policy "ghar360 owners update photos" on storage.objects
  for update to authenticated
  using (bucket_id = 'property-photos' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "ghar360 owners delete photos" on storage.objects;
create policy "ghar360 owners delete photos" on storage.objects
  for delete to authenticated
  using (bucket_id = 'property-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- Check
select id, public from storage.buckets where id = 'property-photos';
