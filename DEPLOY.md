# Deploying Innovation Check-ins as a public link

This folder is the public version of the app: a static website (HTML, CSS and JavaScript) plus a
Supabase database. Anyone with the link can submit and browse check-ins. Nobody needs to log in.
Both services are free for a project this size.

| File | What it is |
| --- | --- |
| `index.html` | The app (same form and team board as the Claude version) |
| `claude-shim.js` | Connects the app to Supabase instead of Claude's database |
| `config.js` | **The one file you edit:** your Supabase URL and public key |
| `supabase.js` | The Supabase JavaScript library (v2.118.0), bundled so the app needs no CDN |
| `supabase/schema.sql` | Creates the table and its access rules. Run it once. |
| `supabase/seed-sample-data.sql` | Optional: the 6 sample check-ins, for screenshots |

## 1. Create the database (Supabase, about 5 minutes)

1. Sign up at https://supabase.com (Continue with GitHub is easiest) and click **New project**.
   Pick any name, set a database password (save it somewhere), and choose a region near you.
2. When the project is ready, open **SQL Editor**, then **New query**. Paste all of
   `supabase/schema.sql` and click **Run**. It should say "Success. No rows returned".
3. Optional: do the same with `supabase/seed-sample-data.sql` to load the sample check-ins.
4. Open **Project Settings**. Copy the **Project URL** (under Data API) and the **publishable** key
   (under API Keys, starts with `sb_publishable_`; older projects call it the anon public key).
   Never use the secret / `service_role` key in a website.
5. Put both values into `config.js`, replacing the two `YOUR_...` placeholders.

## 2. Put the site online (Vercel)

**Option A: GitHub + Vercel (recommended, and it updates automatically on every change)**
1. Create a new, empty GitHub repository (for example `innovation-checkins`) and upload the
   contents of this folder to it (GitHub's "uploading an existing file" link works fine).
2. Sign up at https://vercel.com with GitHub, click **Add New**, then **Project**, and import
   that repository.
3. Leave every setting at its default (Framework preset: Other, no build command) and click
   **Deploy**. About 30 seconds later you get a link like `https://innovation-checkins.vercel.app`.

**Option B: no GitHub.** Go to https://app.netlify.com/drop and drag this folder onto the page.
You get a public link immediately.

## 3. Check it works
Open the link in two different browsers (or a phone and a laptop). Submit a check-in in one and
reload the Team board in the other. It should appear in both, and still be there after a reload.

## How access works (good to mention in the write-up)
- **Reading:** anyone can read every check-in.
- **Writing:** the database refuses direct writes. Saving goes through a database function,
  `save_checkin`, which checks the record's shape and size.
- **Editing your own entry:** each browser creates a random secret the first time it submits.
  The database stores only a SHA-256 hash of that secret, which the public can't read. Only the
  browser holding the secret can update or delete that check-in.
- **Limits:** a check-in is capped at about 64 KB and 25 tools. There is no login, so anyone with
  the link can submit. That's expected for this assignment.

## Removing the sample data later
In Supabase, open the SQL Editor and run:
`delete from public.checkins where id like '%\_sample-%';`
