import 'package:material_ui/material_ui.dart';

import '../../data/reports.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/recorder.dart';
import '../../widgets/live.dart';
import '../hifz_screens.dart';
import '../manage_screens.dart';
import '../messages_screen.dart';
import '../notices_screen.dart';
import '../student_detail_screen.dart';

class TeacherHome extends StatefulWidget {
  const TeacherHome({super.key});

  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  int _tab = 0;
  static const _titles = ['আমার ক্লাস', 'বাড়ির কাজ ও মূল্যায়ন', 'পাঠ ও রেকর্ডিং', 'নোটিশ', 'বার্তা'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final myBatches = state.batchesFor(state.currentUser!);
    final pages = [
      const _ClassesTab(),
      const _HomeworkTab(),
      LessonsManager(courseIds: myBatches.map((b) => b.courseId).toSet().toList()),
      const NoticesTab(),
      const MessagesScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'হিফজের অগ্রগতি',
            icon: const Icon(Icons.auto_stories_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const HifzStudentsScreen())),
          ),
          if (!state.isDemo)
            IconButton(tooltip: 'নতুন তথ্য আনুন', icon: const Icon(Icons.refresh), onPressed: state.refresh),
          IconButton(tooltip: 'বের হোন', icon: const Icon(Icons.logout), onPressed: state.signOut),
        ],
      ),
      body: RefreshIndicator(onRefresh: state.refresh, child: pages[_tab]),
      floatingActionButton: switch (_tab) {
        0 => FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('নতুন ক্লাস'),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => NewClassScreen(batches: myBatches))),
          ),
        1 => FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('নতুন কাজ / কুইজ'),
            onPressed: () => _newWork(context, myBatches),
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.videocam_outlined), label: 'ক্লাস'),
          const NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'কাজ'),
          const NavigationDestination(icon: Icon(Icons.video_library_outlined), label: 'পাঠ'),
          const NavigationDestination(icon: Icon(Icons.campaign_outlined), label: 'নোটিশ'),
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

  void _newWork(BuildContext context, List<Batch> batches) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.assignment_outlined),
            title: const Text('বাড়ির কাজ (তিলাওয়াত বা লিখিত)'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewHomeworkScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.quiz_outlined),
            title: const Text('কুইজ'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => NewQuizScreen(batches: batches)));
            },
          ),
        ]),
      ),
    );
  }
}

class _ClassesTab extends StatelessWidget {
  const _ClassesTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final sessions = state.upcomingSessionsFor(me);
    final recent = state.recentSessionsFor(me);
    final missing = recent.where((s) => !state.attendanceTaken(s.id)).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        for (final b in state.batchesFor(me))
          ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(b.name),
            subtitle: Text('${genderLabel(b.gender)} • ${bn(state.studentsIn(b.id).length)} জন শিক্ষার্থী'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BatchRosterScreen(batch: b))),
          ),
        if (missing > 0)
          Card(
            color: Colors.orange.shade50,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: ListTile(
              leading: Icon(Icons.fact_check_outlined, color: Colors.orange.shade800),
              title: Text('${bn(missing)}টি ক্লাসের হাজিরা নেওয়া বাকি'),
              subtitle: const Text('নিচে "আগের ক্লাস" থেকে হাজিরা নিন'),
            ),
          ),
        const SectionTitle('আসন্ন ক্লাস'),
        if (sessions.isEmpty) const EmptyNote('কোনো ক্লাস নির্ধারিত নেই'),
        for (final s in sessions)
          ClassCard(
            session: s,
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'join') openLink(context, s.meetingUrl);
                if (v == 'link') _editLink(context, s);
                if (v == 'delete') AppScope.of(context).deleteClassSession(s);
                if (v == 'attendance') {
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttendanceScreen(session: s)));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'join', child: Text('ক্লাসে যুক্ত হোন')),
                PopupMenuItem(value: 'link', child: Text('Zoom/Meet লিংক বদলান')),
                PopupMenuItem(value: 'attendance', child: Text('হাজিরা নিন')),
                PopupMenuItem(value: 'delete', child: Text('ক্লাস বাতিল করুন')),
              ],
            ),
          ),
        const SectionTitle('আগের ক্লাস (১৪ দিন)'),
        if (recent.isEmpty) const EmptyNote('গত ১৪ দিনে কোনো ক্লাস হয়নি'),
        for (final s in recent)
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(s.title),
            subtitle: Text('${bnDateTime(s.start)}\n${state.batchById(s.batchId).name}'),
            isThreeLine: true,
            trailing: state.attendanceTaken(s.id)
                ? StatusChip('উপস্থিত ${bn(state.presentCount(s))}/${bn(state.studentsIn(s.batchId).length)}',
                    color: Colors.green)
                : const StatusChip('হাজিরা বাকি', color: Colors.orange),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttendanceScreen(session: s))),
          ),
      ],
    );
  }

  Future<void> _editLink(BuildContext context, ClassSession s) async {
    final controller = TextEditingController(text: s.meetingUrl);
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ক্লাসের লিংক'),
        content: TextField(controller: controller, decoration: const InputDecoration(hintText: 'https://')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('সংরক্ষণ')),
        ],
      ),
    );
    controller.dispose();
    if (url != null && url.isNotEmpty && context.mounted) {
      AppScope.of(context).updateMeetingLink(s, url);
    }
  }
}

