import 'package:material_ui/material_ui.dart';

import '../../config.dart';
import '../../data/reports.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../hifz_screens.dart';
import '../manage_screens.dart';
import '../messages_screen.dart';
import '../notices_screen.dart';
import '../student_detail_screen.dart';
import 'dashboard.dart';
import 'students_tab.dart';

/// Principal / office view: today's overview, students, batches, fees and messages.
/// Admissions and staff open from the overview.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  static const _titles = ['আজকের অবস্থা', 'শিক্ষার্থী', 'ব্যাচ ও ক্লাস', 'ফি', 'বার্তা'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pages = [
      OfficeDashboard(onOpenTab: (i) => setState(() => _tab = i)),
      const StudentsTab(),
      const _BatchesTab(),
      const _FeesTab(),
      const MessagesScreen(),
    ];
    final pendingAdmissions = state.admissions.where((a) => a.status == AdmissionStatus.pending).length;
    final pendingFees = state.payments.where((p) => p.status == PaymentStatus.pending).length;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'নোটিশ',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => open(const NoticesScreen()),
          ),
          if (!state.isDemo)
            IconButton(tooltip: 'নতুন তথ্য আনুন', icon: const Icon(Icons.refresh), onPressed: state.refresh),
          PopupMenuButton<String>(
            tooltip: 'আরও',
            onSelected: (v) {
              switch (v) {
                case 'admissions':
                  open(const AdmissionsScreen());
                case 'staff':
                  open(const StaffScreen());
                case 'hifz':
                  open(const HifzStudentsScreen());
                case 'logout':
                  state.signOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'admissions', child: ListTile(leading: Icon(Icons.how_to_reg_outlined), title: Text('ভর্তির আবেদন'))),
              PopupMenuItem(value: 'staff', child: ListTile(leading: Icon(Icons.badge_outlined), title: Text('শিক্ষক ও অফিস'))),
              PopupMenuItem(
                  value: 'hifz', child: ListTile(leading: Icon(Icons.auto_stories_outlined), title: Text('হিফজের অগ্রগতি'))),
              PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('বের হোন'))),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: state.refresh, child: pages[_tab]),
      floatingActionButton: switch (_tab) {
        1 => FloatingActionButton.extended(
            icon: const Icon(Icons.person_add_alt),
            label: const Text('নতুন শিক্ষার্থী'),
            onPressed: () => open(const AddStudentScreen()),
          ),
        2 => FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('নতুন ব্যাচ'),
            onPressed: () => open(const NewBatchScreen()),
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: pendingAdmissions > 0, label: Text(bn(pendingAdmissions)), child: const Icon(Icons.dashboard_outlined)),
            label: 'হোম',
          ),
          const NavigationDestination(icon: Icon(Icons.school_outlined), label: 'শিক্ষার্থী'),
          const NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'ব্যাচ'),
          NavigationDestination(
            icon: Badge(isLabelVisible: pendingFees > 0, label: Text(bn(pendingFees)), child: const Icon(Icons.payments_outlined)),
            label: 'ফি',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: state.unreadMessages > 0,
              label: Text(bn(state.unreadMessages)),
              child: const Icon(Icons.chat_outlined),
            ),
            label: 'বার্তা',
          ),
        ],
      ),
    );
  }
}

/// Notices for the office, as a page of its own.
class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('নোটিশ')), body: const NoticesTab());
}

class AdmissionsScreen extends StatelessWidget {
  const AdmissionsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('ভর্তির আবেদন')), body: const _AdmissionsTab());
}

/// Teachers and office staff, and the numbers allowed to sign in as staff.
class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('শিক্ষক ও অফিস')),
        body: const _PeopleTab(),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.person_add_alt),
          label: const Text('শিক্ষক যোগ'),
          onPressed: () => _addPerson(context),
        ),
      );
}

