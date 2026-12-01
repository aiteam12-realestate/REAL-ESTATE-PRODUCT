-- Star ratings: one rating per person per home. Run once in the Supabase SQL Editor.
create table if not exists ratings (
  user_id     uuid not null references profiles(id) on delete cascade,
  property_id uuid not null references properties(id) on delete cascade,
  stars       smallint not null check (stars between 1 and 5),
  created_at  timestamptz not null default now(),
  primary key (user_id, property_id)
);
alter table ratings enable row level security;
create policy "own ratings"  on ratings for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "read ratings" on ratings for select using (true);
grant select on ratings to anon, authenticated;
grant insert, update, delete on ratings to authenticated;
