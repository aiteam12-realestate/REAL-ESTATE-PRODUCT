-- GHAR360 one-paste setup: tables, permissions and sample homes.
-- Paste ALL of this into Supabase > SQL Editor and press Run. Safe to run more than once.

-- ===== PART 1: tables and rules =====
-- Ghar360 database schema for Supabase (Postgres).
-- How to use: Supabase dashboard > SQL Editor > paste this whole file > Run.
-- Safe to run once on a new project.

create extension if not exists "pgcrypto";

-- ---------- Types ----------
do $$ begin
  create type user_role      as enum ('buyer','owner','admin');
  create type listing_status as enum ('available','pending','unavailable');
  create type media_kind     as enum ('photo','floorplan','tour');
  create type visit_status   as enum ('requested','accepted','declined');
  create type visit_mode     as enum ('in_person','video_call');
  create type report_status  as enum ('open','resolved','dismissed');
exception when duplicate_object then null; end $$;

-- ---------- Helpers ----------
create or replace function set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- ---------- Profiles (one row per signed-in user) ----------
create table if not exists profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  phone       text,
  role        user_role not null default 'buyer',
  created_at  timestamptz not null default now()
);

-- Create a profile automatically when someone signs up.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := coalesce(new.raw_user_meta_data->>'role', 'buyer');
begin
  -- People can pick buyer or owner at sign-up. Admin is never self-assigned.
  if r not in ('buyer','owner') then r := 'buyer'; end if;
  insert into profiles (id, full_name, role)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''), r::user_role)
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- Current user's role, used by the profile update rule (avoids a self-referencing policy).
create or replace function my_role() returns user_role
language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid();
$$;

-- Helper used by security rules.
create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin');
$$;

