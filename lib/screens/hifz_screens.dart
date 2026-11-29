import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/quran.dart';
import '../models/models.dart';
import '../widgets/common.dart';

// ---------- labels ----------

String hifzKindLabel(HifzKind k) => switch (k) {
      HifzKind.sabaq => 'সবক (নতুন)',
      HifzKind.sabqi => 'সবকি (সাম্প্রতিক দোহরানো)',
      HifzKind.manzil => 'মানযিল (পুরাতন দোহরানো)',
    };

String hifzKindShort(HifzKind k) => switch (k) {
      HifzKind.sabaq => 'সবক',
      HifzKind.sabqi => 'সবকি',
      HifzKind.manzil => 'মানযিল',
    };

String hifzGradeLabel(HifzGrade g) => switch (g) {
      HifzGrade.excellent => 'মুমতায (চমৎকার)',
      HifzGrade.good => 'জায়্যিদ (ভালো)',
      HifzGrade.fair => 'মাকবুল (চলনসই)',
      HifzGrade.repeat => 'আবার শোনাতে হবে',
    };

Color hifzGradeColor(HifzGrade g) => switch (g) {
      HifzGrade.excellent => Colors.green.shade700,
      HifzGrade.good => Colors.teal.shade600,
      HifzGrade.fair => Colors.orange.shade800,
      HifzGrade.repeat => Colors.red.shade700,
    };

String surahLabel(int surah) => '${bn(surah)}. ${surahNames[surah - 1]}';

String _percent(double f) => '${bn((f * 100).toStringAsFixed(f > 0 && f < 0.1 ? 1 : 0))}%';

// ---------- progress numbers ----------

/// A student's hifz progress, worked out from their records.
class HifzSummary {
  HifzSummary(AppState state, String studentId)
      : records = state.hifzOf(studentId),
        memorised = state.memorisedAyahs(studentId);

  final List<HifzRecord> records;
  final Set<int> memorised;

  double get fraction => memorised.length / totalAyahs;

  double paraFraction(int para) =>
      paraRange(para).where(memorised.contains).length / paraLength(para);

  int get completeParas => [for (var p = 1; p <= 30; p++) p].where((p) => paraFraction(p) >= 1).length;

  int get completeSurahs =>
      [for (var s = 1; s <= 114; s++) s].where((s) => surahRange(s).every(memorised.contains)).length;

  HifzRecord? get lastSabaq {
    for (final r in records) {
      if (r.kind == HifzKind.sabaq) return r;
    }
    return null;
  }

  /// New ayahs accepted in the last 7 days.
  int get ayahsThisWeek {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return records
        .where((r) => r.countsAsMemorised && r.date.isAfter(since))
        .fold(0, (sum, r) => sum + r.ayahCount);
  }

  /// Days in a row, up to today or yesterday, with at least one recitation.
  int get streak {
    final days = {for (final r in records) DateTime(r.date.year, r.date.month, r.date.day)};
    final now = DateTime.now();
    var day = DateTime(now.year, now.month, now.day);
    if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return count;
  }
}

// ---------- small card for the student's home ----------

class HifzSummaryCard extends StatelessWidget {
  const HifzSummaryCard({super.key, required this.student});
  final AppUser student;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = HifzSummary(state, student.id);
    final last = s.lastSabaq;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => HifzProgressScreen(studentId: student.id))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.auto_stories_outlined),
              const SizedBox(width: 8),
              Expanded(child: Text('হিফজের অগ্রগতি', style: Theme.of(context).textTheme.titleMedium)),
              Text(_percent(s.fraction), style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: s.fraction, minHeight: 8),
            ),
            const SizedBox(height: 8),
            Text(last == null
                ? 'এখনো কোনো সবক লেখা হয়নি'
                : 'শেষ সবক: সূরা ${surahNames[last.surah - 1]} ${bn(last.fromAyah)}–${bn(last.toAyah)} (${bnDate(last.date)})'),
          ]),
        ),
      ),
    );
  }
}

// ---------- full progress page ----------

