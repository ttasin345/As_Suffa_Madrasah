import 'package:material_ui/material_ui.dart';

import '../data/reports.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'hifz_screens.dart';
import 'messages_screen.dart';

/// One student at a glance, for teachers and the office: attendance, homework,
/// quizzes, hifz and (for the office) fees, with their batches.
class StudentDetailScreen extends StatelessWidget {
  const StudentDetailScreen({super.key, required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final matches = state.users.where((u) => u.id == studentId);
    if (matches.isEmpty) {
      return Scaffold(appBar: AppBar(), body: const EmptyNote('এই শিক্ষার্থীকে আর পাওয়া যাচ্ছে না'));
    }
    final st = matches.first;
    final isOffice = me.role == UserRole.admin;
    final r = studentReport(state, st);
    final theme = Theme.of(context);
    final batches = state.batches.where((b) => st.batchIds.contains(b.id)).toList();
    final canMessage = state.contactsOf(me).any((u) => u.id == st.id);
    final recentWork = [
      for (final h in state.homework)
        if (st.batchIds.contains(h.batchId)) (h, state.submissionOf(h.id, st.id)),
    ]..sort((a, b) => b.$1.due.compareTo(a.$1.due));

    String pct(int? p) => p == null ? '—' : '${bn(p)}%';

    return Scaffold(
      appBar: AppBar(title: Text(st.name), actions: [
        if (canMessage)
          IconButton(
            tooltip: 'বার্তা পাঠান',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(other: st))),
          ),
      ]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: CircleAvatar(child: Text(st.name.isEmpty ? '?' : st.name.characters.first)),
            title: Text(st.name, style: theme.textTheme.titleMedium),
            subtitle: Text(st.phone.isEmpty ? 'শিক্ষার্থী' : bn(st.phone)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              _Stat(label: 'উপস্থিতি', value: pct(r.attendancePercent),
                  note: r.classesTaken == 0 ? 'হাজিরা হয়নি' : '${bn(r.classesPresent)}/${bn(r.classesTaken)} ক্লাস'),
              _Stat(label: 'বাড়ির কাজ', value: pct(r.homeworkPercent),
                  note: 'জমা ${bn(r.homeworkHandedIn)}/${bn(r.homeworkSet)}'),
              _Stat(label: 'কুইজ', value: pct(r.quizPercent), note: '${bn(r.quizzesTaken)}টি দিয়েছে'),
            ]),
          ),
          HifzSummaryCard(student: st),
          ListTile(
            leading: const Icon(Icons.auto_stories_outlined),
            title: const Text('হিফজের পুরো হিসাব'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => HifzProgressScreen(studentId: st.id))),
          ),
          const SectionTitle('ব্যাচ'),
          if (batches.isEmpty) const EmptyNote('কোনো ব্যাচে নেই'),
          for (final b in batches)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(b.name),
              subtitle: Text(state.courseById(b.courseId).title),
              trailing: isOffice
                  ? PopupMenuButton<String>(
                      tooltip: 'ব্যাচ বদলান',
                      onSelected: (v) async {
                        if (v == 'move') {
                          final to = await pickBatch(context, 'কোন ব্যাচে নেবেন?',
                              state.batches.where((x) => !st.batchIds.contains(x.id)).toList());
                          if (to != null) await state.moveStudent(st, b.id, to);
                        }
                        if (v == 'remove' && context.mounted) {
                          if (await confirmDelete(context, 'ব্যাচ থেকে সরাবেন?',
                              '${st.name} আর "${b.name}" ব্যাচের ক্লাস, কাজ ও নোটিশ দেখবে না। আগের নম্বর ও হাজিরা থেকে যাবে।')) {
                            await state.removeFromBatch(st, b.id);
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'move', child: Text('অন্য ব্যাচে নিন')),
                        PopupMenuItem(value: 'remove', child: Text('এই ব্যাচ থেকে সরান')),
                      ],
                    )
                  : null,
            ),
          if (isOffice)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('আরেকটি ব্যাচে যোগ করুন'),
                  onPressed: () async {
                    final to = await pickBatch(context, 'কোন ব্যাচে যোগ করবেন?',
                        state.batches.where((x) => !st.batchIds.contains(x.id)).toList());
                    if (to != null) await state.addToBatch(st, to);
                  },
                ),
              ),
            ),
          if (isOffice) ..._fees(context, st),
          const SectionTitle('বাড়ির কাজ'),
          if (recentWork.isEmpty) const EmptyNote('কোনো কাজ দেওয়া হয়নি'),
          for (final (h, sub) in recentWork.take(10))
            ListTile(
              dense: true,
              leading: Icon(h.kind == HomeworkKind.recitation ? Icons.mic_none : Icons.edit_note),
              title: Text(h.title),
              subtitle: Text('শেষ সময়: ${bnDateTime(h.due)}'),
              trailing: sub == null
                  ? h.due.isBefore(DateTime.now())
                      ? const StatusChip('জমা দেয়নি', color: Colors.red)
                      : const StatusChip('বাকি', color: Colors.orange)
                  : sub.isGraded
                      ? StatusChip('${bn(sub.marks!)}/${bn(h.maxMarks)}')
                      : const StatusChip('দেখা বাকি', color: Colors.blueGrey),
            ),
        ],
      ),
    );
  }

  List<Widget> _fees(BuildContext context, AppUser st) {
    final state = AppScope.of(context);
    final month = bnMonthYear(DateTime.now());
    final due = monthDues(state, month).where((d) => d.student.id == st.id);
    final history = state.paymentsOf(st.id).reversed.toList();
    return [
      const SectionTitle('ফি'),
      if (due.isNotEmpty)
        ListTile(
          leading: const Icon(Icons.calendar_month_outlined),
          title: Text('$month: ${bn(due.first.expected)} টাকা'),
          trailing: DueChip(due.first),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.point_of_sale_outlined),
            label: const Text('ক্যাশ ফি গ্রহণ'),
            onPressed: () => _takeCash(context, st),
          ),
        ),
      ),
      if (history.isEmpty) const EmptyNote('কোনো পেমেন্ট নেই'),
      for (final p in history.take(6))
        ListTile(
          dense: true,
          title: Text('${p.month}: ${bn(p.amount)} টাকা'),
          subtitle: Text('${methodLabel(p.method)} • ${p.transactionId}'),
          trailing: StatusChip(paymentStatusLabel(p.status),
              color: switch (p.status) {
                PaymentStatus.pending => Colors.orange,
                PaymentStatus.confirmed => Colors.green,
                PaymentStatus.rejected => Colors.red,
              }),
        ),
    ];
  }
}

