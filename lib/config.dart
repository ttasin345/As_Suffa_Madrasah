import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart' show appFlavor;

/// Connection settings. The app connects to the madrasah's Supabase project by
/// default. To try another project, or demo mode with sample data, override them:
///
///   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///               --dart-define=SUPABASE_KEY=sb_publishable_xxxx
///   flutter run --dart-define=SUPABASE_URL= --dart-define=SUPABASE_KEY=   # demo mode
///
/// The publishable (anon) key is safe to put in the app: the database access rules decide
/// what each signed-in person can see.
class Config {
  /// True in the students' app (built with `--flavor student`). It only lets students
  /// sign in and leaves out the teacher and office screens.
  static bool get studentApp => appFlavor == 'student';

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ftywzpjdhhmupkgcyrap.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_1iagh61BS734o6neL0JHkg_6rloRPqe',
  );

  static bool get hasBackend => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Where Google sends people back after they choose their account. Each app
  /// has its own address (set in android/app/build.gradle.kts), so the right
  /// app opens when both are installed. Both must be listed in Supabase under
  /// Authentication > URL Configuration > Redirect URLs (see SETUP.md).
  static String get authRedirect => studentApp ? 'assuffah-student://login' : 'assuffah://login';

  // ---------- phone notifications (Firebase Cloud Messaging) ----------
  //
  // Copy these from Firebase console > Project settings > General > Your apps
  // (see SETUP.md, "Phone notifications"). They are public app identifiers,
  // like the Supabase publishable key, so they are safe to keep here.
  // Leave them empty and the app simply runs without phone notifications.

  /// "Web API key" (starts with AIza).
  static const firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: 'AIzaSyCcyf3kQhFw4nlAbVJFsp81XjSQEU8BqtY',
  );

  /// "Project ID", e.g. as-suffah-12345.
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'as-suffa-academy',
  );

  /// "Project number" (Sender ID), digits only.
  static const firebaseSenderId = String.fromEnvironment(
    'FIREBASE_SENDER_ID',
    defaultValue: '160332208651',
  );

  /// "App ID" of the Android app com.assuffah.assuffah_lms, like 1:1234:android:abcd.
  static const firebaseAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '1:160332208651:android:cfe8898dec8fec8a87050e',
  );

  /// "App ID" of the student-only app com.assuffah.assuffah_lms.student.
  static const firebaseStudentAppId = String.fromEnvironment(
    'FIREBASE_STUDENT_APP_ID',
    defaultValue: '1:160332208651:android:c64424f6b4e0fb1087050e',
  );

  /// Null until Firebase is set up for the app being built.
  static FirebaseOptions? get firebaseOptions {
    final appId = studentApp ? firebaseStudentAppId : firebaseAppId;
    if (firebaseApiKey.isEmpty || firebaseProjectId.isEmpty || firebaseSenderId.isEmpty || appId.isEmpty) {
      return null;
    }
    return FirebaseOptions(
      apiKey: firebaseApiKey,
      appId: appId,
      messagingSenderId: firebaseSenderId,
      projectId: firebaseProjectId,
    );
  }
}

/// Turns a Bangladeshi number as people type it (01712345678, +880 1712-345678)
/// into the form Supabase stores: 8801712345678.
String normalizePhone(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('01') && digits.length == 11) digits = '88$digits';
  return digits;
}

/// Emails are compared in lower case, without spaces around them.
String normalizeEmail(String input) => input.trim().toLowerCase();

/// A rough check that catches typing mistakes, not a full validation.
bool isValidEmail(String input) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizeEmail(input));
