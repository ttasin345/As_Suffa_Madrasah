# Setting up the online services

## Quick checklist

Already done (project `ftywzpjdhhmupkgcyrap`):

- ~~Create the Supabase project~~ (step 1)
- ~~Create the tables, rules, courses and first office account~~ (step 2)
- ~~Deploy the `files` function~~ (step 5, first half)
- ~~Put the Project URL and publishable key into the app~~ (step 6, now built in via `lib/config.dart`)

Still for you to do:

1. Run [`supabase/migrations/0007_email_login.sql`](supabase/migrations/0007_email_login.sql) once in the SQL Editor, so people can sign in by email or Google → step 2
2. Turn on sign-in by email code (free, needs a Gmail app password) and by Google (free) → step 3
3. Turn on R2 in Cloudflare (card needed, stays free), then create the bucket and an API token → step 4
4. Add the 4 R2 secrets to the `files` function → step 5, part 3. Until then, uploads and downloads answer "file storage is not set up yet" and everything else works.
5. Phone notifications (free, Firebase) → step 9. Until then, the app works as before and shows news only while it is open.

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
- **Sign-in:** free by email code (sent through your Gmail, up to about 500 emails a day) and by Google. Phone sign-in is free only for Supabase test numbers; real SMS is paid, and the app doesn't need it.

## 1. Create the Supabase project

1. Sign up at <https://supabase.com> and click **New project**.
2. Name it `assuffah`, pick the **Singapore** or **Mumbai** region (closest to Bangladesh), and save the database password somewhere safe.

## 2. Create the tables (one paste)

1. In the project, open **SQL Editor** and click **New query**.
2. Paste the whole of [`supabase/setup_all.sql`](supabase/setup_all.sql) and click **Run**.

This creates every table and access rule, adds both courses with their lessons, and makes the principal's number from the website (01758-112060) the first office account. To use a different number, change `8801758112060` near the end before you run it.

**Already ran it before email sign-in existed?** Paste and run just [`supabase/migrations/0007_email_login.sql`](supabase/migrations/0007_email_login.sql). It is safe to run more than once, and the apps already on phones keep working.

## 3. Turn on sign-in

There are three ways in. Each person still has to be added by the office first (or approved from an admission), with their phone number and, for email or Google, their email.

| Way in | Cost | What people do |
|---|---|---|
| **Google** | Free | Tap **Google দিয়ে প্রবেশ করুন**, pick their Gmail. No code to type. |
| **Email code** | Free | Type their email, get a 6-digit code by email, type it in. |
| **Phone code** | SMS is paid | Only Supabase test numbers work for free. |

People sign in with the email the office saved for them. If someone already signed in one way (say, by phone), their account stays with that way.

### 3a. Email codes

Supabase's built-in email only sends to members of your Supabase team, so connect your own Gmail to send codes to everyone.

