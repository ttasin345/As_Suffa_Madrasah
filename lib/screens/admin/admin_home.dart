import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../hifz_screens.dart';
import '../manage_screens.dart';
import '../messages_screen.dart';
import '../notices_screen.dart';

/// Principal / office view: admissions, fee checks, and batches.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  static const _titles = ['ভর্তির আবেদন', 'ফি যাচাই', 'ব্যাচ ও ক্লাস', 'শিক্ষক ও অনুমতি', 'বার্তা'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    const pages = [_AdmissionsTab(), _FeesTab(), _BatchesTab(), _PeopleTab(), MessagesScreen()];
    final pendingAdmissions = state.admissions.where((a) => a.status == AdmissionStatus.pending).length;
    final pendingFees = state.payments.where((p) => p.status == PaymentStatus.pending).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'নোটিশ',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(appBar: AppBar(title: const Text('নোটিশ')), body: const NoticesTab()))),
          ),
          if (!state.isDemo)
            IconButton(tooltip: 'নতুন তথ্য আনুন', icon: const Icon(Icons.refresh), onPressed: state.refresh),
          PopupMenuButton<String>(
            tooltip: 'আরও',
            onSelected: (v) {
              if (v == 'hifz') {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HifzStudentsScreen()));
              }
              if (v == 'logout') state.signOut();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'hifz', child: ListTile(leading: Icon(Icons.auto_stories_outlined), title: Text('হিফজের অগ্রগতি'))),
              PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('বের হোন'))),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: state.refresh, child: pages[_tab]),
      floatingActionButton: switch (_tab) {
        2 => FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('নতুন ব্যাচ'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewBatchScreen())),
          ),
        3 => FloatingActionButton.extended(
            icon: const Icon(Icons.person_add_alt),
            label: const Text('শিক্ষক যোগ'),
            onPressed: () => _addPerson(context),
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: pendingAdmissions > 0, label: Text(bn(pendingAdmissions)), child: const Icon(Icons.how_to_reg_outlined)),
            label: 'ভর্তি',
          ),
          NavigationDestination(
            icon: Badge(isLabelVisible: pendingFees > 0, label: Text(bn(pendingFees)), child: const Icon(Icons.payments_outlined)),
            label: 'ফি',
          ),
          const NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'ব্যাচ'),
          const NavigationDestination(icon: Icon(Icons.badge_outlined), label: 'শিক্ষক'),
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

  Future<void> _addPerson(BuildContext context) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    var role = UserRole.teacher;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('শিক্ষক বা অফিস সদস্য যোগ'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'নাম')),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল নম্বর')),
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
      await AppScope.of(context).addAllowedPerson(phone.text.trim(), name.text.trim(), role);
    }
    name.dispose();
    phone.dispose();
  }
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

class _FeesTab extends StatelessWidget {
  const _FeesTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pending = state.payments.where((p) => p.status == PaymentStatus.pending).toList();
    final done = state.payments.where((p) => p.status != PaymentStatus.pending).toList();
    return ListView(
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
        const SectionTitle('আগের পেমেন্ট'),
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
                    trailing: const Icon(Icons.auto_stories_outlined, size: 20),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => HifzProgressScreen(studentId: s.id))),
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
    final waiting = state.allowedPeople.where((p) => !signedInPhones.contains(p.phone)).toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        const SectionTitle('শিক্ষক ও অফিস'),
        for (final u in staff)
          ListTile(
            leading: Icon(u.role == UserRole.admin ? Icons.admin_panel_settings_outlined : Icons.co_present_outlined),
            title: Text(u.name),
            subtitle: Text('${roleLabel(u.role)} • ${u.phone}'),
          ),
        const SectionTitle('অনুমতি আছে, এখনো প্রবেশ করেননি'),
        if (waiting.isEmpty) const EmptyNote('কেউ অপেক্ষায় নেই'),
        for (final p in waiting)
          ListTile(
            leading: const Icon(Icons.hourglass_empty),
            title: Text(p.name),
            subtitle: Text('${roleLabel(p.role)} • ${p.phone}'),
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
