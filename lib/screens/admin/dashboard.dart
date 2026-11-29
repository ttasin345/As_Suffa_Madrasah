import 'package:material_ui/material_ui.dart';

import '../../data/app_state.dart';
import '../../data/reports.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../teacher/teacher_home.dart' show AttendanceScreen;
import 'admin_home.dart';

/// The office's first page: what needs doing today, and today's classes.
class OfficeDashboard extends StatelessWidget {
  const OfficeDashboard({super.key, required this.onOpenTab});

  /// Switches the office home to one of its tabs (1 students, 3 fees).
  final void Function(int tab) onOpenTab;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pendingAdmissions = state.admissions.where((a) => a.status == AdmissionStatus.pending).length;
    final pendingFees = state.payments.where((p) => p.status == PaymentStatus.pending).length;
    final month = bnMonthYear(now);
    final owing = monthDues(state, month).where((d) => d.status == DueStatus.unpaid || d.status == DueStatus.partly).length;
    final missing = missingAttendance(state, now: now);
    final todays = state.sessions
        .where((s) => !s.start.isBefore(today) && s.start.isBefore(today.add(const Duration(days: 1))))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text('আসসালামু আলাইকুম, ${me.name}', style: Theme.of(context).textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('${bn(state.usersWithRole(UserRole.student).length)} জন শিক্ষার্থী • '
              '${bn(state.usersWithRole(UserRole.teacher).length)} জন শিক্ষক • ${bn(state.batches.length)}টি ব্যাচ'),
        ),
        const SectionTitle('যা করা বাকি'),
        _Todo(
          icon: Icons.how_to_reg_outlined,
          count: pendingAdmissions,
          title: 'ভর্তির আবেদন',
          done: 'নতুন কোনো আবেদন নেই',
          onTap: () => open(const AdmissionsScreen()),
        ),
        _Todo(
          icon: Icons.payments_outlined,
          count: pendingFees,
          title: 'পেমেন্ট যাচাই বাকি',
          done: 'যাচাই করার মতো পেমেন্ট নেই',
          onTap: () => onOpenTab(3),
        ),
        _Todo(
          icon: Icons.calendar_month_outlined,
          count: owing,
          title: '$month মাসের ফি বাকি',
          done: '$month মাসের ফি সবাই দিয়েছে',
          onTap: () => onOpenTab(3),
        ),
        _Todo(
          icon: Icons.fact_check_outlined,
          count: missing.length,
          title: 'ক্লাসের হাজিরা নেওয়া হয়নি',
          done: 'সব ক্লাসের হাজিরা নেওয়া হয়েছে',
          onTap: () => open(const MissingAttendanceScreen()),
        ),
        const SectionTitle('আজকের ক্লাস'),
        if (todays.isEmpty) const EmptyNote('আজ কোনো ক্লাস নেই'),
        for (final s in todays)
          Builder(builder: (context) {
            final b = state.batchById(s.batchId);
            final teacher = b.teacherId.isEmpty ? null : state.userById(b.teacherId);
            return ClassCard(
              session: s,
              trailing: Text(teacher?.name ?? 'শিক্ষক নেই', style: Theme.of(context).textTheme.bodySmall),
            );
          }),
      ],
    );
  }
}

/// Classes from the last 14 days, in batches with students, whose attendance
/// nobody has taken yet. Newest first.
List<ClassSession> missingAttendance(AppState state, {DateTime? now}) {
  final t = now ?? DateTime.now();
  final from = t.subtract(const Duration(days: 14));
  final list = [
    for (final s in state.sessions)
      if (!s.start.add(s.duration).isAfter(t) &&
          s.start.isAfter(from) &&
          !state.attendanceTaken(s.id) &&
          state.studentsIn(s.batchId).isNotEmpty)
        s,
  ]..sort((a, b) => b.start.compareTo(a.start));
  return list;
}

class _Todo extends StatelessWidget {
  const _Todo({required this.icon, required this.count, required this.title, required this.done, required this.onTap});
  final IconData icon;
  final int count;
  final String title;
  final String done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final busy = count > 0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: busy ? Colors.orange.shade50 : null,
      child: ListTile(
        leading: Icon(busy ? icon : Icons.check_circle_outline, color: busy ? Colors.orange.shade800 : Colors.green),
        title: Text(busy ? '$title: ${bn(count)}' : done),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Every class still waiting for attendance, so the office can follow up or take it.
class MissingAttendanceScreen extends StatelessWidget {
  const MissingAttendanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = missingAttendance(state);
    return Scaffold(
      appBar: AppBar(title: const Text('হাজিরা বাকি')),
      body: list.isEmpty
          ? const EmptyNote('সব ক্লাসের হাজিরা নেওয়া হয়েছে')
          : ListView(children: [
              for (final s in list)
                Builder(builder: (context) {
                  final b = state.batchById(s.batchId);
                  final teacher = b.teacherId.isEmpty ? null : state.userById(b.teacherId);
                  return ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(s.title),
                    subtitle: Text('${bnDateTime(s.start)}\n${b.name} • ${teacher?.name ?? 'শিক্ষক নেই'}'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => AttendanceScreen(session: s))),
                  );
                }),
            ]),
    );
  }
}