/// Take or correct attendance for one class. Ticks stay on this screen until
/// "সংরক্ষণ" saves the whole class in one go.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.session});
  final ClassSession session;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  Set<String>? _present;
  bool _dirty = false;

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('হাজিরা সংরক্ষণ হয়নি'),
        content: const Text('সংরক্ষণ না করে বের হলে পরিবর্তনগুলো হারিয়ে যাবে।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('বের হোন')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('থাকুন')),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final session = widget.session;
    final students = state.studentsIn(session.batchId);
    final taken = state.attendanceTaken(session.id);
    // Not taken yet: start with everyone present, so the teacher only unticks absentees.
    final present = _present ??= {
      for (final st in students)
        if (!taken || state.attendance[session.id]!.contains(st.id)) st.id,
    };

    Future<void> save() async {
      final ok = await state.saveAttendance(session.id, [for (final st in students) st.id], present);
      if (!ok || !context.mounted) return;
      setState(() => _dirty = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('হাজিরা সংরক্ষণ হয়েছে')));
      Navigator.of(context).pop();
    }

    void setAll(bool value) => setState(() {
          _dirty = true;
          present.clear();
          if (value) present.addAll(students.map((st) => st.id));
        });

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('হাজিরা: ${session.title}')),
        body: students.isEmpty
            ? const EmptyNote('এই ব্যাচে এখনো কোনো শিক্ষার্থী নেই')
            : ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  ListTile(
                    title: Text(bnDateTime(session.start)),
                    subtitle: Text('${taken ? '' : 'এখনো সংরক্ষণ হয়নি • '}'
                        'উপস্থিত ${bn(present.length)}/${bn(students.length)}'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(spacing: 8, children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.done_all),
                        label: const Text('সবাই উপস্থিত'),
                        onPressed: () => setAll(true),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.remove_done),
                        label: const Text('সবাই অনুপস্থিত'),
                        onPressed: () => setAll(false),
                      ),
                    ]),
                  ),
                  for (final st in students)
                    CheckboxListTile(
                      title: Text(st.name),
                      subtitle: Text(present.contains(st.id) ? 'উপস্থিত' : 'অনুপস্থিত'),
                      value: present.contains(st.id),
                      onChanged: (v) => setState(() {
                        _dirty = true;
                        v == true ? present.add(st.id) : present.remove(st.id);
                      }),
                    ),
                ],
              ),
        floatingActionButton: students.isEmpty
            ? null
            : FloatingActionButton.extended(
                icon: const Icon(Icons.save_outlined),
                label: const Text('সংরক্ষণ'),
                onPressed: state.loading ? null : save,
              ),
      ),
    );
  }
}