-- ---------- Properties ----------
create table if not exists properties (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid references profiles(id) on delete set null,
  owner_name   text not null default '',
  title        text not null check (char_length(title) between 3 and 140),
  city         text not null,
  locality     text not null,
  property_type text not null,                 -- Apartment, Villa, ...
  bhk          smallint not null check (bhk between 1 and 10),
  bathrooms    smallint check (bathrooms >= 0),
  sqft         integer  not null check (sqft > 0),
  price_inr    bigint   not null check (price_inr > 0),
  floor_info   text,
  facing       text,
  age_label    text,
  description  text,
  amenities    text[] not null default '{}',
  status       listing_status not null default 'available',
  is_sample    boolean not null default false,  -- demo listings are labelled in the UI
  is_hidden    boolean not null default false,  -- admin can hide a listing
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create index if not exists properties_city_idx   on properties (city);
create index if not exists properties_price_idx  on properties (price_inr);
create index if not exists properties_owner_idx  on properties (owner_id);
drop trigger if exists properties_updated on properties;
create trigger properties_updated before update on properties
  for each row execute function set_updated_at();

-- ---------- Media: photos, floor plan, 360 tour ----------
create table if not exists property_media (
  id          uuid primary key default gen_random_uuid(),
  property_id uuid not null references properties(id) on delete cascade,
  kind        media_kind not null,
  room        text,
  url         text not null,
  sort_order  smallint not null default 0,
  created_at  timestamptz not null default now()
);
create index if not exists media_property_idx on property_media (property_id, kind, sort_order);

-- ---------- Saved homes ----------
create table if not exists favourites (
  user_id     uuid not null references profiles(id) on delete cascade,
  property_id uuid not null references properties(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, property_id)
);

-- ---------- Visit requests ----------
create table if not exists visit_requests (
  id          uuid primary key default gen_random_uuid(),
  property_id uuid not null references properties(id) on delete cascade,
  buyer_id    uuid references profiles(id) on delete set null,
  buyer_name  text not null check (char_length(buyer_name) >= 2),
  buyer_phone text not null check (buyer_phone ~ '^[0-9]{10}$'),
  visit_date  date not null,
  visit_time  text not null,
  mode        visit_mode not null default 'in_person',
  note        text,
  status      visit_status not null default 'requested',
  decided_at  timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists visits_property_idx on visit_requests (property_id, visit_date);
create index if not exists visits_buyer_idx    on visit_requests (buyer_id);
-- One live request per slot. A declined request frees the slot again.
create unique index if not exists visits_unique_slot
  on visit_requests (property_id, visit_date, visit_time) where status <> 'declined';
drop trigger if exists visits_updated on visit_requests;
create trigger visits_updated before update on visit_requests
  for each row execute function set_updated_at();

-- ---------- Reports on listings ----------
create table if not exists listing_reports (
  id          uuid primary key default gen_random_uuid(),
  property_id uuid not null references properties(id) on delete cascade,
  reporter_id uuid references profiles(id) on delete set null,
  reporter_label text not null default 'guest',
  reason      text,
  status      report_status not null default 'open',
  created_at  timestamptz not null default now(),
  resolved_at timestamptz
);
create index if not exists reports_property_idx on listing_reports (property_id, status);

-- ---------- Government registry data (K-RERA) ----------
create table if not exists rera_projects (
  rera_no   text primary key,
  name      text not null,
  promoter  text,
  district  text not null default 'Bengaluru Urban',
  source_url text not null default 'https://rera.karnataka.gov.in/viewAllProjects',
  fetched_at timestamptz not null default now()
);

-- ---------- In-app notifications ----------
create table if not exists notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles(id) on delete cascade,
  title      text not null,
  body       text,
  link       text,
  is_read    boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx on notifications (user_id, is_read);

-- Tell the owner when a visit is requested; tell the buyer when it is answered.
create or replace function notify_visit() returns trigger
language plpgsql security definer set search_path = public as $$
declare owner uuid; ptitle text;
begin
  select owner_id, title into owner, ptitle from properties where id = new.property_id;
  if tg_op = 'INSERT' and owner is not null then
    insert into notifications (user_id, title, body, link)
    values (owner, 'New visit request', new.buyer_name || ' asked to visit ' || ptitle, '#owner');
  elsif tg_op = 'UPDATE' and new.status <> old.status and new.buyer_id is not null then
    insert into notifications (user_id, title, body, link)
    values (new.buyer_id, 'Visit ' || new.status::text, 'Your request for ' || ptitle || ' was ' || new.status::text, '#visits');
  end if;
  return new;
end $$;
drop trigger if exists visit_notify on visit_requests;
create trigger visit_notify after insert or update on visit_requests
  for each row execute function notify_visit();

-- ---------- Row Level Security ----------
alter table profiles        enable row level security;
alter table properties      enable row level security;
alter table property_media  enable row level security;
alter table favourites      enable row level security;
alter table visit_requests  enable row level security;
alter table listing_reports enable row level security;
alter table rera_projects   enable row level security;
alter table notifications   enable row level security;

-- profiles
drop policy if exists "read own profile or admin" on profiles;
create policy "read own profile or admin" on profiles for select using (id = auth.uid() or is_admin());
drop policy if exists "update own profile" on profiles;
create policy "update own profile" on profiles for update using (id = auth.uid()) with check (id = auth.uid() and role = my_role());

-- properties: everyone sees live, non-hidden listings; owners manage their own; admin sees all
drop policy if exists "public read live listings" on properties;
create policy "public read live listings" on properties for select using (not is_hidden or owner_id = auth.uid() or is_admin());
drop policy if exists "owner insert" on properties;
create policy "owner insert" on properties for insert with check (owner_id = auth.uid());
drop policy if exists "owner update" on properties;
create policy "owner update" on properties for update using (owner_id = auth.uid() or is_admin());
drop policy if exists "owner delete" on properties;
create policy "owner delete" on properties for delete using (owner_id = auth.uid() or is_admin());

-- media follows its property
drop policy if exists "read media of visible listings" on property_media;
create policy "read media of visible listings" on property_media for select
  using (exists (select 1 from properties p where p.id = property_id and (not p.is_hidden or p.owner_id = auth.uid() or is_admin())));
drop policy if exists "owner manages media" on property_media;
create policy "owner manages media" on property_media for all
  using (exists (select 1 from properties p where p.id = property_id and (p.owner_id = auth.uid() or is_admin())))
  with check (exists (select 1 from properties p where p.id = property_id and (p.owner_id = auth.uid() or is_admin())));

-- favourites: private to the user
drop policy if exists "own favourites" on favourites;
create policy "own favourites" on favourites for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- visit requests: buyer sees own, owner sees requests for their homes, admin sees all
drop policy if exists "buyer creates request" on visit_requests;
create policy "buyer creates request" on visit_requests for insert with check (buyer_id = auth.uid());
drop policy if exists "see own or owned" on visit_requests;
create policy "see own or owned" on visit_requests for select
  using (buyer_id = auth.uid() or is_admin()
         or exists (select 1 from properties p where p.id = property_id and p.owner_id = auth.uid()));
drop policy if exists "owner answers request" on visit_requests;
create policy "owner answers request" on visit_requests for update
  using (is_admin() or exists (select 1 from properties p where p.id = property_id and p.owner_id = auth.uid()));

-- reports: anyone signed in can report; only admin reads and resolves
drop policy if exists "signed-in can report" on listing_reports;
create policy "signed-in can report" on listing_reports for insert with check (reporter_id = auth.uid());
drop policy if exists "admin reads reports" on listing_reports;
create policy "admin reads reports" on listing_reports for select using (is_admin());
drop policy if exists "admin resolves" on listing_reports;
create policy "admin resolves" on listing_reports for update using (is_admin());

-- registry: public read-only
drop policy if exists "public read registry" on rera_projects;
create policy "public read registry" on rera_projects for select using (true);

-- notifications: private
drop policy if exists "own notifications" on notifications;
create policy "own notifications" on notifications for select using (user_id = auth.uid());
drop policy if exists "mark own read" on notifications;
create policy "mark own read" on notifications for update using (user_id = auth.uid());

-- =====================================================================
-- OPTIONAL: quick demo mode (NO sign-in). Lets the website's demo roles
-- read and write through the public anon key. Use only for a class demo
-- with sample data, then remove these policies (see the DROP lines).
-- =====================================================================
-- create policy "demo anon read properties" on properties      for select to anon using (true);
-- create policy "demo anon visits"          on visit_requests  for all    to anon using (true) with check (true);
-- create policy "demo anon reports"         on listing_reports for all    to anon using (true) with check (true);
-- create policy "demo anon registry"        on rera_projects   for select to anon using (true);
-- To switch demo mode off:  drop policy "demo anon read properties" on properties; (and the other three)


-- ===== PART 2: permissions =====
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


-- ===== PART 3: sample homes and RERA list =====
-- Seed: the 8 sample listings shown on the site (ids match the website: 1..8).
-- Run after schema.sql.

insert into properties (id, owner_name, title, city, locality, property_type, bhk, sqft, price_inr, floor_info, facing, age_label, description, amenities, is_sample) values
('00000000-0000-0000-0000-000000000001', 'Priya Sharma', 'Sea-facing 3 BHK in Bandra West', 'Mumbai', 'Bandra West', 'Apartment', 3, 1450, 42000000, '14 of 22', 'West', '5 years', 'Corner flat with an uninterrupted view of the Arabian Sea from the living room and master bedroom. Ten minutes'' walk to Carter Road promenade.', '{"Lift","Covered parking","Power backup","Gym","24×7 security","Gated society"}', true),
('00000000-0000-0000-0000-000000000002', 'Arjun Rao', 'Garden villa near Whitefield', 'Bengaluru', 'Whitefield', 'Villa', 4, 2600, 28500000, 'G + 1', 'East', '3 years', 'Duplex villa in a gated community of 40 homes, with a private lawn and a pooja room. Close to ITPL and the Purple Line metro.', '{"Covered parking","Power backup","Swimming pool","Clubhouse","24×7 security","Garden","Gated society"}', true),
('00000000-0000-0000-0000-000000000003', 'Sneha Kulkarni', 'Compact 1 BHK near Hinjewadi IT Park', 'Pune', 'Hinjewadi Phase 1', 'Apartment', 1, 610, 4800000, '7 of 12', 'North', '2 years', 'Ready-to-move starter home, a 5-minute drive from Phase 1 offices. Modular kitchen and wardrobes already fitted.', '{"Lift","Power backup","Gym","24×7 security","Piped gas"}', true),
('00000000-0000-0000-0000-000000000004', 'Priya Sharma', '2 BHK in Gachibowli with clubhouse', 'Hyderabad', 'Gachibowli', 'Apartment', 2, 1180, 9200000, '9 of 18', 'East', '4 years', 'Vastu-compliant east-facing flat in a large society with a clubhouse, pool and children''s play area. Near the Financial District.', '{"Lift","Covered parking","Power backup","Gym","Swimming pool","Clubhouse","24×7 security","Gated society"}', true),
('00000000-0000-0000-0000-000000000005', 'Karthik Iyer', 'Independent house in Anna Nagar', 'Chennai', 'Anna Nagar', 'Independent House', 3, 2100, 19000000, 'G + 1', 'North', '12 years', 'Two-storey house on a quiet tree-lined street, with a front garden and parking for two cars. Walking distance to Anna Nagar Tower Park.', '{"Covered parking","Power backup","Garden"}', true),
('00000000-0000-0000-0000-000000000006', 'Neha Kapoor', 'Penthouse with terrace, Sector 54', 'Delhi NCR', 'Gurugram, Sector 54', 'Penthouse', 4, 3400, 56000000, '24 of 24', 'North-East', '1 year', 'Top-floor penthouse on Golf Course Road with a private wraparound terrace and a private lift lobby.', '{"Lift","Covered parking","Power backup","Gym","Swimming pool","Clubhouse","24×7 security","Gated society","Piped gas"}', true),
('00000000-0000-0000-0000-000000000007', 'Sneha Kulkarni', 'Starter 2 BHK in Kharadi', 'Pune', 'Kharadi', 'Apartment', 2, 980, 7800000, '5 of 14', 'South', '6 years', 'Well-kept flat near EON IT Park, with a balcony off the living room. The society has its own water supply and solar water heating.', '{"Lift","Covered parking","Power backup","24×7 security","Piped gas"}', true),
('00000000-0000-0000-0000-000000000008', 'Priya Sharma', '1 BHK in Koramangala, 5th Block', 'Bengaluru', 'Koramangala', 'Apartment', 1, 650, 7200000, '3 of 4', 'East', '8 years', 'Bright, low-rise flat on a quiet lane off 80 Feet Road, close to cafés and Forum Mall. Good rental demand.', '{"Covered parking","Power backup","24×7 security"}', true)
on conflict (id) do nothing;

-- 80 recent Bengaluru Urban projects from the public K-RERA registry.
insert into rera_projects (rera_no, name, promoter) values
('PRM/KA/RERA/1251/446/PR/231126/009123', 'Prestige JRC Signature Towers', 'Prestige Alta Vista Properties LLP,Prestige Beta Projects (P),Sri Sai Mourya Estates and Tech Park'),
('PRM/KA/RERA/1251/446/PR/201126/009121', 'ADVITHIYA SHREYAS', 'Advithiya Developers'),
('PRM/KA/RERA/1251/308/PR/191126/009116', 'MAYUR TRANQUIL', 'RAMASIRI VISIONS LLP'),
('PRM/KA/RERA/1251/446/PR/191126/009114', 'THE EIGHTY - CARMEL HEIGHTS', 'M/s Oceanus Dwellings Private Limited'),
('PRM/KA/RERA/1251/310/PR/191126/009113', 'IN THE WAKE OF LIGHT', 'M/s. 42 Estates'),
('PRM/KA/RERA/1251/310/PR/171126/009110', 'ARYAN ALTURRA', 'ARYAN MILESTONES'),
('PRM/KA/RERA/1251/310/PR/171126/009107', 'SLV SAI GARDENIA PHASE -2', 'M/S SLV ASSOCIATES'),
('PRM/KA/RERA/1251/446/PR/171126/009106', 'Bold Alturas', 'Bold Buildtech Pvt Ltd'),
('PRM/KA/RERA/1251/309/PR/171126/009105', 'HM Eterno', 'HM Infratech Private Limited'),
('PRM/KA/RERA/1251/308/PR/171126/009103', 'SAI FORTUNE', 'SVS INFRA'),
('PRM/KA/RERA/1251/446/PR/171126/009102', 'PSR VANASREE PHASE-III', 'M/s PSR BUILDERS AND DEVELOPERS'),
('PRM/KA/RERA/1251/310/PR/171126/009101', 'OAKVILLE PHASE II', 'MH Properties'),
('PRM/KA/RERA/1251/310/PR/131126/009099', 'TG PRIVE', 'M/s TG URBAN REALITY'),
('PRM/KA/RERA/1251/309/PR/131126/009097', 'Prestige Avon', 'PRESTIGE ESTATES PROJECTS LTD'),
('PRM/KA/RERA/1251/309/PR/111126/009094', 'SHREE VARI AERIS', 'SHREE VARI PROJECTS'),
('PRM/KA/RERA/1251/446/PR/111126/009092', 'SLV MIRAE', 'SLV ESTATES'),
('PRM/KA/RERA/1251/446/PR/071126/009091', 'Floris & Commercial at Brigade Autograph', 'Ananthay Properties Private Limited'),
('PRM/KA/RERA/1251/309/PR/031126/009077', 'SAIBYA SANCTUARY', 'SAIBYA HOMES LLP'),
('PRM/KA/RERA/1251/308/PR/031126/009076', 'KGF ECITY CREST', 'ZAM ZAM BUILDERS AND DEVELOPERS  PRIVATE LIMITED'),
('PRM/KA/RERA/1251/308/PR/031126/009075', 'TAMARIND VILLAS', 'Anil V Reddy and C Kanthamma'),
('PRM/KA/RERA/1251/446/PR/311026/009071', 'SHREE VARI AURA', 'SHREE VARI PROJECTS'),
('PRM/KA/RERA/1251/310/PR/311026/009069', 'HASIRU VISTHARA', 'Hasiru Realty LLP'),
('PRM/KA/RERA/1251/446/PR/311026/009067', 'CANDEUR ICON PHASE II', 'M/s CANDEUR CONSTRUCTIONS'),
('PRM/KA/RERA/1251/446/PR/311026/009066', 'CANDEUR ICON PHASE I', 'M/s CANDEUR CONSTRUCTIONS'),
('PRM/KA/RERA/1251/472/PR/311026/009065', 'Eswar Sripati', 'Eswar Constructions'),
('PRM/KA/RERA/1251/308/PR/301026/009064', 'MANA SKANDA THE RIGHT LIFE T14-18', 'NEOBUILD VENTURES LLP'),
('PRM/KA/RERA/1251/472/PR/301026/009063', 'Trident Saroja Vihar', 'Trident Developers'),
('PRM/KA/RERA/1251/308/PR/301026/009061', 'SATTVA AMRITYA', 'Sattva Resi Private Limited'),
('PRM/KA/RERA/1251/308/PR/301026/009060', 'Sri Nandana Signature', 'Sri Nandana Infra'),
('PRM/KA/RERA/1251/308/PR/301026/009059', 'SRI NANDANA PARADISE', 'SRI NANDANA INFRA'),
('PRM/KA/RERA/1251/308/PR/301026/009058', 'SRI SAI NANDANA ARISE', 'SRI SAI NANDANA BUILDERS'),
('PRM/KA/RERA/1251/308/PR/291026/009054', 'BREEZE AND BLOOM BY ARCHISH INFRA', 'ARCHISH INFRA'),
('PRM/KA/RERA/1251/472/PR/291026/009050', 'DivyaSree Quiet Side', 'DIVYASREE INFRASTRUCTURE PROJECTS PRIVATE LIMITED'),
('PRM/KA/RERA/1251/310/PR/281026/009047', 'ZED WINDSOR', 'ZED ENTERPRISES'),
('PRM/KA/RERA/1251/308/PR/281026/009045', 'MANA SKANDA THE RIGHT LIFE T12A&B', 'NEOBUILD VENTURES LLP'),
('PRM/KA/RERA/1251/308/PR/271026/009042', 'BAVANTICA BY BHAVISHA HOMES', 'BAVISHA DECORS'),
('PRM/KA/RERA/1251/309/PR/271026/009041', 'Stonebridge Grand Maxoria', 'M/s Stonne Bridge Constructions Private Limited'),
('PRM/KA/RERA/1251/308/PR/231026/009037', 'GEOWN OASIS PHASE - 4', 'GEOWN CASPER PROPERTIES PRIVATE LIMITED'),
('PRM/KA/RERA/1251/446/PR/191026/009036', 'Disha Whitehill Towers', 'Disha Whitehill Properties LLP'),
('PRM/KA/RERA/1251/310/PR/191026/009034', 'ELEGANT PARADISE', 'ELEGANT PARADISE'),
('PRM/KA/RERA/1251/310/PR/191026/009033', 'WINDSOR VERDANT', 'FISCHER HOMES LLP'),
('PRM/KA/RERA/1251/446/PR/191026/009030', 'Dwarakamai Apex- 4', 'DWARAKAMAI BUILDERS AND DEVELOPERS PRIVATE LIMITED & CREATION SHELTERS WHITEFIELD LLP'),
('PRM/KA/RERA/1251/309/PR/151026/009026', 'NVG SEATTLE', 'NVG DEVELOPERS PRIVATE LIMITED'),
('PRM/KA/RERA/1251/308/PR/151026/009025', 'PARADISE CREST', 'P.C PROPERTIES & DEVELOPERS'),
('PRM/KA/RERA/1251/310/PR/141026/009024', 'SUKALPA LEGACY', 'SUKALPA PARK VIEW'),
('PRM/KA/RERA/1251/310/PR/141026/009022', 'TULASI RESIDENCY', 'K R MUDDAIAH AND C THULASAMMA'),
('PRM/KA/RERA/1251/308/PR/141026/009019', 'G K SUNRISE GLORIA', 'ANTHONY KIRAN G'),
('PRM/KA/RERA/1251/309/PR/131026/009018', 'DHARA KALPA', 'Dhara Home Spaces'),
('PRM/KA/RERA/1251/308/PR/121026/009011', 'ANANDAA AIRA', 'ANANDAA VENTURES'),
('PRM/KA/RERA/1251/308/PR/121026/009009', 'NVT WHISPERING HUES', 'M/s NVT QUALITY LIFESTYLE VENTURES LLP'),
('PRM/KA/RERA/1251/308/PR/091026/009008', 'SIGNATURE CNR MARVEL', 'SIGNATURE DWELLINGS PRIVATE LIMITED'),
('PRM/KA/RERA/1251/308/PR/091026/009007', 'Urbanize Essencia', 'URBANIZE LAND HOLDINGS PRIVATE LIMITED'),
('PRM/KA/RERA/1251/472/PR/081026/009005', 'J V Green Valley', 'SRINIVASULU G'),
('PRM/KA/RERA/1251/446/PR/071026/009002', 'SILVER HORIZON', 'GREEN EDGE INFRACON'),
('PRM/KA/RERA/1251/308/PR/071026/009001', 'SIDVIN SYMMETRA', 'SIDVIN PROPERTIES'),
('PRM/KA/RERA/1251/310/PR/071026/008999', 'DMR LEGACY', 'N Kariyappa'),
('PRM/KA/RERA/1251/446/PR/071026/008998', 'AMRUTHA MMK LUMINA', 'M/s AMRUTHA CONSTRUCTIONS'),
('PRM/KA/RERA/1251/308/PR/061026/008995', 'MANA SKANDA THE RIGHT LIFE T10 & T11', 'NEOBUILD VENTURES LLP'),
('PRM/KA/RERA/1251/308/PR/061026/008994', 'SKYLINE HAVEN-2', 'SV INFRA HOMES'),
('PRM/KA/RERA/1251/308/PR/300926/008986', 'ABHEE CITY URBAN GLENN PHASE II', 'ABHEE VENTURES PRIVATE LIMITED'),
('PRM/KA/RERA/1251/446/PR/300926/008983', 'CAMELLIA VITAL', 'Camellia Infrastructures'),
('PRM/KA/RERA/1251/308/PR/290926/008977', 'ADITRI TULIPS', 'ADITRI TULIPS'),
('PRM/KA/RERA/1251/472/PR/290926/008976', 'Rosevista Grande', 'M/S. TAAPASI PROPERTIES'),
('PRM/KA/RERA/1251/310/PR/290926/008974', 'Level Up by Livingwalls', 'VDB Infra and Realty Pvt Ltd & Inspira Builders LLP'),
('PRM/KA/RERA/1251/309/PR/280926/008973', 'SHIVA PRASAD ENCLAVE', 'SURYANARAYANA Y N'),
('PRM/KA/RERA/1251/309/PR/280926/008972', 'SRI VAARI RESIDENCY', 'Sri Vaari Sri Gruham'),
('PRM/KA/RERA/1251/446/PR/280926/008971', 'VENKATADRI PARK', 'VENKATADRI DEVELOPERS'),
('PRM/KA/RERA/1251/308/PR/250926/008969', 'SPLENDID EVORA', 'SPLENDID PROPERTIES'),
('PRM/KA/RERA/1251/308/PR/230926/008967', 'DIVINE MEADOWS PHASE 2', 'MAX GLOBAL DEVELOPERS'),
('PRM/KA/RERA/1251/309/PR/220926/008958', 'SRI LAKSHMI VALLABHA VISTA', 'SRI LAKSHMI VALLABHA BUILDERS LLP'),
('PRM/KA/RERA/1251/308/PR/220926/008956', 'PRANA', 'SHREEMANTH DEVELOPERS'),
('PRM/KA/RERA/1251/310/PR/180926/008949', 'VRUKSHA GROVE', 'JAYALAKSHMI EXPORTS AND IMPORTS PRIVATE LIMITED'),
('PRM/KA/RERA/1251/310/PR/180926/008948', 'Provident Equinox 6', 'Provident Housing Limited'),
('PRM/KA/RERA/1251/446/PR/180926/008944', 'SATTVA AANGANE', 'Sattva Resi Private Limited'),
('PRM/KA/RERA/1251/309/PR/150926/008941', 'Prestige Parklane', 'APEX REALTY MANAGEMENT PRIVATE LIMITED'),
('PRM/KA/RERA/1251/310/PR/110926/008940', 'JD SIGNATURE', 'JD DEVELOPERS AND PROMOTERS'),
('PRM/KA/RERA/1251/310/PR/110926/008939', 'BANYAN TREE', 'VENKATESH P SARATHY'),
('PRM/KA/RERA/1251/309/PR/110926/008938', 'MLN Heights', 'Grib awaas builders LLP'),
('PRM/KA/RERA/1251/308/PR/110926/008937', 'M5 ECHELON', 'Mahendra Homes Private Limited'),
('PRM/KA/RERA/1251/309/PR/100926/008931', 'Nikoo Homes 9 Alpine Bhartiya Garden Hill Phase-2', 'Bhartiya Urban Pvt Ltd')
on conflict (rera_no) do nothing;


-- ===== PART 4: owner listings and photos =====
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


-- ===== Check: this should list 8 tables =====
select table_name from information_schema.tables where table_schema = 'public' order by 1;
