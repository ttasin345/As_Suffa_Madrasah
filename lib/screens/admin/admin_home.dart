import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';

/// Principal / office view: admissions, fee checks, and batches.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  static const _titles = ['ভর্তির আবেদন', 'ফি যাচাই', 'ব্যাচ ও শিক্ষক'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    const pages = [_AdmissionsTab(), _FeesTab(), _BatchesTab()];
    final pendingAdmissions = state.admissions.where((a) => a.status == AdmissionStatus.pending).length;
    final pendingFees = state.payments.where((p) => p.status == PaymentStatus.pending).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          if (!state.isDemo)
            IconButton(tooltip: 'নতুন তথ্য আনুন', icon: const Icon(Icons.refresh), onPressed: state.refresh),
          IconButton(tooltip: 'বের হোন', icon: const Icon(Icons.logout), onPressed: state.signOut),
        ],
      ),
      body: pages[_tab],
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
        ],
      ),
    );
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
    return ListView(
      children: [
        for (final b in state.batches)
          ExpansionTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(b.name),
            subtitle: Text('শিক্ষক: ${state.userById(b.teacherId).name}'),
            children: [
              for (final s in state.studentsIn(b.id))
                ListTile(dense: true, leading: const Icon(Icons.person_outline), title: Text(s.name), subtitle: Text(s.phone)),
            ],
          ),
      ],
    );
  }
}