class _HomeworkTab extends StatelessWidget {
  const _HomeworkTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final hw = state.homeworkFor(state.currentUser!);
    final quizzes = state.quizzesFor(state.currentUser!);
    if (hw.isEmpty && quizzes.isEmpty) return const EmptyNote('এখনো কোনো কাজ বা কুইজ দেননি');
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        if (quizzes.isNotEmpty) const SectionTitle('কুইজ'),
        for (final q in quizzes)
          Builder(builder: (context) {
            final attempts = state.quizAttempts.where((a) => a.quizId == q.id).toList();
            return ExpansionTile(
              leading: const Icon(Icons.quiz_outlined),
              title: Text(q.title),
              subtitle: Text('${state.batchById(q.batchId).name} • দিয়েছে ${bn(attempts.length)}/${bn(state.studentsIn(q.batchId).length)} জন'),
              children: [
                if (attempts.isEmpty) const EmptyNote('এখনো কেউ কুইজটি দেয়নি'),
                for (final a in attempts)
                  ListTile(
                    dense: true,
                    title: Text(state.userById(a.studentId).name),
                    trailing: Text('${bn(a.score)}/${bn(a.total)}'),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('কুইজ মুছুন'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () async {
                      if (await confirmDelete(context, 'কুইজটি মুছবেন?',
                          'শিক্ষার্থীদের নম্বরসহ "${q.title}" মুছে যাবে। এটি ফেরানো যাবে না।')) {
                        await state.deleteQuiz(q);
                      }
                    },
                  ),
                ),
              ],
            );
          }),
        if (hw.isNotEmpty) const SectionTitle('বাড়ির কাজ'),
        for (final h in hw)
          Builder(builder: (context) {
            final subs = state.submissions.where((s) => s.homeworkId == h.id).toList();
            final ungraded = subs.where((s) => !s.isGraded).length;
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ListTile(
                leading: Icon(h.kind == HomeworkKind.recitation ? Icons.mic_none : Icons.edit_note),
                title: Text(h.title),
                subtitle: Text('${state.batchById(h.batchId).name} • শেষ সময়: ${bnDateTime(h.due)}\n'
                    'জমা ${bn(subs.length)}/${bn(state.studentsIn(h.batchId).length)} • পূর্ণ নম্বর ${bn(h.maxMarks)}'),
                isThreeLine: true,
                trailing: ungraded > 0 ? StatusChip('${bn(ungraded)}টি দেখা বাকি', color: Colors.orange) : null,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SubmissionsScreen(homework: h))),
              ),
            );
          }),
      ],
    );
  }
}

