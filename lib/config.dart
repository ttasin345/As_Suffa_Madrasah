/// Connection settings, passed in at build time:
///
///   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///               --dart-define=SUPABASE_KEY=sb_publishable_xxxx
///
/// When they are missing the app runs in demo mode with sample data.
/// The publishable (anon) key is safe to put in the app: the database access rules decide
/// what each signed-in person can see.
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_KEY');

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
