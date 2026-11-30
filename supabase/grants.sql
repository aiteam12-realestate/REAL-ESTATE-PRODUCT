-- Ghar360: let the website (anon = visitors, authenticated = signed-in users) use the tables.
-- Newer Supabase projects do not grant this automatically. Row Level Security
-- (the policies in schema.sql) still decides which rows each person can see.
-- Safe to run more than once.
grant usage on schema public to anon, authenticated;

-- Everyone can read listings, photos and the RERA registry
grant select on public.properties, public.property_media, public.rera_projects to anon, authenticated;

-- Signed-in users
grant insert, update, delete on public.properties, public.property_media to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.favourites to authenticated;
grant select, insert, update on public.visit_requests to authenticated;
grant select, insert, update on public.listing_reports to authenticated;
grant select, update on public.notifications to authenticated;
