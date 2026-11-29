import 'package:material_ui/material_ui.dart';

import '../data/achievements.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// The student's badges: earned ones in colour, the rest with how to get them.
class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key, required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = achievementsOf(state, studentId);
    final earned = list.where((a) => a.earned).length;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('অর্জন')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${bn(list.length)}টির মধ্যে ${bn(earned)}টি অর্জন হয়েছে',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: earned / list.length, minHeight: 8, borderRadius: BorderRadius.circular(6)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final a in list)
                Card(
                  color: a.earned ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Opacity(
                        opacity: a.earned ? 1 : 0.35,
                        child: Text(a.emoji, style: const TextStyle(fontSize: 40)),
                      ),
                      const SizedBox(height: 6),
                      Text(a.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(a.earned ? 'অর্জিত ✓' : a.howTo,
                          textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: a.earned ? scheme.primary : scheme.outline)),
                      if (!a.earned && a.progress > 0) ...[
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: a.progress),
                      ],
                    ]),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A compact row of earned badges for the home tab.
class AchievementsStrip extends StatelessWidget {
  const AchievementsStrip({super.key, required this.student});
  final AppUser student;

  @override
  Widget build(BuildContext context) {
    final list = achievementsOf(AppScope.of(context), student.id);
    final earned = list.where((a) => a.earned).toList();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        leading: const Icon(Icons.emoji_events_outlined),
        title: Text('অর্জন: ${bn(earned.length)}/${bn(list.length)}'),
        subtitle: Text(earned.isEmpty ? 'প্রথম ব্যাজটি অর্জন করুন!' : earned.map((a) => a.emoji).join(' '),
            style: const TextStyle(fontSize: 18)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => AchievementsScreen(studentId: student.id))),
      ),
    );
  }
}

/// Who memorised the most new ayahs in a batch this week.
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key, required this.batch});
  final Batch batch;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    return Scaffold(
      appBar: AppBar(title: const Text('এই সপ্তাহের লিডারবোর্ড')),
      body: FutureBuilder<List<LeaderRow>>(
        future: state.hifzLeaderboard(batch.id),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final rows = snap.data!;
          if (rows.isEmpty) return const EmptyNote('এখনো কোনো তথ্য নেই');
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(batch.name, style: Theme.of(context).textTheme.titleMedium),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('গত ৭ দিনে নতুন মুখস্থ করা আয়াত অনুযায়ী'),
              ),
              const SizedBox(height: 8),
              for (final (i, r) in rows.indexed)
                ListTile(
                  selected: r.studentId == me.id,
                  leading: CircleAvatar(
                    child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : bn(i + 1), style: TextStyle(fontSize: i < 3 ? 20 : 14)),
                  ),
                  title: Text(r.studentId == me.id ? '${r.name} (আপনি)' : r.name),
                  subtitle: Text('মোট ${bn(r.totalAyahs)} আয়াত'),
                  trailing: Text('+${bn(r.weekAyahs)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
            ],
          );
        },
      ),
    );
  }
}