/// Every student's submission for one homework, with marking.
class SubmissionsScreen extends StatelessWidget {
  const SubmissionsScreen({super.key, required this.homework});
  final Homework homework;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final students = state.studentsIn(homework.batchId);
    return Scaffold(
      appBar: AppBar(title: Text(homework.title), actions: [
        IconButton(
          tooltip: 'কাজটি মুছুন',
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (!await confirmDelete(context, 'বাড়ির কাজটি মুছবেন?',
                'শিক্ষার্থীদের জমা দেওয়া উত্তর ও নম্বরসহ "${homework.title}" মুছে যাবে। এটি ফেরানো যাবে না।')) {
              return;
            }
            if (await state.deleteHomework(homework) && context.mounted) Navigator.of(context).pop();
          },
        ),
      ]),
      body: ListView(
        children: [
          ListTile(
            title: Text(homework.instructions.isEmpty ? 'কোনো নির্দেশনা নেই' : homework.instructions),
            subtitle: Text('শেষ সময়: ${bnDateTime(homework.due)} • পূর্ণ নম্বর ${bn(homework.maxMarks)}'),
          ),
          const Divider(),
          if (students.isEmpty) const EmptyNote('এই ব্যাচে এখনো কোনো শিক্ষার্থী নেই'),
          for (final st in students)
            Builder(builder: (context) {
              final sub = state.submissionOf(homework.id, st.id);
              return ListTile(
                leading: CircleAvatar(child: Text(st.name.characters.first)),
                title: Text(st.name),
                subtitle: Text(sub == null
                    ? 'জমা দেয়নি'
                    : '${homework.kind == HomeworkKind.recitation ? 'তিলাওয়াত রেকর্ড' : sub.content}\n'
                        '${bnDateTime(sub.submittedAt)}${sub.submittedAt.isAfter(homework.due) ? ' • দেরিতে জমা' : ''}'),
                isThreeLine: sub != null,
                trailing: sub == null
                    ? null
                    : sub.isGraded
                        ? StatusChip('${bn(sub.marks!)}/${bn(homework.maxMarks)}')
                        : FilledButton.tonal(onPressed: () => _grade(context, sub), child: const Text('নম্বর দিন')),
                onTap: sub == null ? null : () => _grade(context, sub),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _grade(BuildContext context, Submission sub) async {
    final marks = TextEditingController(text: sub.marks?.toString() ?? '');
    final feedback = TextEditingController(text: sub.feedback ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('মূল্যায়ন'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (homework.kind == HomeworkKind.recitation)
            RemoteAudioButton(resolveUrl: () => AppScope.of(context).fileUrl(sub.content)),
          TextField(controller: marks, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'নম্বর (${bn(homework.maxMarks)} এর মধ্যে)')),
          TextField(controller: feedback, decoration: const InputDecoration(labelText: 'মন্তব্য')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('সংরক্ষণ')),
        ],
      ),
    );
    final m = int.tryParse(marks.text.trim());
    if (saved == true && m != null && context.mounted) {
      AppScope.of(context).gradeSubmission(sub, m.clamp(0, homework.maxMarks), feedback.text.trim());
    }
    marks.dispose();
    feedback.dispose();
  }
}

class NewHomeworkScreen extends StatefulWidget {
  const NewHomeworkScreen({super.key});

  @override
  State<NewHomeworkScreen> createState() => _NewHomeworkScreenState();
}

class _NewHomeworkScreenState extends State<NewHomeworkScreen> {
  final _title = TextEditingController();
  final _instructions = TextEditingController();
  final _marks = TextEditingController(text: '10');
  HomeworkKind _kind = HomeworkKind.recitation;
  String? _batchId;
  late DateTime _due = () {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 3, 23);
  }();

  @override
  void dispose() {
    _title.dispose();
    _instructions.dispose();
    _marks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final batches = state.batchesFor(state.currentUser!);
    _batchId ??= batches.isEmpty ? null : batches.first.id;

    return Scaffold(
      appBar: AppBar(title: const Text('নতুন বাড়ির কাজ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _batchId,
            decoration: const InputDecoration(labelText: 'ব্যাচ', border: OutlineInputBorder()),
            items: [for (final b in batches) DropdownMenuItem(value: b.id, child: Text(b.name))],
            onChanged: (v) => setState(() => _batchId = v),
          ),
          const SizedBox(height: 12),
          SegmentedButton<HomeworkKind>(
            segments: const [
              ButtonSegment(value: HomeworkKind.recitation, label: Text('তিলাওয়াত'), icon: Icon(Icons.mic_none)),
              ButtonSegment(value: HomeworkKind.written, label: Text('লিখিত'), icon: Icon(Icons.edit_note)),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'শিরোনাম', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _instructions, maxLines: 4, decoration: const InputDecoration(labelText: 'নির্দেশনা', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
            controller: _marks,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'পূর্ণ নম্বর', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(bnDateTime(_due)),
            subtitle: const Text('জমার শেষ সময় (বদলাতে চাপুন)'),
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _due.isBefore(now) ? now : _due,
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: now.add(const Duration(days: 365)),
              );
              if (d == null || !context.mounted) return;
              final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_due));
              setState(() => _due = DateTime(d.year, d.month, d.day, t?.hour ?? _due.hour, t?.minute ?? _due.minute));
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: state.loading
                ? null
                : () async {
                    final marks = int.tryParse(_marks.text.trim());
                    if (_batchId == null || _title.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ব্যাচ ও শিরোনাম দিন')));
                      return;
                    }
                    if (marks == null || marks < 1 || marks > 1000) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('পূর্ণ নম্বর ১ থেকে ১০০০ এর মধ্যে দিন')));
                      return;
                    }
                    if (!_due.isAfter(DateTime.now())) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('জমার শেষ সময় ভবিষ্যতে দিন')));
                      return;
                    }
                    final ok = await state.addHomework(
                      batchId: _batchId!,
                      title: _title.text.trim(),
                      instructions: _instructions.text.trim(),
                      kind: _kind,
                      due: _due,
                      maxMarks: marks,
                    );
                    if (ok && context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('কাজ দিন'),
          ),
        ],
      ),
    );
  }
}

/// The students of one batch with how each is doing; tap one for the full picture.
class BatchRosterScreen extends StatelessWidget {
  const BatchRosterScreen({super.key, required this.batch});
  final Batch batch;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final students = state.studentsIn(batch.id)..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text(batch.name)),
      body: students.isEmpty
          ? const EmptyNote('এই ব্যাচে এখনো কোনো শিক্ষার্থী নেই')
          : ListView(children: [
              for (final st in students)
                Builder(builder: (context) {
                  final r = studentReport(state, st);
                  return ListTile(
                    leading: CircleAvatar(child: Text(st.name.isEmpty ? '?' : st.name.characters.first)),
                    title: Text(st.name),
                    subtitle: Text([
                      r.attendancePercent == null ? 'হাজিরা হয়নি' : 'উপস্থিতি ${bn(r.attendancePercent!)}%',
                      'কাজ জমা ${bn(r.homeworkHandedIn)}/${bn(r.homeworkSet)}',
                    ].join(' • ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: st.id))),
                  );
                }),
            ]),
    );
  }
}
