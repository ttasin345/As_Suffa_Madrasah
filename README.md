# As-Suffah Online Madrasa app

A learning app for As-Suffah Online Madrasa students, teachers and the office, written in Bangla. Its features follow Moodle's model.
It is built with Flutter, so the same code runs on Android, iPhone, Windows, Mac and the web.

## What works now (with sample data)

**Students**
- Sign in with a phone number. A demo list also lets you try the app as any role.
- Apply for admission from the app (this replaces the Google Form).
- Home: upcoming live classes with a "Join" button, homework still due, and notices.
- Courses: each course is split into semesters/stages and lessons, with recordings and PDF notes.
- Homework: record a Quran recitation or write an answer, then submit it.
- Quizzes: multiple choice, marked straight away.
- Results: homework marks with teacher comments, quiz scores, and attendance.
- Messages with their teacher.
- Fees: report a bKash / Nagad / Rocket payment with its TrxID and see whether it was confirmed.

**Teachers**
- Their batches and upcoming classes, where they can change the Zoom/Meet link and take attendance.
- Set homework (recitation or written), listen to and mark submissions, and leave feedback.
- Post notices to their batch, and message students.

**Admin (principal / office)**
- Approve or reject admissions and place each new student in a batch (brothers' and sisters' batches are separate).
- Confirm or reject reported fee payments.
- See batches, their teachers and their students.

## Not done yet

- An online backend (planned: Supabase). Right now all data is sample data held on the device, and it resets when the app restarts.
- Real SMS-code sign in.
- Real microphone recording and audio playback. The record button is a placeholder for now.
- Push notifications for class reminders.
- Certificates, forums, payments inside the app, and a parent view.

## Running it (for developers)

```bash
flutter pub get
flutter run            # on a connected phone or emulator
flutter run -d chrome  # in a browser
flutter test
```

## Code layout

- `lib/models/`: data types (course, semester, lesson, batch, class, homework, quiz, fee, admission)
- `lib/data/`: `AppState` (all data and actions) and the sample data
- `lib/screens/student`, `teacher`, `admin`: the screens for each role
- `lib/widgets/common.dart`: shared widgets and Bangla number/date formatting
