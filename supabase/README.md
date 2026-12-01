# Supabase setup (about 5 minutes)

1. Create a project at supabase.com.
2. SQL Editor: run `setup-all.sql` (tables, permissions, sample homes, photo storage). Or run `schema.sql`, `grants.sql`, `seed.sql` and `listings.sql` in that order.
3. For a class demo without real sign-in, also run the commented "demo mode" policies at the bottom of `schema.sql`.
4. In `index.html`, paste your Project URL and anon key into `SUPABASE_URL` and `SUPABASE_ANON_KEY` (Project Settings > API).

5. Authentication > Providers: keep **Email** on. For a quick demo, turn **Confirm email** off (Authentication > Sign In / Providers > Email) so new accounts can sign in at once.
6. Make yourself admin: after creating your account on the site, run in the SQL Editor:
   `update profiles set role = 'admin' where id = (select id from auth.users where email = 'you@example.com');`
7. To let an owner account see requests for the sample homes:
   `update properties set owner_id = (select id from auth.users where email = 'owner@example.com') where is_sample;`

Already ran an older `schema.sql`? Run `auth.sql` once to upgrade it.

Leave both empty and the site works fully in the browser.

Signing in: email + password through Supabase Auth. People choose Buyer or Owner when they create an account; admins are set in SQL.
Synced to the database: visit requests (and their Accepted/Declined status), saved homes, listing reports, hidden listings.
Owner listings: a signed-in Owner account publishes to the database and photos go to Supabase Storage (run `listings.sql` once). Everyone sees them.

More sample homes: run `seed-more.sql` once after `seed.sql` (30 homes, ids 9 to 38, across 12 cities).
Without it the site still shows them, but visit requests on those homes stay in the browser only.

Star ratings: run `ratings.sql` once so signed-in people's ratings are saved to the database. The 38 sample homes show demo ratings, labelled as samples on each home's page.
