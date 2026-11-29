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
| `admin.html` | The admin page: sign in, delete check-ins, manage departments and teams |
| `supabase/schema.sql` | Creates the table and its access rules. Run it once. |
| `supabase/admin.sql` | Adds departments/teams tables and admin rules. Run it once, after schema.sql. |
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

## 4. Set up the admin page (about 3 minutes)
The admin page is at `/admin.html` on your site (there's also a small **Admin** link at the bottom
of the main page).
1. In Supabase, open **SQL Editor**, then **New query**. Paste all of `supabase/admin.sql` and click
   **Run**. It creates the departments and teams lists (pre-filled with the current 12 departments)
   and the admin rules. Notices like "policy ... does not exist, skipping" are normal.
2. Open **Authentication**, then **Users**, then **Add user**, then **Create new user**. Enter your
   email and a strong password, and tick **Auto Confirm User**.
3. Back in the SQL Editor, run this with your email:
   `insert into public.admins (user_id, email) select id, email from auth.users where email = 'you@example.com';`
4. Recommended: **Authentication**, then **Sign In / Providers**, and turn off **Allow new users to sign up**.
5. Open `/admin.html` on your site and sign in.

## How access works (good to mention in the write-up)
- **Reading:** anyone can read every check-in.
- **Writing:** the database refuses direct writes. Saving goes through a database function,
  `save_checkin`, which checks the record's shape and size.
- **Editing your own entry:** each browser creates a random secret the first time it submits.
  The database stores only a SHA-256 hash of that secret, which the public can't read. Only the
  browser holding the secret can update or delete that check-in.
- **Admins:** sign in with Supabase Auth (email + password over HTTPS; Supabase stores only a
  salted bcrypt hash of the password and gives the browser a signed, expiring token). The database
  itself checks that token: only accounts listed in `public.admins` can delete check-ins or change
  departments and teams, so knowing the admin page's address doesn't let anyone in. The admin list
  can only be changed from the Supabase dashboard. The admin session ends when the tab is closed.
- **Limits:** a check-in is capped at about 64 KB and 25 tools. There is no login, so anyone with
  the link can submit. That's expected for this assignment.

## Removing the sample data later
In Supabase, open the SQL Editor and run:
`delete from public.checkins where id like '%\_sample-%';`
