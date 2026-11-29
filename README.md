# As-Suffah Online Madrasa app

A learning app for As-Suffah Online Madrasa students, teachers and the office, written in Bangla. Its features follow Moodle's model.
It is built with Flutter, so the same code runs on Android, iPhone, Windows, Mac and the web.

## Two apps

The same code builds two Android apps, which can sit side by side on one phone:

- **আস-সুফফাহ** (`--flavor full`): the main app for students, teachers and the office.
- **আস-সুফফাহ শিক্ষার্থী** (`--flavor student`): the students' app. Only students can sign in; a teacher or office number is turned away with a note to use the main app. It has everything in the Students list below, plus a profile page (batches, teachers, hifz, badges, leaderboard, fees, sign out).

Each GitHub build makes both: `as-suffah-app` and `as-suffah-student-app` under the run's Artifacts.

## What works now (with sample data)

**Everyone**
- Live updates: new messages, notices, marks and hifz records appear on their own, with a pop-up note when something new arrives. Pull down on any page to refresh.
- A notification bell with an unread count, and unread badges on the Messages tab and on each conversation.
- Phone notifications on Android, even when the app is closed: notices, messages, homework, quizzes, new classes, marks, fee updates, hifz records, and a reminder 15 minutes before each class. Teachers hear about new submissions, and the office about admissions and fee payments. Needs the free Firebase setup in [SETUP.md](SETUP.md), step 9.
- Class countdowns ("১২ মিনিট পর") and a red "এখন চলছে" (live now) label, plus a banner on the student's home page while their class is on.

**Students**
- Sign in with a one-time code sent by email, with a Google account, or with a phone number. A demo list also lets you try the app as any role.
- Apply for admission from the app (this replaces the Google Form).
- Home: upcoming live classes with a "Join" button, homework still due, and notices.
- Courses: each course is split into semesters/stages and lessons, with recordings and PDF notes.
- Homework: record a Quran recitation with the microphone (and listen back first) or write an answer, then submit it.
- Quizzes: multiple choice, marked straight away.
- Results: homework marks with teacher comments, quiz scores, and attendance. Late homework is marked "সময় শেষ", and each quiz can be taken once.
- Messages with their teachers and the office.
- Badges (first sabaq, 7- and 30-day streaks, complete surahs, Amma para, full quiz marks and more), with a celebration when a new one is earned. Each batch also has a weekly hifz leaderboard.
- Hifz: see how much of the Quran they have memorised, para by para, and the teacher's notes on each day's reading.
- Fees: report a bKash / Nagad / Rocket payment with its TrxID and see whether it was confirmed. The month is picked from a list and the amount is filled in from the course fee, and the page says whether this month's fee is paid.

**Teachers**
- Their batches and upcoming classes, where they can change the Zoom/Meet link and take attendance.
- Classes from the last 14 days, with a reminder for any class whose attendance hasn't been taken. Attendance starts with everyone ticked, has "everyone present / absent" buttons, and is saved for the whole class at once.
- Schedule classes (one-off or weekly), set homework (with its full marks and exact due time) and multiple-choice quizzes, listen to recitations, mark them and leave feedback. Late submissions are labelled. Homework and quizzes can be deleted.
- Upload lesson recordings and PDF notes, and add lessons.
- Post notices to one batch or all their batches, and message any student in their batches or the office.
- Tap a batch to see its students with their attendance and homework, and tap a student for their full page (attendance %, homework and quiz marks, hifz) with a button to message them.
- Hifz tracker: write each student's daily sabaq (new portion), sabqi and manzil (revision) by surah and ayah, with a grade, mistakes and a note. The app works out each student's progress (ayahs, paras and surahs memorised, this week's new ayahs, streak).

**Admin (principal / office)**
- A home page with what needs doing (admissions, payments to check, this month's unpaid fees, classes with no attendance) and today's classes.
- A Students tab: search, filter by batch, and open any student's page. Add a student by hand (they join the batch at their first sign-in), add them to another batch, move them, or take them out of a batch.
- Monthly fees: pick a month and see who has paid, who is waiting for checking, who paid part, and who hasn't paid, with the total collected.
- Approve or reject admissions and place each new student in a batch (brothers' and sisters' batches are separate).
- Confirm or reject reported fee payments, and record a fee paid in cash from the student's page (needs `0006_office.sql`).
- See every student's hifz progress (from the book icon, or by tapping a student in a batch).
- Add teachers and office staff, create batches, assign teachers, and schedule classes.
- Post notices to everyone or to one batch, and message anyone.

## Online services

The app saves its data in **Supabase**, and its files (recordings, PDF notes) in **Cloudflare R2**. Follow [SETUP.md](SETUP.md) to create both. Until then the app runs in demo mode with sample data.

- `supabase/migrations/0001_init.sql`: tables and access rules. Students see only their own batches, marks and fees, and they can't read quiz answers or mark their own work.
- `supabase/migrations/0003_hifz.sql`: the hifz record table. Teachers write records for students in their batches, and students can only read their own.
- `supabase/migrations/0004_live.sql`: switches on live updates for the app's tables, and adds the weekly hifz leaderboard.
- `supabase/migrations/0005_push.sql`: decides who gets a phone notification for what, queues it, and sends class reminders every 5 minutes.
- `supabase/migrations/0006_office.sql`: lets the office record a fee paid in cash (confirmed straight away, and the student is told), and refuses a second attempt at the same quiz.
- `supabase/migrations/0007_email_login.sql`: sign in with an email code or a Google account as well as a phone number. The office can give each person an email; whoever proves they own it gets that person's account.
- `supabase/seed.sql`: the two courses from the website, and the first office account.
- `supabase/functions/files`: hands out short-lived upload and download links for R2.
- `supabase/functions/push`: sends the queued phone notifications through Firebase Cloud Messaging.
- `supabase/tests`: checks the access rules on a local Postgres.

## Not done yet

- Phone notifications on iPhone and in the browser (Android only for now).
- Very large class videos: they are uploaded in one piece, so a long video can fail on a slow connection.
- Certificates, forums, payments inside the app, and a parent view.

## Running it (for developers)

```bash
flutter pub get
flutter run --flavor full      # on a connected Android phone or emulator
flutter run --flavor student   # the students' app
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...   # online
flutter run -d chrome  # in a browser
flutter test
```

## Code layout

- `lib/models/`: data types (course, semester, lesson, batch, class, homework, quiz, fee, admission)
- `lib/data/`: `AppState` (all data and actions), `Backend` (Supabase calls) and the sample data
- `lib/screens/student`, `teacher`, `admin`: the screens for each role
- `lib/widgets/common.dart`: shared widgets and Bangla number/date formatting