Future<void> _addPerson(BuildContext context) async {
  final name = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  var role = UserRole.teacher;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('শিক্ষক বা অফিস সদস্য যোগ'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'নাম')),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল নম্বর')),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'ইমেইল (ঐচ্ছিক)', helperText: 'ইমেইল কোড বা Google দিয়ে প্রবেশের জন্য'),
          ),
          const SizedBox(height: 12),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(value: UserRole.teacher, label: Text('শিক্ষক')),
              ButtonSegment(value: UserRole.admin, label: Text('অফিস')),
            ],
            selected: {role},
            onSelectionChanged: (v) => setLocal(() => role = v.first),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('যোগ করুন')),
        ],
      ),
    ),
  );
  if (ok == true && name.text.trim().isNotEmpty && phone.text.trim().isNotEmpty && context.mounted) {
    final mail = email.text.trim();
    if (mail.isNotEmpty && !isValidEmail(mail)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক ইমেইল দিন, অথবা ঘরটি খালি রাখুন')));
    } else {
      await AppScope.of(context).addAllowedPerson(phone.text.trim(), name.text.trim(), role, email: mail);
    }
  }
  name.dispose();
  phone.dispose();
  email.dispose();
}

class _AdmissionsTab extends StatelessWidget {
  const _AdmissionsTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pending = state.admissions.where((a) => a.status == AdmissionStatus.pending).toList();
    final done = state.admissions.where((a) => a.status != AdmissionStatus.pending).toList();
    return ListView(
      children: [
        const SectionTitle('অপেক্ষমাণ'),
        if (pending.isEmpty) const EmptyNote('নতুন কোনো আবেদন নেই'),
        for (final r in pending)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('${state.courseById(r.courseId).title} • ${genderLabel(r.gender)}'),
                Text('${r.phone} • ${bnDate(r.requestedAt)}'),
                if (r.email != null) Text(r.email!),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => state.rejectAdmission(r), child: const Text('বাতিল')),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: () => _approve(context, r), child: const Text('অনুমোদন')),
                ]),
              ]),
            ),
          ),
        const SectionTitle('আগের আবেদন'),
        for (final r in done)
          ListTile(
            title: Text(r.name),
            subtitle: Text(state.courseById(r.courseId).title),
            trailing: StatusChip(
              r.status == AdmissionStatus.approved ? 'অনুমোদিত' : 'বাতিল',
              color: r.status == AdmissionStatus.approved ? Colors.green : Colors.red,
            ),
          ),
      ],
    );
  }

  Future<void> _approve(BuildContext context, AdmissionRequest r) async {
    final state = AppScope.of(context);
    final options = state.batches
        .where((b) => b.courseId == r.courseId && b.gender == r.gender)
        .toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('এই কোর্স ও শাখার জন্য কোনো ব্যাচ নেই। আগে ব্যাচ তৈরি করুন।'),
      ));
      return;
    }
    final batchId = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('কোন ব্যাচে যুক্ত হবে?'),
        children: [
          for (final b in options)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, b.id), child: Text(b.name)),
        ],
      ),
    );
    if (batchId != null) state.approveAdmission(r, batchId);
  }
}

/// Payments to check, who has paid this month's fee, and past payments.
class _FeesTab extends StatefulWidget {
  const _FeesTab();

  @override
  State<_FeesTab> createState() => _FeesTabState();
}