/// The office writes down a fee the student paid in person.
Future<void> _takeCash(BuildContext context, AppUser st) async {
  final state = AppScope.of(context);
  final months = [...feeMonthChoices(DateTime.now()), admissionFeeLabel];
  var month = bnMonthYear(DateTime.now());
  int feeFor(String m) {
    if (m != admissionFeeLabel) return monthlyFeeOf(state, st);
    final courses = {for (final b in state.batches) if (st.batchIds.contains(b.id)) state.courseById(b.courseId)};
    return courses.fold<int>(0, (sum, c) => sum + (c.admissionFee ?? 0));
  }

  final amount = TextEditingController(text: feeFor(month) > 0 ? '${feeFor(month)}' : '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('ক্যাশ ফি গ্রহণ'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(st.name),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: month,
            decoration: const InputDecoration(labelText: 'কোন মাসের ফি'),
            items: [for (final m in months) DropdownMenuItem(value: m, child: Text(m))],
            onChanged: (v) => setLocal(() {
              month = v!;
              final fee = feeFor(month);
              amount.text = fee > 0 ? '$fee' : '';
            }),
          ),
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'টাকার পরিমাণ'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('গ্রহণ করুন')),
        ],
      ),
    ),
  );
  final taka = int.tryParse(amount.text.trim());
  amount.dispose();
  if (ok != true || !context.mounted) return;
  if (taka == null || taka <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক টাকার পরিমাণ দিন')));
    return;
  }
  if (await state.recordCashPayment(st, month, taka) && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$month: ${bn(taka)} টাকা গ্রহণ করা হয়েছে')));
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.note});
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(children: [
            Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            Text(label, style: theme.textTheme.labelMedium),
            Text(note, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

/// Paid / waiting for checking / partly paid / unpaid, as a coloured chip.
class DueChip extends StatelessWidget {
  const DueChip(this.due, {super.key});
  final MonthDue due;

  @override
  Widget build(BuildContext context) => switch (due.status) {
        DueStatus.paid => const StatusChip('পরিশোধিত', color: Colors.green),
        DueStatus.waiting => const StatusChip('যাচাই বাকি', color: Colors.blueGrey),
        DueStatus.partly => StatusChip('বাকি ${bn(due.owed)} টাকা', color: Colors.orange),
        DueStatus.unpaid => const StatusChip('বকেয়া', color: Colors.red),
      };
}

/// Lets the office choose a batch; null if they cancel or there is none.
Future<String?> pickBatch(BuildContext context, String title, List<Batch> options) async {
  if (options.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('অন্য কোনো ব্যাচ নেই')));
    return null;
  }
  return showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        for (final b in options) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, b.id), child: Text(b.name)),
      ],
    ),
  );
}