class HifzProgressScreen extends StatelessWidget {
  const HifzProgressScreen({super.key, required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final student = state.userById(studentId);
    final canEdit = me.role != UserRole.student;
    final s = HifzSummary(state, studentId);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(canEdit ? 'হিফজ: ${student.name}' : 'আমার হিফজ')),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('আজকের পড়া লিখুন'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => HifzEntryScreen(studentId: studentId))),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(children: [
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(fit: StackFit.expand, children: [
                  CircularProgressIndicator(value: s.fraction, strokeWidth: 9,
                      backgroundColor: theme.colorScheme.surfaceContainerHighest),
                  Center(child: Text(_percent(s.fraction), style: theme.textTheme.titleLarge)),
                ]),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${bn(s.memorised.length)} / ${bn(totalAyahs)} আয়াত মুখস্থ',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('পূর্ণ পারা ${bn(s.completeParas)}টি • পূর্ণ সূরা ${bn(s.completeSurahs)}টি'),
                  Text('গত ৭ দিনে নতুন ${bn(s.ayahsThisWeek)} আয়াত'),
                  Text('টানা ${bn(s.streak)} দিন পড়া শুনিয়েছে'),
                ]),
              ),
            ]),
          ),
          const SectionTitle('পারা অনুযায়ী'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 6,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [
                for (var p = 1; p <= 30; p++) _ParaTile(para: p, fraction: s.paraFraction(p)),
              ],
            ),
          ),
          const SectionTitle('পড়ার খাতা'),
          if (s.records.isEmpty) const EmptyNote('এখনো কিছু লেখা হয়নি'),
          for (final r in s.records)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: hifzGradeColor(r.grade).withValues(alpha: 0.15),
                  child: Text(hifzKindShort(r.kind),
                      style: TextStyle(fontSize: 11, color: hifzGradeColor(r.grade), fontWeight: FontWeight.bold)),
                ),
                title: Text('সূরা ${surahNames[r.surah - 1]}, আয়াত ${bn(r.fromAyah)}–${bn(r.toAyah)}'),
                subtitle: Text([
                  '${bnDate(r.date)} • ${hifzGradeLabel(r.grade)}',
                  if (r.mistakes > 0) 'ভুল ${bn(r.mistakes)}টি',
                  if (r.note.isNotEmpty) r.note,
                ].join('\n')),
                isThreeLine: r.mistakes > 0 || r.note.isNotEmpty,
                trailing: canEdit
                    ? IconButton(
                        tooltip: 'মুছুন',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _confirmDelete(context, r),
                      )
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, HifzRecord r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('এই রেকর্ডটি মুছবেন?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('না')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok == true && context.mounted) await AppScope.of(context).deleteHifzRecord(r);
  }
}

class _ParaTile extends StatelessWidget {
  const _ParaTile({required this.para, required this.fraction});
  final int para;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = fraction >= 1;
    return Tooltip(
      message: 'পারা ${bn(para)}: ${_percent(fraction)}',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            stops: [fraction, fraction],
            colors: [scheme.primary.withValues(alpha: done ? 0.85 : 0.45), scheme.surface],
          ),
        ),
        alignment: Alignment.center,
        child: Text(bn(para),
            style: TextStyle(fontWeight: FontWeight.bold, color: done ? scheme.onPrimary : scheme.onSurface)),
      ),
    );
  }
}

// ---------- teacher / office: list of students ----------

class HifzStudentsScreen extends StatelessWidget {
  const HifzStudentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final batches = state.batchesFor(me);
    final today = DateTime.now();
    bool heardToday(String id) => state.hifzOf(id).any((r) =>
        r.date.year == today.year && r.date.month == today.month && r.date.day == today.day);

    return Scaffold(
      appBar: AppBar(title: const Text('হিফজের অগ্রগতি')),
      body: batches.isEmpty
          ? const EmptyNote('কোনো ব্যাচ নেই')
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                for (final b in batches) ...[
                  SectionTitle(b.name),
                  if (state.studentsIn(b.id).isEmpty) const EmptyNote('এই ব্যাচে কোনো শিক্ষার্থী নেই'),
                  for (final st in state.studentsIn(b.id))
                    Builder(builder: (context) {
                      final s = HifzSummary(state, st.id);
                      final last = s.lastSabaq;
                      return ListTile(
                        leading: CircleAvatar(child: Text(_percent(s.fraction), style: const TextStyle(fontSize: 11))),
                        title: Text(st.name),
                        subtitle: Text(last == null
                            ? 'এখনো কোনো সবক নেই'
                            : 'শেষ সবক: ${surahNames[last.surah - 1]} ${bn(last.toAyah)} পর্যন্ত, ${bnDate(last.date)}'),
                        trailing: heardToday(st.id)
                            ? Icon(Icons.check_circle, color: Colors.green.shade700)
                            : const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => HifzProgressScreen(studentId: st.id))),
                      );
                    }),
                ],
              ],
            ),
    );
  }
}

