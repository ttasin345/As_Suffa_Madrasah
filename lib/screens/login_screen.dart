import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Phone-number sign in with a one-time SMS code.
///
/// In demo mode (no server set up) the code step is skipped and a list of
/// sample people lets anyone try the app as a student, teacher or admin.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _continue() async {
    final state = AppScope.of(context);
    final phone = normalizePhone(_phone.text);
    if (phone.length < 12) {
      _say('সঠিক মোবাইল নম্বর দিন');
      return;
    }

    if (state.isDemo) {
      final match = state.users.where((u) => normalizePhone(u.phone) == phone);
      if (match.isEmpty) {
        _say('এই নম্বরে কোনো অ্যাকাউন্ট পাওয়া যায়নি। নতুন হলে ভর্তির আবেদন করুন।');
      } else if (state.studentApp && match.first.role != UserRole.student) {
        _say(AppState.staffInStudentApp);
      } else {
        state.signInAs(match.first);
      }
      return;
    }

    if (!_codeSent) {
      if (await state.sendCode(phone) && mounted) {
        setState(() => _codeSent = true);
        _say('আপনার নম্বরে একটি কোড পাঠানো হয়েছে');
      }
      return;
    }
    final code = _code.text.trim();
    if (code.length < 4) {
      _say('এসএমএস-এ পাওয়া কোডটি লিখুন');
      return;
    }
    await state.verifyCode(phone, code);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);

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
                TextField(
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
                    controller: _code,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'এসএমএস কোড',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.sms_outlined),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _codeSent = false;
                      _code.clear();
                    }),
                    child: const Text('নম্বর বদলান'),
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
  String _courseId = 'quran';
  BatchGender _gender = BatchGender.brothers;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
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
              final ok = await state.requestAdmission(
                name: _name.text.trim(),
                phone: phone,
                courseId: _courseId,
                gender: _gender,
              );
              if (!ok || !context.mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('আবেদন পাঠানো হয়েছে। অনুমোদনের পর এই নম্বর দিয়ে প্রবেশ করতে পারবেন।'),
              ));
            },
            child: const Text('আবেদন পাঠান'),
          ),
        ],
      ),
    );
  }
}