class _FeesTabState extends State<_FeesTab> {
  final _months = feeMonthChoices(DateTime.now());
  late String _month = bnMonthYear(DateTime.now());
  bool _onlyOwing = true;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pending = state.payments.where((p) => p.status == PaymentStatus.pending).toList();
    final done = state.payments.where((p) => p.status != PaymentStatus.pending).toList().reversed.take(50).toList();
    final dues = monthDues(state, _month);
    final owing = dues.where((d) => d.status != DueStatus.paid).toList();
    final shown = _onlyOwing ? owing : dues;
    final collected = dues.fold<int>(0, (sum, d) => sum + d.confirmed.clamp(0, d.expected));
    final expected = dues.fold<int>(0, (sum, d) => sum + d.expected);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const SectionTitle('যাচাই বাকি'),
        if (pending.isEmpty) const EmptyNote('যাচাই করার মতো কোনো পেমেন্ট নেই'),
        for (final p in pending)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              title: Text('${state.userById(p.studentId).name}: ${bn(p.amount)} টাকা'),
              subtitle: Text('${p.month}\n${methodLabel(p.method)} • TrxID: ${p.transactionId}'),
              isThreeLine: true,
              trailing: Wrap(children: [
                IconButton(tooltip: 'বাতিল', icon: const Icon(Icons.close, color: Colors.red), onPressed: () => state.setPaymentStatus(p, PaymentStatus.rejected)),
                IconButton(tooltip: 'নিশ্চিত', icon: const Icon(Icons.check, color: Colors.green), onPressed: () => state.setPaymentStatus(p, PaymentStatus.confirmed)),
              ]),
            ),
          ),
        const SectionTitle('মাসিক ফি'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _month,
            decoration: const InputDecoration(labelText: 'মাস', border: OutlineInputBorder(), isDense: true),
            items: [for (final m in _months) DropdownMenuItem(value: m, child: Text(m))],
            onChanged: (v) => setState(() => _month = v!),
          ),
        ),
        if (dues.isEmpty)
          const EmptyNote('মাসিক ফি আছে এমন কোর্সে কোনো শিক্ষার্থী নেই')
        else ...[
          ListTile(
            title: Text('আদায় ${bn(collected)} / ${bn(expected)} টাকা'),
            subtitle: Text('${bn(dues.length - owing.length)} জন পরিশোধ করেছে, ${bn(owing.length)} জন বাকি'),
            trailing: FilterChip(
              label: const Text('শুধু বাকি'),
              selected: _onlyOwing,
              onSelected: (v) => setState(() => _onlyOwing = v),
            ),
          ),
          if (shown.isEmpty) const EmptyNote('সবাই এই মাসের ফি দিয়েছে, আলহামদুলিল্লাহ'),
          for (final d in shown)
            ListTile(
              dense: true,
              leading: const Icon(Icons.person_outline),
              title: Text(d.student.name),
              subtitle: Text('মাসিক ${bn(d.expected)} টাকা'),
              trailing: DueChip(d),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: d.student.id))),
            ),
        ],
        const SectionTitle('আগের পেমেন্ট'),
        if (done.isEmpty) const EmptyNote('এখনো কোনো পেমেন্ট নেই'),
        for (final p in done)
          ListTile(
            title: Text('${state.userById(p.studentId).name}: ${bn(p.amount)} টাকা'),
            subtitle: Text('${p.month} • ${methodLabel(p.method)}'),
            trailing: StatusChip(paymentStatusLabel(p.status),
                color: p.status == PaymentStatus.confirmed ? Colors.green : Colors.red),
          ),
      ],
    );
  }
}

class _BatchesTab extends StatelessWidget {
  const _BatchesTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.batches.isEmpty) return const EmptyNote('এখনো কোনো ব্যাচ নেই। নিচের বোতাম দিয়ে তৈরি করুন।');
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        for (final b in state.batches)
          Builder(builder: (context) {
            final teacher = b.teacherId.isEmpty ? null : state.userById(b.teacherId);
            final students = state.studentsIn(b.id);
            final upcoming = state.sessions.where((s) => s.batchId == b.id && s.start.isAfter(DateTime.now())).length;
            return ExpansionTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(b.name),
              subtitle: Text('${state.courseById(b.courseId).title} • ${genderLabel(b.gender)}\n'
                  'শিক্ষক: ${teacher?.name ?? 'নির্ধারিত নয়'} • ${bn(students.length)} জন • আসন্ন ক্লাস ${bn(upcoming)}টি'),
              children: [
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.person_outline),
                    label: const Text('শিক্ষক বদলান'),
                    onPressed: () => _pickTeacher(context, b),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: const Text('ক্লাস যোগ'),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => NewClassScreen(batches: [b]))),
                  ),
                ]),
                for (final s in students)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(s.name),
                    subtitle: Text(s.phone),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: s.id))),
                  ),
              ],
            );
          }),
      ],
    );
  }

  Future<void> _pickTeacher(BuildContext context, Batch b) async {
    final state = AppScope.of(context);
    final teachers = state.usersWithRole(UserRole.teacher);
    if (teachers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('কোনো শিক্ষক নেই। শিক্ষক যোগ করুন; তিনি একবার প্রবেশ করলে এখানে দেখা যাবে।'),
      ));
      return;
    }
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('শিক্ষক বাছাই করুন'),
        children: [
          for (final t in teachers)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, t.id), child: Text(t.name)),
        ],
      ),
    );
    if (id != null) await state.setBatchTeacher(b, id);
  }
}

