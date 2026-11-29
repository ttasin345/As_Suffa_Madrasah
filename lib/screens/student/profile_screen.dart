import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';
import '../achievements_screen.dart';
import '../hifz_screens.dart';
import 'fees_screen.dart';

/// The student's own page: who they are, their batches and teachers, and links
/// to their hifz, badges, leaderboard and fees.
class StudentProfileScreen extends StatelessWidget {
  const StudentProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser;
    if (me == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final batches = state.batchesFor(me);
    final teachers = state.teachersOf(me);

    void open(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return Scaffold(
      appBar: AppBar(title: const Text('আমার প্রোফাইল')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                radius: 32,
                child: Text(me.name.isEmpty ? '?' : me.name.characters.first,
                    style: theme.textTheme.headlineSmall),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me.name, style: theme.textTheme.titleLarge),
                  if (me.phone.isNotEmpty) Text(bn(me.phone), style: theme.textTheme.bodyMedium),
                ]),
              ),
            ]),
          ),
          HifzSummaryCard(student: me),
          AchievementsStrip(student: me),
          const SectionTitle('আমার ব্যাচ'),
          if (batches.isEmpty) const EmptyNote('আপনি এখনো কোনো ব্যাচে নেই'),
          for (final b in batches)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: Text(b.name),
                subtitle: Text(state.courseById(b.courseId).title),
                trailing: const Wrap(spacing: 4, children: [
                  Icon(Icons.leaderboard_outlined),
                  Icon(Icons.chevron_right),
                ]),
                onTap: () => open(LeaderboardScreen(batch: b)),
              ),
            ),
          if (teachers.isNotEmpty) ...[
            const SectionTitle('আমার শিক্ষক'),
            for (final t in teachers)
              ListTile(
                leading: const Icon(Icons.co_present_outlined),
                title: Text(t.name),
              ),
          ],
          const SectionTitle('আরও'),
          ListTile(
            leading: const Icon(Icons.auto_stories_outlined),
            title: const Text('আমার হিফজ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(HifzProgressScreen(studentId: me.id)),
          ),
          ListTile(
            leading: const Icon(Icons.emoji_events_outlined),
            title: const Text('অর্জন ও ব্যাজ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(AchievementsScreen(studentId: me.id)),
          ),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: const Text('ফি'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(const FeesScreen()),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('বের হোন'),
              onPressed: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                state.signOut();
              },
            ),
          ),
        ],
      ),
    );
  }
}
