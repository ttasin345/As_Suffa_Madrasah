# Setting up the online services

## Quick checklist

Already done (project `ftywzpjdhhmupkgcyrap`):

- ~~Create the Supabase project~~ (step 1)
- ~~Create the tables, rules, courses and first office account~~ (step 2)
- ~~Deploy the `files` function~~ (step 5, first half)
- ~~Put the Project URL and publishable key into the app~~ (step 6, now built in via `lib/config.dart`)

Still for you to do:

1. Turn on Phone sign-in and add test numbers (free) → step 3
2. Turn on R2 in Cloudflare (card needed, stays free), then create the bucket and an API token → step 4
3. Add the 4 R2 secrets to the `files` function → step 5, part 3. Until then, uploads and downloads answer "file storage is not set up yet" and everything else works.

Everything else (tables, rules, courses, the first office account, and all the app screens) is already done.

The app uses two services:

- **Supabase** stores accounts, courses, homework, marks, messages, fees and admissions.
- **Cloudflare R2** stores the large files: class recordings, PDF notes and recitation recordings.

Until both are set up, the app runs in **demo mode** with sample data.

> Never paste a **secret** key (Supabase `service_role` / secret key, or the R2 secret access key) into a chat or into the app. Those go only into the Supabase dashboard, as described below.

## What it costs while developing

Nothing, if you stay within the free limits:

- **Supabase free plan:** 500 MB database, 50,000 monthly users and 500,000 Edge Function calls a month. A free project pauses after a week with no use. Click **Restore** in the dashboard to wake it.
- **Cloudflare R2 free tier:** 10 GB of storage, 1 million uploads and 10 million downloads a month, and no fee for downloads.
- **Sign-in:** free with Supabase test phone numbers (step 3). Real SMS is the only paid part, and it can wait until launch.

## 1. Create the Supabase project

1. Sign up at <https://supabase.com> and click **New project**.
2. Name it `assuffah`, pick the **Singapore** or **Mumbai** region (closest to Bangladesh), and save the database password somewhere safe.

## 2. Create the tables (one paste)

1. In the project, open **SQL Editor** and click **New query**.
2. Paste the whole of [`supabase/setup_all.sql`](supabase/setup_all.sql) and click **Run**.

This creates every table and access rule, adds both courses with their lessons, and makes the principal's number from the website (01758-112060) the first office account. To use a different number, change `8801758112060` near the end before you run it.

## 3. Turn on phone sign-in (free while developing)

1. Go to **Authentication → Sign In / Providers → Phone** and switch it on.
2. **While developing (free):** under *Test phone numbers and OTPs*, add the numbers you test with, each with a fixed code, for example `8801758000000=123456`. Those numbers sign in with that code, and no SMS is sent. Supabase still asks you to pick an SMS provider before it saves; choose Twilio and type any placeholder values, because test numbers never use it.
3. **When you go live (paid):** enter real details for an SMS provider (Twilio, Vonage, MessageBird or Textlocal). Each SMS costs a few taka. The app itself doesn't change.

## 4. Create the Cloudflare R2 bucket

R2 is free up to 10 GB of files and has no download fees. Cloudflare asks for a card to turn R2 on, but it charges nothing while you stay under the free limits.

1. In the Cloudflare dashboard, open **R2 Object Storage** and click **Create bucket**. Name it `assuffah-files`.
2. Go to **R2 → Manage API tokens → Create API token**, choose **Object Read & Write**, and limit it to the `assuffah-files` bucket.
3. Keep this page open. You need the **Account ID**, **Access Key ID** and **Secret Access Key** in the next step.

## 5. Add the file helper to Supabase

1. In Supabase, open **Edge Functions → Deploy a new function → Via editor**.
2. Name it `files`, paste the contents of [`supabase/functions/files/index.ts`](supabase/functions/files/index.ts), and click **Deploy**.
3. Open **Edge Functions → Secrets** and add these four:
   - `R2_ACCOUNT_ID`: your Cloudflare account ID
   - `R2_ACCESS_KEY_ID`: from step 4
   - `R2_SECRET_ACCESS_KEY`: from step 4
   - `R2_BUCKET`: `assuffah-files`

## 6. Give the app its two public settings

In Supabase, open **Project Settings → API Keys** and copy:

- the **Project URL** (`https://xxxx.supabase.co`)
- the **publishable** key (`sb_publishable_...`), or the legacy **anon** key

These two are safe to share, because the database rules decide what each person can see. Send them to Claude, or build the app yourself with:

```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
            --dart-define=SUPABASE_KEY=sb_publishable_xxxx
```

## 7. Allow the web version to upload files (only if you use the browser version)

In Cloudflare, open **R2 → assuffah-files → Settings → CORS policy**, click **Add CORS policy**, and paste:

```json
[{ "AllowedOrigins": ["*"], "AllowedMethods": ["GET", "PUT"], "AllowedHeaders": ["*"], "MaxAgeSeconds": 3600 }]
```

The phone and PC apps don't need this.

## 8. First sign-in, then everything else happens in the app

1. Sign in with the principal's number (01758-112060, unless you changed it). While developing, add it as a test number in step 3.
2. **Teachers tab:** add each teacher's name and number. They can sign in after that.
3. **Batches tab:** create the batches (course, brothers or sisters, teacher). Use **Add class** to set class times and Zoom/Meet links. A class can repeat every week.
4. Teachers then use their own **Lessons** tab to upload recordings and PDFs, and **Homework / Quiz** to set work.
5. Students apply from the sign-in screen. The office approves them in the **Admissions** tab and picks their batch.

A teacher shows up in the batch's teacher list only after they have signed in once.
