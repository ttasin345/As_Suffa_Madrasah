import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/recorder.dart';
import '../../widgets/live.dart';
import '../hifz_screens.dart';
import '../manage_screens.dart';
import '../messages_screen.dart';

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
      const _AnnouncementsTab(),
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
    return ListView(
      children: [
        for (final b in state.batchesFor(me))
          ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(b.name),
            subtitle: Text('${genderLabel(b.gender)} • ${bn(state.studentsIn(b.id).length)} জন শিক্ষার্থী'),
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

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key, required this.session});
  final ClassSession session;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final students = state.studentsIn(session.batchId);
    final present = state.attendance[session.id] ?? const <String>{};
    return Scaffold(
      appBar: AppBar(title: Text('হাজিরা: ${session.title}')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('${bnDateTime(session.start)} • উপস্থিত ${bn(present.length)}/${bn(students.length)}'),
          ),
          for (final st in students)
            CheckboxListTile(
              title: Text(st.name),
              value: present.contains(st.id),
              onChanged: (v) => state.setAttendance(session.id, st.id, v ?? false),
            ),
        ],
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
                for (final a in attempts)
                  ListTile(
                    dense: true,
                    title: Text(state.userById(a.studentId).name),
                    trailing: Text('${bn(a.score)}/${bn(a.total)}'),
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
                subtitle: Text('${state.batchById(h.batchId).name}\nজমা ${bn(subs.length)}/${bn(state.studentsIn(h.batchId).length)}'),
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
      appBar: AppBar(title: Text(homework.title)),
      body: ListView(
        children: [
          for (final st in students)
            Builder(builder: (context) {
              final sub = state.submissionOf(homework.id, st.id);
              return ListTile(
                leading: CircleAvatar(child: Text(st.name.characters.first)),
                title: Text(st.name),
                subtitle: Text(sub == null
                    ? 'জমা দেয়নি'
                    : homework.kind == HomeworkKind.recitation
                        ? 'তিলাওয়াত রেকর্ড • ${bnDateTime(sub.submittedAt)}'
                        : sub.content),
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
  HomeworkKind _kind = HomeworkKind.recitation;
  String? _batchId;
  int _daysUntilDue = 3;

  @override
  void dispose() {
    _title.dispose();
    _instructions.dispose();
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
          Row(children: [
            const Text('জমার সময়:'),
            const SizedBox(width: 12),
            DropdownButton<int>(
              value: _daysUntilDue,
              items: [for (final d in [1, 2, 3, 5, 7]) DropdownMenuItem(value: d, child: Text('${bn(d)} দিন পর'))],
              onChanged: (v) => setState(() => _daysUntilDue = v!),
            ),
          ]),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              if (_batchId == null || _title.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ব্যাচ ও শিরোনাম দিন')));
                return;
              }
              final now = DateTime.now();
              state.addHomework(
                batchId: _batchId!,
                title: _title.text.trim(),
                instructions: _instructions.text.trim(),
                kind: _kind,
                due: DateTime(now.year, now.month, now.day + _daysUntilDue, 23),
              );
              Navigator.of(context).pop();
            },
            child: const Text('কাজ দিন'),
          ),
        ],
      ),
    );
  }
}

class _AnnouncementsTab extends StatefulWidget {
  const _AnnouncementsTab();

  @override
  State<_AnnouncementsTab> createState() => _AnnouncementsTabState();
}

class _AnnouncementsTabState extends State<_AnnouncementsTab> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final batches = state.batchesFor(me);
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'নোটিশের শিরোনাম', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: _body, maxLines: 3, decoration: const InputDecoration(labelText: 'বিস্তারিত', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.send),
                label: const Text('আমার ব্যাচে পাঠান'),
                onPressed: batches.isEmpty
                    ? null
                    : () {
                        if (_title.text.trim().isEmpty) return;
                        for (final b in batches) {
                          state.postAnnouncement(b.id, _title.text.trim(), _body.text.trim());
                        }
                        _title.clear();
                        _body.clear();
                      },
              ),
            ),
          ]),
        ),
        const SectionTitle('সাম্প্রতিক নোটিশ'),
        for (final a in state.announcementsFor(me)) AnnouncementCard(announcement: a),
      ],
    );
  }
}
