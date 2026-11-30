-- Run this ONLY if you already ran an older schema.sql before sign-in was added.
-- (A fresh project that ran the current schema.sql does not need it.)
create or replace function my_role() returns user_role
language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid();
$$;
drop policy if exists "update own profile" on profiles;
create policy "update own profile" on profiles for update
  using (id = auth.uid()) with check (id = auth.uid() and role = my_role());

create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := coalesce(new.raw_user_meta_data->>'role', 'buyer');
begin
  if r not in ('buyer','owner') then r := 'buyer'; end if;
  insert into profiles (id, full_name, role)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''), r::user_role)
  on conflict do nothing;
  return new;
end $$;

-- Make someone an admin (replace the email):
--   update profiles set role = 'admin' where id = (select id from auth.users where email = 'you@example.com');
-- Give an owner the sample listings so their dashboard shows requests (replace the email):
--   update properties set owner_id = (select id from auth.users where email = 'owner@example.com') where is_sample;
