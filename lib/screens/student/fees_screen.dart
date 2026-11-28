import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';

/// Fee history, and a form to report a bKash / Nagad / Rocket payment.
/// The admin then checks the transaction ID and confirms it.
class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  final _month = TextEditingController();
  final _amount = TextEditingController();
  final _txId = TextEditingController();
  PaymentMethod _method = PaymentMethod.bkash;

  @override
  void dispose() {
    _month.dispose();
    _amount.dispose();
    _txId.dispose();
    super.dispose();
  }

  Color _statusColor(PaymentStatus s) => switch (s) {
        PaymentStatus.pending => Colors.orange,
        PaymentStatus.confirmed => Colors.green,
        PaymentStatus.rejected => Colors.red,
      };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final history = state.paymentsOf(me.id);
    final fees = state.batchesFor(me).map((b) => state.courseById(b.courseId)).where((c) => c.monthlyFee != null);

    return Scaffold(
      appBar: AppBar(title: const Text('ফি')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final c in fees)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: ListTile(
                title: Text(c.title),
                subtitle: Text('ভর্তি ফি ${bn(c.admissionFee ?? 0)} টাকা, মাসিক ফি ${bn(c.monthlyFee!)} টাকা'),
              ),
            ),
          const SectionTitle('পেমেন্টের তথ্য দিন'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              SegmentedButton<PaymentMethod>(
                segments: [
                  for (final m in PaymentMethod.values) ButtonSegment(value: m, label: Text(methodLabel(m))),
                ],
                selected: {_method},
                onSelectionChanged: (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 12),
              TextField(controller: _month, decoration: const InputDecoration(labelText: 'কোন মাসের ফি (যেমন: ডিসেম্বর ২০২৬)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: _amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'টাকার পরিমাণ', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: _txId, decoration: const InputDecoration(labelText: 'ট্রানজেকশন আইডি (TrxID)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final amount = int.tryParse(_amount.text.trim());
                    if (_month.text.trim().isEmpty || amount == null || _txId.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সব ঘর পূরণ করুন')));
                      return;
                    }
                    state.reportPayment(month: _month.text.trim(), amount: amount, method: _method, transactionId: _txId.text.trim());
                    _month.clear();
                    _amount.clear();
                    _txId.clear();
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('পাঠানো হয়েছে। অফিস যাচাই করে নিশ্চিত করবে।')));
                  },
                  child: const Text('জমা দিন'),
                ),
              ),
            ]),
          ),
          const SectionTitle('আগের পেমেন্ট'),
          if (history.isEmpty) const EmptyNote('কোনো পেমেন্ট নেই'),
          for (final p in history.reversed)
            ListTile(
              title: Text('${p.month}: ${bn(p.amount)} টাকা'),
              subtitle: Text('${methodLabel(p.method)} • ${p.transactionId}'),
              trailing: StatusChip(paymentStatusLabel(p.status), color: _statusColor(p.status)),
            ),
        ],
      ),
    );
  }
}
