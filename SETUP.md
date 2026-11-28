# Setting up the online services

The app uses two services:

- **Supabase** stores accounts, courses, homework, marks, messages, fees and admissions.
- **Cloudflare R2** stores the large files: class recordings, PDF notes and recitation recordings.

Until both are set up, the app runs in **demo mode** with sample data.

> Never paste a **secret** key (Supabase `service_role` / secret key, or the R2 secret access key) into a chat or into the app. Those go only into the Supabase dashboard, as described below.

## 1. Create the Supabase project

1. Sign up at <https://supabase.com> and click **New project**.
2. Name it `assuffah`, pick the **Singapore** or **Mumbai** region (closest to Bangladesh), and save the database password somewhere safe.

## 2. Create the tables

1. In the project, open **SQL Editor** and click **New query**.
2. Paste the whole of [`supabase/migrations/0001_init.sql`](supabase/migrations/0001_init.sql) and click **Run**.
3. Open [`supabase/seed.sql`](supabase/seed.sql). On its last lines, replace `8801XXXXXXXXX` with the principal's mobile number (start with 880 and drop the first 0, for example `8801758000000`).
4. Paste it into a new query and click **Run**. This adds both courses and the first office account.

## 3. Turn on phone sign-in

1. Go to **Authentication → Sign In / Providers → Phone** and switch it on.
2. Choose an SMS provider (Twilio, Vonage, MessageBird or Textlocal) and enter its details. Each SMS costs a few taka.
3. **For testing without paying for SMS:** in the same place, under *Test phone numbers and OTPs*, add entries such as `8801758000000=123456`. That number can then sign in with code `123456`.

## 4. Create the Cloudflare R2 bucket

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

## 7. Add teachers and batches (for now, in the dashboard)

The app has no screens for these yet. Until it does, use **Table Editor** in Supabase:

- **allowed_people**: add one row per teacher (`phone`, `name`, `role` = `teacher`). They can then sign in.
- **batches**: add one row per batch (`name`, `course_id` = `quran` or `alema`, `gender` = `brothers` or `sisters`, `teacher_id` = the teacher's id from **profiles** after they first sign in).
- **class_sessions**: add the class times and Zoom/Meet links.

Students need no manual setup. They apply in the app, the office approves them in the app, and they can then sign in with their phone.
