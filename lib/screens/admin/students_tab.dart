import 'package:material_ui/material_ui.dart';

import '../../config.dart';
import '../../data/reports.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../student_detail_screen.dart';

/// Every student, searchable and filtered by batch, including those the office
/// has added who have not signed in yet.
class StudentsTab extends StatefulWidget {
  const StudentsTab({super.key});

  @override
  State<StudentsTab> createState() => _StudentsTabState();
}

class _StudentsTabState extends State<StudentsTab> {
  String _query = '';
  String? _batchId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (_batchId != null && !state.batches.any((b) => b.id == _batchId)) _batchId = null;
    final q = _query.trim().toLowerCase();
    bool matches(String name, String phone, [String? email]) =>
        q.isEmpty ||
        name.toLowerCase().contains(q) ||
        phone.contains(q) ||
        normalizePhone(phone).contains(q) ||
        (email?.contains(q) ?? false);

    final students = state.usersWithRole(UserRole.student)
        .where((s) => (_batchId == null || s.batchIds.contains(_batchId)) && matches(s.name, s.phone, s.email))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final signedIn = state.users.map((u) => normalizePhone(u.phone)).toSet();
    final waiting = state.allowedPeople
        .where((p) =>
            p.role == UserRole.student &&
            !signedIn.contains(normalizePhone(p.phone)) &&
            (_batchId == null || p.batchId == _batchId) &&
            matches(p.name, p.phone, p.email))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'নাম, নম্বর বা ইমেইল দিয়ে খুঁজুন',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            ChoiceChip(
              label: const Text('সব ব্যাচ'),
              selected: _batchId == null,
              onSelected: (_) => setState(() => _batchId = null),
            ),
            for (final b in state.batches)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(b.name),
                  selected: _batchId == b.id,
                  onSelected: (_) => setState(() => _batchId = b.id),
                ),
              ),
          ]),
        ),
        SectionTitle('শিক্ষার্থী (${bn(students.length)} জন)'),
        if (students.isEmpty) const EmptyNote('কাউকে পাওয়া যায়নি'),
        for (final s in students)
          Builder(builder: (context) {
            final r = studentReport(state, s);
            final names = state.batches.where((b) => s.batchIds.contains(b.id)).map((b) => b.name).join(', ');
            return ListTile(
              leading: CircleAvatar(child: Text(s.name.isEmpty ? '?' : s.name.characters.first)),
              title: Text(s.name),
              subtitle: Text(names.isEmpty ? 'কোনো ব্যাচে নেই' : names, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: r.attendancePercent == null
                  ? null
                  : StatusChip('উপস্থিতি ${bn(r.attendancePercent!)}%',
                      color: r.attendancePercent! >= 75 ? Colors.green : Colors.orange),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: s.id))),
            );
          }),
        if (waiting.isNotEmpty) ...[
          const SectionTitle('যোগ করা হয়েছে, এখনো প্রবেশ করেনি'),
          for (final p in waiting)
            ListTile(
              leading: const Icon(Icons.hourglass_empty),
              title: Text(p.name),
              subtitle: Text([
                bn(p.phone),
                if (p.email != null) p.email!,
                if (p.batchId != null && state.batches.any((b) => b.id == p.batchId)) state.batchById(p.batchId!).name,
              ].join(' • ')),
              trailing: IconButton(
                tooltip: 'অনুমতি সরান',
                icon: const Icon(Icons.close),
                onPressed: () async {
                  if (await confirmDelete(context, 'অনুমতি সরাবেন?', '${p.name} এই নম্বর দিয়ে আর প্রবেশ করতে পারবে না।')) {
                    await state.removeAllowedPerson(p);
                  }
                },
              ),
            ),
        ],
      ],
    );
  }
}

/// The office adds a student by hand (for example someone who joined in person).
class AddStudentScreen extends StatefulWidget {
  const AddStudentScreen({super.key});

  @override
  State<AddStudentScreen> createState() => _AddStudentScreenState();
}

class _AddStudentScreenState extends State<AddStudentScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  String? _batchId;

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
    final batches = state.batches;
    if (_batchId != null && !batches.any((b) => b.id == _batchId)) _batchId = null;
    _batchId ??= batches.isEmpty ? null : batches.first.id;
    // A hint while typing: is this number already someone in the app?
    final typed = normalizePhone(_phone.text);
    final known = state.users.where((u) => typed.length >= 12 && normalizePhone(u.phone) == typed).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('নতুন শিক্ষার্থী')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (batches.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('আগে "ব্যাচ" থেকে একটি ব্যাচ তৈরি করুন।'),
            ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'নাম', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'মোবাইল নম্বর (যেমন: 01712345678)', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (known.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                known.first.role == UserRole.student
                    ? 'এই নম্বরে "${known.first.name}" আগে থেকেই আছে। তাকে নিচের ব্যাচে যোগ করা হবে।'
                    : 'এই নম্বরটি একজন ${roleLabel(known.first.role)}ের। অন্য নম্বর দিন।',
                style: TextStyle(color: known.first.role == UserRole.student ? null : Colors.red.shade700),
              ),
            ),
          if (known.isEmpty) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('student-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'ইমেইল (ঐচ্ছিক)',
                helperText: 'দিলে এই ইমেইলে কোড বা Google দিয়েও প্রবেশ করতে পারবে',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (batches.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey(_batchId),
              isExpanded: true,
              initialValue: _batchId,
              decoration: const InputDecoration(labelText: 'ব্যাচ', border: OutlineInputBorder()),
              items: [
                for (final b in batches)
                  DropdownMenuItem(value: b.id, child: Text('${b.name} (${genderLabel(b.gender)})', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _batchId = v),
            ),
          const SizedBox(height: 8),
          const Text('শিক্ষার্থী এই নম্বর বা ইমেইল দিয়ে প্রথমবার প্রবেশ করলেই ব্যাচে যুক্ত হয়ে যাবে।'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: batches.isEmpty || state.loading
                ? null
                : () async {
                    // Read the fields now, not from the last build.
                    final name = _name.text.trim();
                    final number = normalizePhone(_phone.text);
                    final existing =
                        state.users.where((u) => number.length >= 12 && normalizePhone(u.phone) == number).toList();
                    if (existing.isNotEmpty && existing.first.role != UserRole.student) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('এই নম্বরটি শিক্ষক বা অফিসের। অন্য নম্বর দিন।')));
                      return;
                    }
                    if (name.isEmpty && existing.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('নাম দিন')));
                      return;
                    }
                    if (number.length != 13 || !number.startsWith('8801')) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক মোবাইল নম্বর দিন')));
                      return;
                    }
                    final email = existing.isEmpty ? _email.text.trim() : '';
                    if (email.isNotEmpty && !isValidEmail(email)) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক ইমেইল দিন, অথবা ঘরটি খালি রাখুন')));
                      return;
                    }
                    final ok = await state.addStudent(
                        name: name.isEmpty ? existing.first.name : name,
                        phone: _phone.text.trim(),
                        email: email,
                        batchId: _batchId!);
                    if (!ok || !context.mounted) return;
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('শিক্ষার্থী যোগ হয়েছে')));
                  },
            child: const Text('যোগ করুন'),
          ),
        ],
      ),
    );
  }
}