class NewBatchScreen extends StatefulWidget {
  const NewBatchScreen({super.key});

  @override
  State<NewBatchScreen> createState() => _NewBatchScreenState();
}

class _NewBatchScreenState extends State<NewBatchScreen> {
  final _name = TextEditingController();
  String? _courseId;
  BatchGender _gender = BatchGender.brothers;
  String? _teacherId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _courseId ??= state.courses.isEmpty ? null : state.courses.first.id;
    final teachers = state.usersWithRole(UserRole.teacher);
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন ব্যাচ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'ব্যাচের নাম (যেমন: আলেমা ২০২৭ — বোনদের)', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _courseId,
            decoration: const InputDecoration(labelText: 'কোর্স', border: OutlineInputBorder()),
            items: [for (final c in state.courses) DropdownMenuItem(value: c.id, child: Text(c.title))],
            onChanged: (v) => setState(() => _courseId = v),
          ),
          const SizedBox(height: 12),
          SegmentedButton<BatchGender>(
            segments: [for (final g in BatchGender.values) ButtonSegment(value: g, label: Text(genderLabel(g)))],
            selected: {_gender},
            onSelectionChanged: (v) => setState(() => _gender = v.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _teacherId,
            decoration: const InputDecoration(labelText: 'শিক্ষক (পরে বাছাই করা যাবে)', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('এখন নয়')),
              for (final t in teachers) DropdownMenuItem<String?>(value: t.id, child: Text(t.name)),
            ],
            onChanged: (v) => setState(() => _teacherId = v),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              if (_name.text.trim().isEmpty || _courseId == null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('নাম ও কোর্স দিন')));
                return;
              }
              final ok = await state.createBatch(_name.text.trim(), _courseId!, _gender, _teacherId);
              if (ok && context.mounted) Navigator.of(context).pop();
            },
            child: const Text('ব্যাচ তৈরি করুন'),
          ),
        ],
      ),
    );
  }
}

/// Phone numbers allowed to sign in, and the people who already have accounts.
class _PeopleTab extends StatelessWidget {
  const _PeopleTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final staff = state.users.where((u) => u.role != UserRole.student).toList();
    final signedInPhones = state.users.map((u) => u.phone).toSet();
    final waiting = state.allowedPeople
        .where((p) => p.role != UserRole.student && !signedInPhones.contains(p.phone))
        .toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        const SectionTitle('শিক্ষক ও অফিস'),
        for (final u in staff)
          ListTile(
            leading: Icon(u.role == UserRole.admin ? Icons.admin_panel_settings_outlined : Icons.co_present_outlined),
            title: Text(u.name),
            subtitle: Text([roleLabel(u.role), u.phone, if (u.email != null) u.email!].join(' • ')),
          ),
        const SectionTitle('অনুমতি আছে, এখনো প্রবেশ করেননি'),
        if (waiting.isEmpty) const EmptyNote('কেউ অপেক্ষায় নেই'),
        for (final p in waiting)
          ListTile(
            leading: const Icon(Icons.hourglass_empty),
            title: Text(p.name),
            subtitle: Text([roleLabel(p.role), p.phone, if (p.email != null) p.email!].join(' • ')),
            trailing: IconButton(
              tooltip: 'অনুমতি সরান',
              icon: const Icon(Icons.close),
              onPressed: () => state.removeAllowedPerson(p),
            ),
          ),
      ],
    );
  }
}