1. **Make a Gmail app password.** In your Google account, turn on **2-Step Verification** (<https://myaccount.google.com/signinoptions/two-step-verification>), then open <https://myaccount.google.com/apppasswords>, type the name `Supabase`, and click **Create**. Copy the 16-letter password.
2. **Connect it to Supabase.** Go to **Authentication → Emails → SMTP Settings** (on some dashboards: **Project Settings → Authentication → SMTP**), switch on **Enable custom SMTP**, and fill in:
   - Sender email: your Gmail address. Sender name: `আস-সুফফাহ`
   - Host: `smtp.gmail.com`, Port: `465`
   - Username: your Gmail address. Password: the 16-letter app password
   Click **Save**.
3. **Put the code in the emails.** Still in **Authentication → Emails**, open the **Magic Link** template and replace its body with the text below, then do the same for the **Confirm signup** template (new people get that one the first time). Save each.

   ```html
   <h2>আস-সুফফাহ</h2>
   <p>আপনার প্রবেশ কোড: <strong style="font-size:24px">{{ .Token }}</strong></p>
   <p>কোডটি অ্যাপে লিখুন। আপনি না চাইলে এই ইমেইলটি উপেক্ষা করুন।</p>
   ```

4. **Check the switches.** In **Authentication → Sign In / Providers**, make sure **Allow new users to sign up** is on and **Email** is on (it is by default). New sign-ups only get an account if the office added that email, so leaving this on is safe.
5. **Optional:** **Authentication → Rate Limits** sets how many emails go out per hour (30 by default). Raise it if many students sign in at the same time.

### 3b. Google

1. Open <https://console.cloud.google.com>, create a project (for example `assuffah`), and go to **APIs & Services → OAuth consent screen** (or **Google Auth Platform**). Choose **External**, fill in the app name `আস-সুফফাহ`, your email for support and contact, and save. Under **Audience**, click **Publish app** so anyone with a Google account can sign in, not just test users. Only the basic email and profile are used, so Google doesn't need to review it.
2. Go to **Clients** (or **Credentials → Create credentials → OAuth client ID**), choose **Web application**, and under **Authorized redirect URIs** add exactly:

   ```
   https://ftywzpjdhhmupkgcyrap.supabase.co/auth/v1/callback
   ```

   Click **Create** and copy the **Client ID** and **Client secret**.
3. In Supabase, go to **Authentication → Sign In / Providers → Google**, switch it on, paste the Client ID and Client secret, and save.
4. In **Authentication → URL Configuration → Redirect URLs**, click **Add URL** and add both of these (one for each app):

   ```
   assuffah://login
   assuffah-student://login
   ```

That's all: the apps open Google in the phone's browser, and Google brings them back to the right app. Nothing about the APK signing key is needed.

### 3c. Phone codes (test numbers only, unless you pay for SMS)

1. Go to **Authentication → Sign In / Providers → Phone** and switch it on.
2. **While developing (free):** under *Test phone numbers and OTPs*, add the numbers you test with, each with a fixed code, for example `8801758000000=123456`. Those numbers sign in with that code, and no SMS is sent. Supabase still asks you to pick an SMS provider before it saves; choose Twilio and type any placeholder values, because test numbers never use it.
3. **If you ever want real SMS (paid):** enter real details for an SMS provider (Twilio, Vonage, MessageBird or Textlocal). Each SMS costs a few taka. The app itself doesn't change.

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

1. Sign in with the principal's number (01758-112060, unless you changed it). While developing, add it as a test number in step 3c.
2. **Teachers tab:** add each teacher's name, number and email. They can sign in after that, by Google or an email code.
3. **Batches tab:** create the batches (course, brothers or sisters, teacher). Use **Add class** to set class times and Zoom/Meet links. A class can repeat every week.
4. Teachers then use their own **Lessons** tab to upload recordings and PDFs, and **Homework / Quiz** to set work.
5. Students apply from the sign-in screen (with their email, so they can sign in by Google or email code). The office approves them in the **Admissions** tab and picks their batch. A student the office adds by hand can be given an email too.

A teacher shows up in the batch's teacher list only after they have signed in once.

## 9. Phone notifications (free, Firebase Cloud Messaging)

With this, phones get a notification even when the app is closed: new notices, messages, homework, quizzes, new classes, marks, fee updates, hifz records, a reminder 15 minutes before each class, and (for the office) new admissions and fee payments.

**A. Create the Firebase project (5 minutes, no card needed)**

1. Open [console.firebase.google.com](https://console.firebase.google.com) and sign in with a Google account.
2. Click **Create a project**, name it `as-suffah`, turn **Google Analytics off**, and click **Create project**.

**B. Add the two Android apps**

1. On the project page, click the **Android** icon (or **Add app → Android**).
2. **Android package name:** `com.assuffah.assuffah_lms`. Nickname: `As-Suffah`. Click **Register app**.
3. Click **Download google-services.json**, then **Next**, **Next**, **Continue to console**. You don't need to follow the other steps on those pages.
4. Do it again for the student app: **Add app → Android**, package name `com.assuffah.assuffah_lms.student`, nickname `As-Suffah Student`, and download its `google-services.json` too.
5. Send the downloaded `google-services.json` to Claude (the last one has both apps in it). It only holds public app identifiers, like the Supabase publishable key, so it's safe to share. Claude puts the values into `lib/config.dart`.

   Doing it yourself instead: open **Project settings → General**, and copy into `lib/config.dart` the **Project ID**, **Project number** (as the sender ID), **Web API key**, and each app's **App ID**.

**C. Let Supabase send through Firebase (secret, don't share it)**

1. In Firebase, open the gear icon → **Project settings → Service accounts** and click **Generate new private key**. A `.json` file downloads. This file is a **secret**: don't send it to anyone, including Claude.
2. In Supabase, open **Edge Functions → Secrets**, add a secret named `FIREBASE_SERVICE_ACCOUNT`, and paste the **whole content** of that file as the value (open it with Notepad, select all, copy).

**D. Turn it on in Supabase**

1. Open **SQL Editor**, paste [`supabase/migrations/0005_push.sql`](supabase/migrations/0005_push.sql), and click **Run**. (Claude can do this for you once you say yes.)
2. Open **Edge Functions → Deploy a new function → Via editor**, name it `push`, paste [`supabase/functions/push/index.ts`](supabase/functions/push/index.ts), and click **Deploy**.
3. In the `push` function's **Details** (or settings), switch **Verify JWT** / **Enforce JWT verification** **off** and save. The function only sends notifications the database has already queued, so it needs no sign-in.

**E. Try it**

Install the new app build, sign in, and tap **Allow** when it asks about notifications. Close the app, then send that account a message from another account. The notification should arrive within a few seconds.

If nothing arrives: in Supabase, open **Edge Functions → push → Logs**. "Firebase is not set up yet" means the secret from part C is missing.

