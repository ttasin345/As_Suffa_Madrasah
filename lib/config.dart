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
}

/// Turns a Bangladeshi number as people type it (01712345678, +880 1712-345678)
/// into the form Supabase stores: 8801712345678.
String normalizePhone(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('01') && digits.length == 11) digits = '88$digits';
  return digits;
}
