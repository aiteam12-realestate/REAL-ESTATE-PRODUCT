# Supabase setup (about 5 minutes)

1. Create a project at supabase.com.
2. SQL Editor: run `schema.sql`, then `seed.sql`.
3. For a class demo without real sign-in, also run the commented "demo mode" policies at the bottom of `schema.sql`.
4. In `index.html`, paste your Project URL and anon key into `SUPABASE_URL` and `SUPABASE_ANON_KEY` (Project Settings > API).

Leave both empty and the site works fully in the browser.

Synced to the database: visit requests (and their Accepted/Declined status), listing reports, hidden listings.
Not synced yet: user-added listings and saved homes (these need real Supabase Auth).