// ---------- teacher: write today's recitation ----------

class HifzEntryScreen extends StatefulWidget {
  const HifzEntryScreen({super.key, required this.studentId});
  final String studentId;

  @override
  State<HifzEntryScreen> createState() => _HifzEntryScreenState();
}

class _HifzEntryScreenState extends State<HifzEntryScreen> {
  HifzKind _kind = HifzKind.sabaq;
  HifzGrade _grade = HifzGrade.good;
  int _surah = 1;
  DateTime _date = DateTime.now();
  final _from = TextEditingController(text: '1');
  final _to = TextEditingController();
  final _mistakes = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _started = false;
  bool _saving = false;
  String? _rangeError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Carry on from where the last new portion stopped.
    final last = HifzSummary(AppScope.of(context), widget.studentId).lastSabaq;
    if (last != null) {
      _surah = last.surah;
      final next = last.toAyah + 1;
      _from.text = '${next <= ayahCounts[_surah - 1] ? next : 1}';
    }
    _to.text = '${ayahCounts[_surah - 1]}';
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _mistakes.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final student = state.userById(widget.studentId);
    final count = ayahCounts[_surah - 1];
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Scaffold(
      appBar: AppBar(title: Text('পড়া লিখুন: ${student.name}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<HifzKind>(
            segments: [
              for (final k in HifzKind.values) ButtonSegment(value: k, label: Text(hifzKindShort(k))),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(hifzKindLabel(_kind), style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _surah,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'সূরা', border: OutlineInputBorder()),
            items: [
              for (var s = 1; s <= 114; s++)
                DropdownMenuItem(value: s, child: Text('${surahLabel(s)} (${bn(ayahCounts[s - 1])} আয়াত)')),
            ],
            onChanged: (v) => setState(() {
              _surah = v!;
              _from.text = '1';
              _to.text = '${ayahCounts[_surah - 1]}';
              _rangeError = null;
            }),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _from,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration: const InputDecoration(labelText: 'আয়াত থেকে', border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _to,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration: InputDecoration(
                    labelText: 'আয়াত পর্যন্ত', helperText: 'সর্বোচ্চ ${bn(count)}', border: const OutlineInputBorder()),
              ),
            ),
          ]),
          if (_rangeError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_rangeError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          Text('মান', style: Theme.of(context).textTheme.titleSmall),
          Wrap(spacing: 8, children: [
            for (final g in HifzGrade.values)
              ChoiceChip(
                label: Text(hifzGradeLabel(g)),
                selected: _grade == g,
                onSelected: (_) => setState(() => _grade = g),
              ),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: _mistakes,
            keyboardType: TextInputType.number,
            inputFormatters: digits,
            decoration: const InputDecoration(labelText: 'ভুলের সংখ্যা', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'মন্তব্য (ঐচ্ছিক)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text('তারিখ: ${bnDate(_date)}'),
            trailing: TextButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _date = picked);
              },
              child: const Text('বদলান'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('সংরক্ষণ করুন'),
            onPressed: _saving ? null : _save,
          ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(state.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final count = ayahCounts[_surah - 1];
    final from = int.tryParse(_from.text) ?? 0;
    final to = int.tryParse(_to.text) ?? 0;
    if (from < 1 || to < from || to > count) {
      setState(() => _rangeError = 'আয়াত ১ থেকে ${bn(count)} এর মধ্যে দিন, আর "পর্যন্ত" যেন "থেকে" এর চেয়ে ছোট না হয়');
      return;
    }
    setState(() {
      _rangeError = null;
      _saving = true;
    });
    final ok = await AppScope.of(context).addHifzRecord(
      studentId: widget.studentId,
      date: _date,
      kind: _kind,
      surah: _surah,
      fromAyah: from,
      toAyah: to,
      grade: _grade,
      mistakes: int.tryParse(_mistakes.text) ?? 0,
      note: _note.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }
}
