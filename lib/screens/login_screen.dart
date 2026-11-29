import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Sign in with a one-time code sent by email or SMS, or with a Google account.
///
/// In demo mode (no server set up) the code step is skipped and a list of
/// sample people lets anyone try the app as a student, teacher or admin.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

/// How the person gets their one-time code.
enum SignInMethod { email, phone }

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  // Email first: SMS needs a paid provider, email codes are free.
  SignInMethod _method = SignInMethod.email;
  bool _codeSent = false;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _startOver() => setState(() {
        _codeSent = false;
        _code.clear();
      });

  /// Demo mode: sign in as whoever has that number or email.
  void _demoSignIn(AppState state, bool Function(AppUser u) matches) {
    final match = state.users.where(matches);
    if (match.isEmpty) {
      _say('এই ${_method == SignInMethod.email ? 'ইমেইলে' : 'নম্বরে'} কোনো অ্যাকাউন্ট পাওয়া যায়নি। নতুন হলে ভর্তির আবেদন করুন।');
    } else if (state.studentApp && match.first.role != UserRole.student) {
      _say(AppState.staffInStudentApp);
    } else {
      state.signInAs(match.first);
    }
  }

  Future<void> _continue() async {
    final state = AppScope.of(context);
    final byEmail = _method == SignInMethod.email;
    final email = normalizeEmail(_email.text);
    final phone = normalizePhone(_phone.text);
    if (byEmail && !isValidEmail(email)) {
      _say('সঠিক ইমেইল দিন');
      return;
    }
    if (!byEmail && phone.length < 12) {
      _say('সঠিক মোবাইল নম্বর দিন');
      return;
    }

    if (state.isDemo) {
      _demoSignIn(state, byEmail ? (u) => u.email == email : (u) => normalizePhone(u.phone) == phone);
      return;
    }

    if (!_codeSent) {
      final sent = byEmail ? await state.sendEmailCode(email) : await state.sendCode(phone);
      if (sent && mounted) {
        setState(() => _codeSent = true);
        _say(byEmail ? 'আপনার ইমেইলে একটি কোড পাঠানো হয়েছে (স্প্যাম ফোল্ডারও দেখুন)' : 'আপনার নম্বরে একটি কোড পাঠানো হয়েছে');
      }
      return;
    }
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (code.length < 4) {
      _say(byEmail ? 'ইমেইলে পাওয়া কোডটি লিখুন' : 'এসএমএস-এ পাওয়া কোডটি লিখুন');
      return;
    }
    final ok = byEmail ? await state.verifyEmailCode(email, code) : await state.verifyCode(phone, code);
    // The code was right but the office has not added them: let them try another way.
    if (!ok && mounted && state.turnedAway) _startOver();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final byEmail = _method == SignInMethod.email;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Icon(Icons.menu_book_rounded, size: 64, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text('আস-সুফফাহ অনলাইন মাদ্রাসা',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(state.studentApp ? 'শিক্ষার্থীদের অ্যাপ' : 'ইলমে দ্বীন শিক্ষার অনলাইন শিক্ষাঙ্গন',
                    textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 32),
                if (!state.isDemo) ...[
                  OutlinedButton.icon(
                    key: const Key('google-sign-in'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: state.loading ? null : state.signInWithGoogle,
                    icon: const Text('G', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                    label: const Text('Google দিয়ে প্রবেশ করুন'),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('অথবা কোড দিয়ে', style: theme.textTheme.labelMedium),
                    ),
                    const Expanded(child: Divider()),
                  ]),
                  const SizedBox(height: 16),
                ],
                SegmentedButton<SignInMethod>(
                  segments: const [
                    ButtonSegment(value: SignInMethod.email, label: Text('ইমেইল'), icon: Icon(Icons.email_outlined)),
                    ButtonSegment(value: SignInMethod.phone, label: Text('মোবাইল'), icon: Icon(Icons.phone)),
                  ],
                  selected: {_method},
                  onSelectionChanged: _codeSent ? null : (v) => setState(() => _method = v.first),
                ),
                const SizedBox(height: 16),
                if (byEmail)
                  TextField(
                    key: const Key('email-field'),
                    controller: _email,
                    enabled: !_codeSent,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'ইমেইল',
                      hintText: 'example@gmail.com',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  )
                else
                  TextField(
                    key: const Key('phone-field'),
                    controller: _phone,
                    enabled: !_codeSent,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'মোবাইল নম্বর',
                      hintText: '01XXXXXXXXX',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.phone),
                    ),
                  ),
                if (_codeSent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('code-field'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: byEmail ? 'ইমেইলে পাওয়া কোড' : 'এসএমএস কোড',
                      border: const OutlineInputBorder(),
                      prefixIcon: Icon(byEmail ? Icons.mark_email_read_outlined : Icons.sms_outlined),
                    ),
                  ),
                  TextButton(
                    onPressed: _startOver,
                    child: Text(byEmail ? 'ইমেইল বদলান' : 'নম্বর বদলান'),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.loading ? null : _continue,
                  child: Text(state.isDemo
                      ? 'প্রবেশ করুন'
                      : _codeSent
                          ? 'যাচাই করে প্রবেশ করুন'
                          : 'কোড পাঠান'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AdmissionScreen())),
                  child: const Text('নতুন? ভর্তির আবেদন করুন'),
                ),
                if (state.isDemo) ...[
                  const SizedBox(height: 32),
                  const Divider(),
                  Text('ডেমো: যেকোনো একজন হিসেবে দেখুন',
                      textAlign: TextAlign.center, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  for (final u in state.users.where((u) =>
                      const ['s1', 's2', 't1', 't2', 'ad1'].contains(u.id) &&
                      (!state.studentApp || u.role == UserRole.student)))
                    ListTile(
                      leading: Icon(switch (u.role) {
                        UserRole.student => Icons.school_outlined,
                        UserRole.teacher => Icons.co_present_outlined,
                        UserRole.admin => Icons.admin_panel_settings_outlined,
                      }),
                      title: Text(u.name),
                      subtitle: Text(roleLabel(u.role)),
                      onTap: () => state.signInAs(u),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Admission request form. Replaces the Google Form on the website.
class AdmissionScreen extends StatefulWidget {
  const AdmissionScreen({super.key});

  @override
  State<AdmissionScreen> createState() => _AdmissionScreenState();
}

class _AdmissionScreenState extends State<AdmissionScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  String _courseId = 'quran';
  BatchGender _gender = BatchGender.brothers;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ভর্তির আবেদন')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'নাম', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল নম্বর', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
            key: const Key('admission-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'ইমেইল (Gmail হলে ভালো)',
              helperText: 'এই ইমেইল বা Google দিয়ে প্রবেশ করতে পারবেন',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text('কোর্স', style: Theme.of(context).textTheme.labelLarge),
          RadioGroup<String>(
            groupValue: _courseId,
            onChanged: (v) => setState(() => _courseId = v!),
            child: Column(children: [
              for (final c in state.courses) RadioListTile<String>(value: c.id, title: Text(c.title)),
            ]),
          ),
          Text('শাখা', style: Theme.of(context).textTheme.labelLarge),
          SegmentedButton<BatchGender>(
            segments: [
              for (final g in BatchGender.values) ButtonSegment(value: g, label: Text(genderLabel(g))),
            ],
            selected: {_gender},
            onSelectionChanged: (s) => setState(() => _gender = s.first),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              final phone = normalizePhone(_phone.text);
              if (_name.text.trim().isEmpty || phone.length < 12) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('নাম ও সঠিক মোবাইল নম্বর দিন')));
                return;
              }
              final email = _email.text.trim();
              if (email.isNotEmpty && !isValidEmail(email)) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক ইমেইল দিন, অথবা ঘরটি খালি রাখুন')));
                return;
              }
              final ok = await state.requestAdmission(
                name: _name.text.trim(),
                phone: phone,
                email: email,
                courseId: _courseId,
                gender: _gender,
              );
              if (!ok || !context.mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('আবেদন পাঠানো হয়েছে। অনুমোদনের পর এই নম্বর বা ইমেইল দিয়ে প্রবেশ করতে পারবেন।'),
              ));
            },
            child: const Text('আবেদন পাঠান'),
          ),
        ],
      ),
    );
  }
}
