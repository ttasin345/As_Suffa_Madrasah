import 'package:material_ui/material_ui.dart';

import '../../data/reports.dart';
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
  final _months = [...feeMonthChoices(DateTime.now()), admissionFeeLabel];
  late String _month = bnMonthYear(DateTime.now());
  final _amount = TextEditingController();
  bool _prefilled = false;

  /// Fills in the fee for the chosen month (the person can still change it).
  void _suggestAmount() {
    final state = AppScope.of(context);
    final me = state.currentUser;
    if (me == null) return;
    final courses = {for (final b in state.batchesFor(me)) state.courseById(b.courseId)};
    final fee = _month == admissionFeeLabel
        ? courses.fold<int>(0, (sum, c) => sum + (c.admissionFee ?? 0))
        : monthlyFeeOf(state, me);
    _amount.text = fee > 0 ? '$fee' : '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    _suggestAmount();
  }
  final _txId = TextEditingController();
  PaymentMethod _method = PaymentMethod.bkash;

  @override
  void dispose() {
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
    final fees = {for (final b in state.batchesFor(me)) state.courseById(b.courseId)}.where((c) => c.monthlyFee != null);
    final thisMonth = monthDues(state, bnMonthYear(DateTime.now())).where((d) => d.student.id == me.id);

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
          if (thisMonth.isNotEmpty)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              color: thisMonth.first.status == DueStatus.paid ? Colors.green.shade50 : Colors.orange.shade50,
              child: ListTile(
                leading: Icon(thisMonth.first.status == DueStatus.paid ? Icons.check_circle_outline : Icons.info_outline),
                title: Text(switch (thisMonth.first.status) {
                  DueStatus.paid => 'এই মাসের ফি পরিশোধ হয়েছে, জাযাকাল্লাহ',
                  DueStatus.waiting => 'এই মাসের ফি জমা দিয়েছেন, অফিস যাচাই করছে',
                  DueStatus.partly => 'এই মাসের ফি আংশিক জমা হয়েছে',
                  DueStatus.unpaid => 'এই মাসের ফি এখনো বাকি',
                }),
                subtitle: Text('${bnMonthYear(DateTime.now())}: ${bn(thisMonth.first.expected)} টাকা'),
              ),
            ),
          const SectionTitle('পেমেন্টের তথ্য দিন'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              SegmentedButton<PaymentMethod>(
                segments: [
                  for (final m in mobilePaymentMethods) ButtonSegment(value: m, label: Text(methodLabel(m))),
                ],
                selected: {_method},
                onSelectionChanged: (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _month,
                decoration: const InputDecoration(labelText: 'কোন মাসের ফি', border: OutlineInputBorder()),
                items: [for (final m in _months) DropdownMenuItem(value: m, child: Text(m))],
                onChanged: (v) => setState(() {
                  _month = v!;
                  _suggestAmount();
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'টাকার পরিমাণ', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(controller: _txId, decoration: const InputDecoration(labelText: 'ট্রানজেকশন আইডি (TrxID)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: state.loading
                      ? null
                      : () async {
                          final amount = int.tryParse(_amount.text.trim());
                          if (amount == null || amount <= 0 || _txId.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('টাকার পরিমাণ ও ট্রানজেকশন আইডি দিন')));
                            return;
                          }
                          final ok = await state.reportPayment(
                              month: _month, amount: amount, method: _method, transactionId: _txId.text.trim());
                          if (!ok || !context.mounted) return;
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
