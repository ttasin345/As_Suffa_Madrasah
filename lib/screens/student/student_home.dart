import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../achievements_screen.dart';
import '../hifz_screens.dart';
import '../messages_screen.dart';
import 'profile_screen.dart';
import 'student_work.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  int _tab = 0;

  static const _titles = ['হোম', 'আমার কোর্স', 'বাড়ির কাজ ও কুইজ', 'ফলাফল', 'বার্তা'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pages = [
      _HomeTab(onOpenWork: () => setState(() => _tab = 2)),
      const _CoursesTab(),
      const StudentWorkTab(),
      const StudentResultsTab(),
      const MessagesScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const NotificationBell(),
          if (!state.isDemo)
            IconButton(tooltip: 'নতুন তথ্য আনুন', icon: const Icon(Icons.refresh), onPressed: state.refresh),
          IconButton(
            tooltip: 'আমার প্রোফাইল',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const StudentProfileScreen())),
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: state.refresh, child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), label: 'হোম'),
          const NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'কোর্স'),
          const NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'কাজ'),
          const NavigationDestination(icon: Icon(Icons.grade_outlined), label: 'ফলাফল'),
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

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.onOpenWork});
  final VoidCallback onOpenWork;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final classes = state.upcomingSessionsFor(me).take(3).toList();
    final pending = state
        .homeworkFor(me)
        .where((h) => state.submissionOf(h.id, me.id) == null)
        .toList();
    final news = state.announcementsFor(me);
    _celebrateNewBadges(context);

    return ListView(
      children: [
        LiveNowBanner(sessions: state.upcomingSessionsFor(me)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text('আসসালামু আলাইকুম, ${me.name}',
              style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        HifzSummaryCard(student: me),
        AchievementsStrip(student: me),
        const SectionTitle('আসন্ন ক্লাস'),
        if (classes.isEmpty) const EmptyNote('কোনো ক্লাস নির্ধারিত নেই'),
        for (final s in classes) ClassCard(session: s),
        const SectionTitle('জমা বাকি'),
        if (pending.isEmpty) const EmptyNote('সব কাজ জমা হয়েছে, মাশাআল্লাহ'),
        for (final h in pending)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: Icon(h.kind == HomeworkKind.recitation ? Icons.mic_none : Icons.edit_note),
              title: Text(h.title),
              subtitle: Text('শেষ সময়: ${bnDateTime(h.due)}'),
              trailing: h.due.isBefore(DateTime.now())
                  ? const StatusChip('সময় শেষ', color: Colors.red)
                  : const Icon(Icons.chevron_right),
              onTap: onOpenWork,
            ),
          ),
        const SectionTitle('নোটিশ'),
        if (news.isEmpty) const EmptyNote('কোনো নোটিশ নেই'),
        for (final a in news) AnnouncementCard(announcement: a),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Shows a celebration once for each badge earned since the last visit.
void _celebrateNewBadges(BuildContext context) {
  final state = AppScope.of(context);
  final fresh = state.newBadges;
  if (fresh.isEmpty) return;
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (!context.mounted || state.newBadges.isEmpty) return;
    state.markSeen(fresh.map((a) => a.key));
    await showCelebration(context,
        emoji: '🏆',
        title: fresh.map((a) => a.title.replaceFirst('নতুন অর্জন: ', '')).join('\n'),
        subtitle: 'নতুন ব্যাজ অর্জন করেছেন');
  });
}

class _CoursesTab extends StatelessWidget {
  const _CoursesTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final batches = state.batchesFor(state.currentUser!);
    if (batches.isEmpty) return const EmptyNote('আপনি এখনো কোনো কোর্সে নেই');
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final b in batches)
          Builder(builder: (context) {
            final course = state.courseById(b.courseId);
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const CircleAvatar(child: Icon(Icons.auto_stories_outlined)),
                title: Text(course.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${b.name}\n${course.description}'),
                isThreeLine: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CourseDetailScreen(course: course),
                )),
              ),
            );
          }),
      ],
    );
  }
}

/// Semesters and lessons of a course, with recordings and notes.
class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({super.key, required this.course});
  final Course course;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(course.title)),
      body: ListView(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(course.description)),
          for (final sem in course.semesters)
            ExpansionTile(
              title: Text(sem.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${bn(sem.lessons.length)}টি পাঠ'),
              initiallyExpanded: sem == course.semesters.first,
              children: [
                for (final l in sem.lessons)
                  ListTile(
                    leading: const Icon(Icons.play_lesson_outlined),
                    title: Text(l.title),
                    subtitle: l.recordingUrl == null && l.notesUrl == null
                        ? const Text('শীঘ্রই আসছে')
                        : Wrap(spacing: 8, runSpacing: 4, children: [
                            if (l.recordingUrl != null)
                              ActionChip(
                                avatar: const Icon(Icons.play_circle_outline, size: 18),
                                label: const Text('রেকর্ডিং দেখুন'),
                                onPressed: () => _openLessonFile(context, l.recordingUrl!),
                              ),
                            if (l.notesUrl != null)
                              ActionChip(
                                avatar: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                                label: const Text('পিডিএফ নোট'),
                                onPressed: () => _openLessonFile(context, l.notesUrl!),
                              ),
                          ]),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _openLessonFile(BuildContext context, String key) async {
    final state = AppScope.of(context);
    if (state.isDemo) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('ডেমোতে রেকর্ডিং ও নোট খোলে না'),
      ));
      return;
    }
    final url = await state.fileUrl(key);
    if (url != null && context.mounted) await openLink(context, url);
  }
}
